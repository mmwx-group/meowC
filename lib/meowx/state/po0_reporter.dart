import 'dart:async';
import 'dart:convert';

import 'package:bett_box/clash/clash.dart';
import 'package:bett_box/common/common.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/models/meow.dart';
import 'package:collection/collection.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:bett_box/state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../panel/account.dart';
import '../panel/po0.dart';
import 'meow_settings.dart';
import 'status.dart';
import 'whitelist_demo.dart';

/// po0 客户端 IP 加白：把本机出口 IP 上报到用户在主控里登记的 po0 服务器，以及用户在客户端里自己添加的。
///
/// 上报由 Go 核心的 `meowPo0Report` 直连发出（与 DIRECT 出站同一条拨号路径，绕开 TUN / 本地混合端口——
/// po0 只加白「发出请求的来源 IP」，经代理发出加进去的是节点出口 IP）。
/// 一切以设置里的「po0 加白」开关（`MeowSettings.po0Enabled`，默认关）为准：关着不拉列表、不上报。
/// 打开后：登录 / 启动拿到列表后立刻报；网络切换时报；每 10 分钟兜底重报（po0 一台只有 5 个名额、
/// 所有用户共用、最久没上报的先被挤掉）。关闭即清空并停止；没登录（或登出）时只报自己添加的，一条都没有才停。
///
/// 依赖全部经构造函数注入，方便单测；App 里由 [po0ReporterProvider] 组装。
class Po0Reporter {
  Po0Reporter({
    required this.isEnabled,
    required this.fetchServers,
    this.customServers,
    this.panelOverrides,
    required this.send,
    required this.connectivity,
    this.currentConnectivity,
    this.onDirectHosts,
    this.onResults,
    this.onPanelServers,
    required this.log,
    this.interval = const Duration(minutes: 10),
    this.connectivityDebounce = const Duration(seconds: 3),
    this.pushDedupe = const Duration(seconds: 30),
  });

  /// 设置开关
  final bool Function() isEnabled;

  /// 从主控拉列表；返回 null 表示未登录 / 没有主控（此时只剩自己添加的，也没有就停掉一切）
  final Future<List<Po0Server>?> Function() fetchServers;

  /// 用户自己添加的条目（每次 refresh 现取），追加在主控列表之后、按上报地址去重
  final List<Po0CustomServer> Function()? customServers;

  /// 主控条目的本机覆盖（键见 [Po0Server.overrideKey]，每次重算现取）：改地址 / token / 槽位、关掉单台
  final Map<String, Po0PanelOverride> Function()? panelOverrides;

  /// 交给核心直连 POST，返回核心的 JSON 数组原文
  final Future<String> Function(List<String> urls) send;

  /// 网络变化事件
  final Stream<List<ConnectivityResult>> Function() connectivity;

  /// 当前网络状态，开始监听时拿来当基线（Android 的回调会反复推同一组状态，只有变了才报）
  final Future<List<ConnectivityResult>> Function()? currentConnectivity;
  final void Function(String) log;

  /// po0 服务器主机集合变了（拿到新列表 / 自定义条目增删 / 列表变空 / 停止时清空）：调用方据此更新直连规则并热重载配置
  final void Function(List<String> hosts)? onDirectHosts;

  /// 每台 po0 上一次的结论变了（键 = 上报地址；名单里没有了的、关掉开关后都不在里面）
  final void Function(Map<String, Po0Result> results)? onResults;

  /// 主控下发的那部分列表变了（界面据此列出主控登记的服务器与它们的结论；停止时清空）
  final void Function(List<Po0Server> servers)? onPanelServers;

  /// 定时兜底间隔
  final Duration interval;

  /// 网络变化后等路由 / DHCP 稳定再报
  final Duration connectivityDebounce;

  /// 主控推来的变更在这段时间里合并成一次重拉（见 [panelChanged]）
  final Duration pushDedupe;

  /// 登录后紧接着 refreshExtras 也会来一次；这个间隔内只拉一次列表
  static const refreshDedupe = Duration(seconds: 30);

  /// 上报目标（主控的 + 自己添加的）
  List<Po0Server> _servers = const [];

  /// 最近一次拉到的主控列表：拉取失败时沿用它（自己添加的每次现取，不受影响）
  List<Po0Server> _panelServers = const [];
  Map<String, Po0Result> _results = const {};
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  Timer? _connDebounce;
  Set<ConnectivityResult>? _lastConn;
  Future<void>? _refreshing;
  bool _refreshAgain = false;
  DateTime? _refreshedAt;
  bool _reporting = false;
  bool _reportAgain = false;
  Timer? _pushTimer;
  bool _pushAgain = false;

