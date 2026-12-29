import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bett_box/clash/clash.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'installation_secret.dart' show mkcloudStorageKey;

const mkcloudTitle = 'Mkcloud IP 白名单';
const mkcloudDescription =
    '开启后，启动、网络变化及每 10 分钟检查直连公网 IPv4，自动添加到所选产品。添加会切换为 IP 模式，满额时将移除最早的一条规则（含手动添加的网段）。';

String? mkcloudId(String input) {
  final id = input.trim();
  if (RegExp(r'^[1-9][0-9]{0,17}$').hasMatch(id)) return id;
  final url = Uri.tryParse(id);
  if (url == null ||
      url.userInfo.isNotEmpty ||
      (url.hasAuthority &&
          (url.scheme != 'https' ||
              url.host != 'www.mkcloud.net' ||
              url.port != 443)) ||
      (!url.hasAuthority && url.hasScheme) ||
      !['/index.php', 'index.php'].contains(url.path) ||
      url.queryParameters['m'] != 'provincewhitelist') {
    return null;
  }
  final value = url.queryParameters['hosting_id'] ?? '';
  return RegExp(r'^[1-9][0-9]{0,17}$').hasMatch(value) ? value : null;
}

bool mkcloudKeyValid(String input) =>
    RegExp(r'^pwl_[a-zA-Z0-9_-]{8,256}$').hasMatch(input.trim());

/// 只把密文存入偏好，避免在设置导出、日志和账号同步中包含凭据。
class MkcloudStore {
  MkcloudStore({this.getSecret = mkcloudStorageKey});
  final Future<List<int>> Function() getSecret;
  static const slot = 'mkcloud.encrypted.1';
  final _aes = AesGcm.with256bits();

  Future<Map<String, dynamic>?> read() async {
    final raw = (await SharedPreferences.getInstance()).getString(slot);
    if (raw == null) return null;
    final box = SecretBox.fromConcatenation(
      base64.decode(raw),
      nonceLength: _aes.nonceLength,
      macLength: _aes.macAlgorithm.macLength,
    );
    final data = await _aes.decrypt(
      box,
      secretKey: SecretKey(await getSecret()),
    );
    return jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
  }

  Future<void> write(bool enabled, Map<String, String> products) async {
    final prefs = await SharedPreferences.getInstance();
    if (products.isEmpty) {
      if (!await prefs.remove(slot)) throw StateError('remove');
      return;
    }
    final bytes = utf8.encode(
      jsonEncode({'enabled': enabled, 'products': products}),
    );
    final box = await _aes.encrypt(
      bytes,
      secretKey: SecretKey(await getSecret()),
    );
    if (!await prefs.setString(slot, base64.encode(box.concatenation()))) {
      throw StateError('save');
    }
  }
}

final mkcloudProvider = ChangeNotifierProvider<MkcloudReporter>(
  (ref) => MkcloudReporter(
    store: MkcloudStore(),
    send: (params) => clashCore.clashInterface.invoke<String>(
      method: ActionMethod.meowMkcloud,
      data: params,
      timeout: const Duration(seconds: 22),
    ),
    networks: Connectivity().onConnectivityChanged,
  )..load(),
);

class MkcloudReporter extends ChangeNotifier with WidgetsBindingObserver {
  MkcloudReporter({required this.store, required this.send, this.networks});
  final MkcloudStore store;
  final Future<String> Function(String params) send;
  final Stream<List<ConnectivityResult>>? networks;
  final _keys = <String, String>{};
  final _lastIp = <String, String>{};
  final results = <String, String>{};
  List<String> get products => _keys.keys.toList();
  bool enabled = false, ready = false, saving = false, busy = false;
  bool _disposed = false, _started = false;
  // 网络切换和定时检查排队时仍须带上 skip_ip，只有手动上报才强制添加。
  bool? _pendingCheckOnly;
  String? error;
  Timer? _timer, _debounce;
  StreamSubscription<List<ConnectivityResult>>? _network;