  List<Po0Server> get servers => _servers;

  /// 每台 po0 上一次的结论，键 = 上报地址
  Map<String, Po0Result> get results => _results;

  /// 定时器与网络监听是否在跑
  bool get isWatching => _timer != null;

  /// 拉一次列表并立刻上报（启动后 / 登录后 / refreshExtras / 定时）。开关关着直接停掉并返回。
  /// [force] 无视去重间隔（开关刚打开、自定义条目增删、登录 / 登出、定时到点）；在飞时排在它后面再来一趟，
  /// 不然在飞那趟已经取过的旧条目会让刚加的条目等到下一个 10 分钟。
  Future<void> refresh({bool force = false}) {
    if (!isEnabled()) {
      stop();
      return Future.value();
    }
    final inFlight = _refreshing;
    if (inFlight != null) {
      if (force) _refreshAgain = true;
      return inFlight;
    }
    if (!force && _refreshedAt != null && DateTime.now().difference(_refreshedAt!) < refreshDedupe) {
      return Future.value();
    }
    return _refreshing = _refresh().whenComplete(() {
      _refreshing = null;
      if (_refreshAgain) {
        _refreshAgain = false;
        unawaited(refresh(force: true));
      }
    });
  }

  /// 主控说 po0 配置（或订阅）变了：重拉列表并上报。第一条立刻拉，[pushDedupe] 里后来的合并、到点再拉一趟（别丢了最后一次改动）。
  /// 开关关着不拉。
  void panelChanged() {
    if (!isEnabled()) return;
    if (_pushTimer != null) {
      _pushAgain = true;
      return;
    }
    _pushTimer = Timer(pushDedupe, () {
      _pushTimer = null;
      if (!_pushAgain) return;
      _pushAgain = false;
      panelChanged();
    });
    unawaited(refresh(force: true));
  }

  /// 核心推来的消息要不要重拉 po0 列表：主控改了 po0 配置（`meowPanelEvent`，kind = po0_changed）、订阅内容变了
  /// （`meowSubChanged`：核心只在 rev 真变了才推，重连时的快照没变就不会来）。
  static bool isPanelChange(Map<String, Object?> message) => switch (message) {
    {'type': 'meowPanelEvent', 'data': {'kind': 'po0_changed'}} => true,
    {'type': 'meowSubChanged'} => true,
    _ => false,
  };

  Future<void> _refresh() async {
    List<Po0Server>? panel;
    try {
      panel = await fetchServers();
    } catch (e) {
      // 拉不到就沿用上一份主控列表，定时上报照旧
      log('po0 服务器列表拉取失败：${redactPo0('$e')}');
      panel = _panelServers;
    }
    // 拉列表期间开关被关掉（stop 已经清过）：别再把列表和定时器装回去
    if (!isEnabled()) return;
    final merged = _merge(panel ?? const []);
    // 没登录、也没有自己添加的：停掉
    if (panel == null && merged.isEmpty) {
      stop();
      return;
    }
    _setPanelServers(panel ?? const []);
    _servers = merged;
    _refreshedAt = DateTime.now();
    _setDirectHosts(po0DirectHosts(merged));
    // 删掉的服务器的结论一并丢掉
    _record(const {});
    if (_servers.isEmpty) return;
    _ensureWatchers();
    await report();
  }

  List<Po0Server> _merge(List<Po0Server> panel) =>
      mergePo0Servers(panel, customServers?.call() ?? const [], overrides: panelOverrides?.call() ?? const {});

  /// 主控条目的本机覆盖改了：不重拉主控列表，用手上那份重算上报目标、直连规则与结论；多出了新的上报地址
  /// （地址 / token / 槽位改了、重新启用、恢复主控配置）时立刻报一次，只是关掉一台不报。
  /// 拉列表在飞时排在它后面再来一趟；还没拉过（或已停掉）时照 refresh 走。
  Future<void> reapplyOverrides() {
    if (!isEnabled()) return Future.value();
    final inFlight = _refreshing;
    if (inFlight != null) {
      _refreshAgain = true;
      return inFlight;
    }
    if (_refreshedAt == null) return refresh(force: true);
    final before = {for (final s in _servers) s.url};
    _servers = _merge(_panelServers);
    _setDirectHosts(po0DirectHosts(_servers));
    _record(const {});
    if (_servers.isEmpty) return Future.value();
    _ensureWatchers();
    return _servers.any((s) => !before.contains(s.url)) ? report() : Future.value();
  }

  /// 用当前列表上报一次；在飞时合并成再报一次。开关关着不报。
  Future<void> report() async {
    if (!isEnabled() || _servers.isEmpty) return;
    if (_reporting) {
      _reportAgain = true;
      return;
    }
    _reporting = true;
    try {
      await _reportOnce(_servers);
    } finally {
      _reporting = false;
      if (_reportAgain) {
        _reportAgain = false;
        unawaited(report());
      }
    }
  }

  Future<void> _reportOnce(List<Po0Server> servers) async {
    String raw;
    try {
      raw = await send([for (final s in servers) s.url]);
    } catch (e) {
      log('po0 上报失败：核心调用异常 ${redactPo0('$e')}');
      _recordFailure(servers, '核心调用异常');
      return;
    }
    final results = Po0ReportResult.parseList(raw);
    if (results.isEmpty) {
      log('po0 上报失败：核心无响应');
      _recordFailure(servers, '核心无响应');
      return;
    }
    final now = DateTime.now();
    final fresh = <String, Po0Result>{};
    for (final r in results) {
      final v2 = po0IsV2Url(r.url);
      var name = servers.firstWhereOrNull((s) => s.url == r.url)?.name ?? r.url;
      if (v2 && name.isEmpty) name = po0UrlLabel(r.url);
      log(describeResult(name, r));
      // v2 的成功应答没人实测过：格式确认后去掉
      if (v2 && r.status == 200) log('po0 加白 $name 的应答：${po0BodyHead(r.body)}');
      fresh[r.url] = Po0Result.judge(r, at: now);
    }
    // 核心漏回的（不该发生）记成失败，免得界面停在上一次的结论
    for (final s in servers) {
      fresh.putIfAbsent(
        s.url,
        () => Po0Result(kind: Po0ResultKind.failed, message: '核心无响应', date: now, slot: po0SlotFromUrl(s.url)),
      );
    }
    _record(fresh);
  }

  void _recordFailure(List<Po0Server> servers, String reason) {
    final now = DateTime.now();
    _record({
      for (final s in servers)
        s.url: Po0Result(kind: Po0ResultKind.failed, message: reason, date: now, slot: po0SlotFromUrl(s.url)),
    });
  }

  /// 并入新结论，只留还在列表里的上报地址（上报期间可能删了服务器 / 关了开关），变了才回调。
  void _record(Map<String, Po0Result> fresh) {
    final keep = {for (final s in _servers) s.url};
    final next = {
      for (final e in {..._results, ...fresh}.entries)
        if (keep.contains(e.key)) e.key: e.value,
    };
    if (mapEquals(next, _results)) return;
    _results = next;
    onResults?.call(next);
  }

  void _setPanelServers(List<Po0Server> panel) {
    final same =
        panel.length == _panelServers.length &&
        panel.indexed.every(
          (e) =>
              e.$2.url == _panelServers[e.$1].url &&
              e.$2.name == _panelServers[e.$1].name &&
              e.$2.version == _panelServers[e.$1].version &&
              e.$2.serviceId == _panelServers[e.$1].serviceId &&
              e.$2.urlV2 == _panelServers[e.$1].urlV2 &&
              e.$2.overrideKey == _panelServers[e.$1].overrideKey,
        );
    _panelServers = panel;
    if (!same) onPanelServers?.call(panel);
  }

  /// 一条上报结果的日志文案。token 一律脱敏：[name] 找不到时是上报地址本身，核心回的错误（Go 的 url.Error）也带着整个地址。
  static String describeResult(String name, Po0ReportResult r) => redactPo0(_describe(name, r));

  static String _describe(String name, Po0ReportResult r) {
    if (r.error.isNotEmpty) return 'po0 加白 $name 失败：${r.error}';
    final v = Po0Result.judge(r);
    return switch (v.kind) {
      Po0ResultKind.invalidToken => 'po0 加白 $name 失败：${v.message.isEmpty ? 'po0 token 无效' : v.message}',
      Po0ResultKind.slotConflict || Po0ResultKind.failed => 'po0 加白 $name 失败：${v.message}',
      Po0ResultKind.success || Po0ResultKind.disabled || Po0ResultKind.notApplied =>
        'po0 加白 $name：白名单 ${v.entries?.length ?? 0}/${v.limit ?? '?'}，当前 IP ${v.currentIp ?? '?'}'
            '${v.enabled == false ? '（白名单未启用）' : ''}',
    };
  }