  Future<void> load() async {
    try {
      final config = await store.read();
      if (_disposed) return;
      if (config != null) {
        final values = Map<String, String>.from(config['products'] as Map);
        if (values.entries.any(
          (e) => mkcloudId(e.key) != e.key || !mkcloudKeyValid(e.value),
        )) {
          throw const FormatException();
        }
        _keys.addAll(values);
        enabled = config['enabled'] == true && values.isNotEmpty;
      }
    } catch (_) {
      error = '无法读取本机密钥，请解锁系统安全存储后重试';
    }
    if (!_disposed) {
      ready = true;
      notifyListeners();
      _sync();
    }
  }

  void start() {
    if (_started || _disposed) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _sync();
  }

  void _sync() {
    _timer?.cancel();
    _network?.cancel();
    _debounce?.cancel();
    if (!_started || !ready || !enabled || _disposed) return;
    _network = networks?.listen((_) => _soon(), onError: (_) {});
    _timer = Timer.periodic(
      const Duration(minutes: 10),
      (_) => report(checkOnly: true),
    );
    unawaited(report());
  }

  void _soon() {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(seconds: 3),
      () => report(checkOnly: true),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (enabled && state == AppLifecycleState.resumed) _soon();
  }

  Future<bool> put(String input, String key) async {
    final id = mkcloudId(input);
    if (id == null || !mkcloudKeyValid(key)) return false;
    return _commit(enabled, {..._keys, id: key.trim()});
  }

  Future<bool> remove(String id) => _commit(enabled, {..._keys}..remove(id));
  Future<bool> clear() => _commit(false, {});
  Future<bool> toggle(bool value) => _commit(value, _keys);

  Future<bool> _commit(bool value, Map<String, String> next) async {
    if (!ready || saving || _disposed) return false;
    saving = true;
    error = null;
    notifyListeners();
    final copy = Map<String, String>.of(next);
    try {
      final nextEnabled = value && copy.isNotEmpty;
      await store.write(nextEnabled, copy);
      if (_disposed) return false;
      // 自动加白保持开启时，只清除已删除或换过密钥的产品。
      // “从本机移除”不应重报其它产品，也不重置定时检查。
      final keepReporting = enabled && nextEnabled;
      final changed = copy.entries.any((e) => _keys[e.key] != e.value);
      bool reset(String id) => !keepReporting || _keys[id] != copy[id];
      _lastIp.removeWhere((id, _) => reset(id));
      results.removeWhere((id, _) => reset(id));
      _keys
        ..clear()
        ..addAll(copy);
      enabled = nextEnabled;
      if (!keepReporting) {
        _sync();
      } else if (changed) {
        unawaited(report(checkOnly: true));
      }
      return true;
    } catch (_) {
      error = '保存失败，请检查系统安全存储';
      return false;
    } finally {
      saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> report({bool checkOnly = false}) async {
    if (!_started || !enabled || _disposed) return;
    if (busy) {
      _pendingCheckOnly = (_pendingCheckOnly ?? true) && checkOnly;
      return;
    }
    busy = true;
    notifyListeners();
    try {
      for (final item in _keys.entries.toList()) {
        if (_disposed || !enabled) break;
        if (_keys[item.key] != item.value) continue;
        try {
          final raw = await send(
            jsonEncode({
              'hosting_id': item.key,
              'key': item.value,
              if (checkOnly) 'skip_ip': _lastIp[item.key],
            }),
          );
          if (_disposed || !enabled) break;
          if (_keys[item.key] != item.value) continue;
          final result = jsonDecode(raw) as Map;
          if (result['ok'] == true) {
            final ip = result['ip'] as String;
            _lastIp[item.key] = ip;
            if (result['skipped'] != true) {
              final old = result['removed_ip'];
              results[item.key] = '已添加 $ip${old == null ? '' : '，已移除 $old'}';
            }
          } else {
            _lastIp.remove(item.key);
            results[item.key] = result['error'] as String? ?? '添加失败';
          }
        } catch (_) {
          if (enabled && _keys[item.key] == item.value) {
            _lastIp.remove(item.key);
            results[item.key] = '核心调用失败';
          }
        }
      }
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
      final pending = _pendingCheckOnly;
      _pendingCheckOnly = null;
      if (pending != null) {
        unawaited(report(checkOnly: pending));
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _debounce?.cancel();
    _network?.cancel();
    if (_started) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