  void _ensureWatchers() {
    _timer ??= Timer.periodic(interval, (_) => unawaited(refresh(force: true)));
    if (_connSub != null) return;
    final seed = currentConnectivity;
    if (seed != null) {
      seed().then((r) => _lastConn ??= r.toSet(), onError: (_) {});
    }
    _connSub = connectivity().listen((results) {
      final set = results.toSet();
      if (_lastConn != null && setEquals(set, _lastConn)) return;
      _lastConn = set;
      if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) return;
      _connDebounce?.cancel();
      _connDebounce = Timer(connectivityDebounce, () => unawaited(report()));
    });
  }

  List<String> _directHosts = const [];

  void _setDirectHosts(List<String> hosts) {
    if (listEquals(hosts, _directHosts)) return;
    _directHosts = hosts;
    onDirectHosts?.call(hosts);
  }

  /// 开关关闭 / 登出 / 账户失效：清空列表、停掉定时器与网络监听，撤掉直连规则。
  /// （登出后还有自己添加的条目时，MeowRoot 随后会再 refresh 一次、只报那些。）
  /// [notify] 为 false 时不回调（provider 销毁时用）。
  void stop({bool notify = true}) {
    _timer?.cancel();
    _timer = null;
    _connDebounce?.cancel();
    _connDebounce = null;
    _pushTimer?.cancel();
    _pushTimer = null;
    _pushAgain = false;
    unawaited(_connSub?.cancel());
    _connSub = null;
    _lastConn = null;
    _servers = const [];
    _refreshedAt = null;
    _refreshAgain = false;
    final hadPanel = _panelServers.isNotEmpty, hadResults = _results.isNotEmpty;
    _panelServers = const [];
    _results = const {};
    if (notify) {
      if (hadPanel) onPanelServers?.call(const []);
      if (hadResults) onResults?.call(const {});
      // 首次 stop 时 _directHosts 可能还是初始空表，但设置里可能留着上次的主机：总是回调一次，由调用方比对
      _directHosts = const [];
      onDirectHosts?.call(const []);
    }
  }
}

final po0ReporterProvider = Provider<Po0Reporter>((ref) {
  final debug = debugPo0Urls;
  final reporter = Po0Reporter(
    // 截图示例（debug）里不发请求
    isEnabled: () => !whitelistDemo && (debug.isNotEmpty || ref.read(meowSettingProvider).po0Enabled),
    fetchServers: () async {
      if (debug.isNotEmpty) {
        return [
          for (final (i, u) in debug.indexed)
            Po0Server(serverId: -1 - i, name: 'debug${i + 1}', ip: Uri.tryParse(u)?.host ?? '', token: '', url: u),
        ];
      }
      final token = ref.read(meowSettingProvider).account.token;
      final client = ref.read(panelClientProvider);
      if (token.isEmpty || client == null) return null;
      return client.po0Servers(token);
    },
    customServers: () => ref.read(meowSettingProvider).po0Custom,
    panelOverrides: () => ref.read(meowSettingProvider).po0PanelOverrides,
    send: (urls) => clashCore.clashInterface.invoke<String>(
      method: ActionMethod.meowPo0Report,
      data: json.encode({'urls': urls}),
      // 核心每个 url 10s 超时、并发发出；再留几秒给桥层
      timeout: const Duration(seconds: 15),
    ),
    connectivity: () => Connectivity().onConnectivityChanged,
    currentConnectivity: () => Connectivity().checkConnectivity(),
    onDirectHosts: (hosts) {
      final settings = ref.read(meowSettingProvider);
      if (listEquals(settings.po0DirectHosts, hosts)) return;
      ref.read(meowSettingProvider.notifier).updateState((s) => s.copyWith(po0DirectHosts: hosts));
      commonPrint.log(hosts.isEmpty ? 'po0 直连规则已撤掉' : 'po0 直连规则：${hosts.join(', ')}');
      // 与「绕过代理」等覆写同一方式热生效：规则在 patchRawConfig 里拼，连着就重新应用配置
      if (ref.read(isRunningProvider)) globalState.appController.applyProfileDebounce(silence: true);
    },
    onResults: (r) => ref.read(po0ResultsProvider.notifier).state = r,
    onPanelServers: (s) => ref.read(po0PanelServersProvider.notifier).state = s,
    log: commonPrint.log,
  );
  final sub = clashMessage.controller.stream.where(Po0Reporter.isPanelChange).listen((_) => reporter.panelChanged());
  ref.onDispose(() {
    unawaited(sub.cancel());
    reporter.stop(notify: false);
  });
  return reporter;
});

/// 每台 po0 上一次的结论（只在内存里；po0 服务器页每行的结果与槽位气泡）。键 = 上报地址。
final po0ResultsProvider = StateProvider<Map<String, Po0Result>>((ref) => const {});

/// 主控下发的 po0 服务器的原始条目（没套本机覆盖；只在内存里，开关开着、拉到列表后才有）。
/// po0 服务器页列出它们、套上 `po0PanelOverrides` 显示与编辑。
final po0PanelServersProvider = StateProvider<List<Po0Server>>((ref) => const []);
