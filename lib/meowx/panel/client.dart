import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bett_box/common/common.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:shared_preferences/shared_preferences.dart';

import 'crypto.dart';
import 'models.dart';
import 'po0.dart';

typedef PanelFirewallTarget = ({Uri url, bool enabled});

/// 妙妙屋X 主控客户端：证书拉取 / 缓存 / 验签 + 加密 RPC。
/// 自带直连 HttpClient（不走 Bettbox 全局 HttpOverrides 的本地代理，避免 Windows 系统代理模式下成环）。
class PanelClient {
  PanelClient(String base, {Dio? dio, CertCache? cache})
    : base = panelLoginBase(base) ?? (throw const PanelException('请输入有效的用户入口或主控地址')),
      _dio = dio ?? _directDio(),
      _cache = cache ?? const PrefsCertCache();

  /// 发给主控的 User-Agent：主控日志与安全事件里认得出是 MeowX 客户端；启动后由 MeowRoot 补上版本号。
  static String userAgent = 'MeowX (${Platform.isAndroid ? 'Android' : Platform.isWindows ? 'Windows' : Platform.isLinux ? 'Linux' : Platform.operatingSystem})';

  /// `https://host[:port]`，无尾斜杠
  final String base;
  final Dio _dio;
  final CertCache _cache;
  Uint8List? _masterPub;

  String get host => Uri.parse(base).host;

  // 默认端口沿用已保存的域名缓存。其他端口可能连接到持有不同密钥的服务。
  String get _certCacheKey {
    final uri = Uri.parse(base);
    return uri.hasPort ? uri.authority : uri.host;
  }

  static Dio _directDio() {
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 20)));
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
    );
    return dio;
  }

  // ---- DNS 兜底 ----
  // 不开代理时主控请求走系统解析：运营商 DNS 解析不出（或给了个连不上的地址）就登不进去。
  // 连接阶段失败时用 **按 IP 访问** 的 DoH 重新解析一次（所以它自己不依赖系统解析），把地址钉进一个
  // 临时 Dio 重试。TLS 仍然按原域名做 SNI 与证书校验（SecureSocket.secure 的 host:），只是 TCP 连到
  // 钉好的 IP —— Cloudflare 这类前置不给正确 SNI 是会直接 403 的。
  // 只治「解析不出 / 连不上」；如果是那个 IP 本身被墙（DoH 也只会给回同一个地址），这条路救不了。
  static const _dohEndpoints = [
    'https://1.1.1.1/dns-query', // Cloudflare，证书带 IP SAN
    'https://223.5.5.5/resolve', // AliDNS，1.1.1.1 不通时兜底
  ];

  String? _pinnedIP;

  /// 这一次失败是不是「还没连上」：只有这种才值得换个地址重试。
  static bool _isConnectStage(DioException e) =>
      e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout;

  /// 从 DoH 的 JSON 应答里取第一个 A 记录（type 1）。
  static String? parseDohAnswer(dynamic body) {
    final answers = body is Map ? body['Answer'] : null;
    if (answers is! List) return null;
    for (final a in answers) {
      if (a is! Map) continue;
      if (a['type'] != 1) continue;
      final ip = a['data']?.toString().trim() ?? '';
      if (ip.isNotEmpty && InternetAddress.tryParse(ip) != null) return ip;
    }
    return null;
  }

  Future<String?> _dohLookup(String name) async {
    final dio = _directDio();
    for (final ep in _dohEndpoints) {
      try {
        final res = await dio.get<dynamic>(
          ep,
          queryParameters: {'name': name, 'type': 'A'},
          options: Options(
            responseType: ResponseType.json,
            receiveTimeout: const Duration(seconds: 8),
            headers: {'accept': 'application/dns-json', HttpHeaders.userAgentHeader: userAgent},
          ),
        );
        final ip = parseDohAnswer(res.data);
        if (ip != null) {
          commonPrint.log('MeowX panel: $name 经 $ep 解析为 $ip');
          return ip;
        }
      } catch (e) {
        commonPrint.log('MeowX panel: DoH $ep 失败 $e');
      }
    }
    return null;
  }

  /// 把 TCP 目标钉到 [ip]，TLS 仍按原域名握手。
  Dio _pinnedDio(String ip) {
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 20)));
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient()..findProxy = (_) => 'DIRECT';
        client.connectionFactory = (uri, _, _) {
          final port = uri.hasPort && uri.port != 0 ? uri.port : (uri.scheme == 'https' ? 443 : 80);
          final raw = Socket.connect(ip, port, timeout: const Duration(seconds: 15));
          final socket = uri.scheme == 'https'
              ? raw.then<Socket>((s) => SecureSocket.secure(s, host: uri.host))
              : raw;
          return Future.value(ConnectionTask.fromSocket(socket, () {}));
        };
        return client;
      },
    );
    return dio;
  }

  /// 发一次请求：连接阶段失败就 DoH 换地址重试一次。[send] 必须每次自己构造请求体
  /// （rpc 的 body 是一次性的 Stream，复用会发出空包）。
  Future<T> _send<T>(Future<T> Function(Dio dio) send) async {
    final pinned = _pinnedIP;
    try {
      return await send(pinned == null ? _dio : _pinnedDio(pinned));
    } on DioException catch (e) {
      if (!_isConnectStage(e)) rethrow;
      _pinnedIP = null;
      if (InternetAddress.tryParse(host) != null) rethrow; // 本来就是 IP，没什么可解析的
      final ip = await _dohLookup(host);
      if (ip == null) rethrow;
      final result = await send(_pinnedDio(ip));
      _pinnedIP = ip;
      return result;
    }
  }

  /// 主控 X25519 公钥：缓存命中即用（后台重拉），否则拉取 `/api/secure/cert` 验签后缓存。
  Future<Uint8List> masterPub({bool refresh = false}) async {
    if (_masterPub != null && !refresh) return _masterPub!;
    final cached = refresh ? null : await _cache.read(_certCacheKey);
    if (cached != null) {
      _masterPub = cached;
      // 后台刷新，失败不影响本次
      unawaited(_fetchCert().then((p) {
        _masterPub = p;
      }, onError: (Object e) => commonPrint.log('cert refresh failed: $e')));
      return cached;
    }
    return _masterPub = await _fetchCert();
  }

  Future<Uint8List> _fetchCert() async {
    // 收下所有状态码：主控拿不到证书时回 503 + {"error": 原因}，不收下的话 Dio 直接抛异常，
    // 界面上只剩一大段英文的 DioException，看不出是没填主控地址还是没激活许可证（#1382）
    final Response<dynamic> res;
    try {
      res = await _send(
        (dio) => dio.get<dynamic>(
          '$base/api/secure/cert',
          options: Options(
            responseType: ResponseType.json,
            receiveTimeout: const Duration(seconds: 15),
            headers: {HttpHeaders.userAgentHeader: userAgent},
            validateStatus: (_) => true,
          ),
        ),
      );
    } on DioException catch (e) {
      throw PanelException('无法连接主控：${e.message ?? e.type.name}');
    }
    if (res.statusCode != 200 || res.data is! Map) {
      // 主控出错时回的一定是 JSON；出错码配上非 JSON（HTML 页 / 空）是主控前面的 CDN / 反代回的，主控本身没答
      final reason = res.data is! Map
          ? '应答不是来自主控（多半是主控前面的 CDN / 反向代理），请确认主控地址与反代设置'
          : certErrorReason(res.data);
      throw PanelException('无法获取主控证书（HTTP ${res.statusCode}）${reason.isEmpty ? '' : '：$reason'}');
    }
    final json = (res.data as Map).cast<String, dynamic>();
    // 验签在后台 isolate 里做：每个实例用缓存证书起步后的这次后台重拉，不该卡界面线程
    final pub = await MeowCrypto.verifyCertOffThread(json, host: host);
    final expire = switch (json['expireUnix']) {
      int v => v,
      num v => v.toInt(),
      String v => int.tryParse(v) ?? 0,
      _ => 0,
    };
    await _cache.write(_certCacheKey, pub, expire);
    return pub;
  }

  /// 加密 RPC：内层 JSON = payload 平铺 + path / method / token? / ts / nonce；不看 HTTP 状态码，只看解密后的 JSON。
  Future<Map<String, dynamic>> rpc(
    String path, {
    String method = 'POST',
    Map<String, dynamic> payload = const {},
    String? token,
  }) async => (await rpcWithStatus(path, method: method, payload: payload, token: token)).body;

  /// 同 [rpc]，另带回 HTTP 状态码：主控的 RPC 保留业务状态码（喵窝管理接口按 401 / 403 / 409 / 429 / 502 分别处理；
  /// 喵窝设备中继的接口按 400 / 403 / 404 / 409 / 429 分别处理，404 还要分清「接口不存在」与「设备不存在」）。
  Future<({int status, Map<String, dynamic> body})> rpcWithStatus(
    String path, {
    String method = 'POST',
    Map<String, dynamic> payload = const {},
    String? token,
  }) async {
    return _sendRpc(path, method, payload, token, await masterPub(),
        refreshOnRejection: path == '/login' || path.startsWith('/login/'));
  }

  Future<({int status, Map<String, dynamic> body})> _sendRpc(
    String path, String method, Map<String, dynamic> payload, String? token, Uint8List pub, {
    required bool refreshOnRejection,
  }) async {
    final inner = <String, dynamic>{
      ...payload,
      'path': path,
      'method': method,
      if (token != null && token.isNotEmpty) 'token': token,
      'ts': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'nonce': _uuid(),
    };
    final ephemeral = await MeowCrypto.newEphemeral();
    // 上行 / 下行两把密钥一次派生（共享密钥只做一次标量乘），下面解包时不再重算
    final keys = await MeowCrypto.rpcKeys(ephemeral: ephemeral, masterPub: pub);
    final envelope = await MeowCrypto.sealRpcRequest(
      ephemeral: ephemeral,
      masterPub: pub,
      plain: utf8.encode(json.encode(inner)),
      key: keys.c2s,
    );
    final Response<List<int>> res;
    try {
      res = await _send(
        (dio) => dio.post<List<int>>(
          '$base/api/secure/rpc',
          data: Stream.fromIterable([envelope]),
          options: Options(
            headers: {
              Headers.contentTypeHeader: 'application/octet-stream',
              Headers.contentLengthHeader: envelope.length,
              HttpHeaders.userAgentHeader: userAgent,
            },
            responseType: ResponseType.bytes,
            receiveTimeout: const Duration(seconds: 20),
            validateStatus: (_) => true,
          ),
        ),
      );
    } on DioException catch (e) {
      throw PanelException('无法连接主控：${e.message ?? e.type.name}');
    }
    final body = res.data ?? const [];
    final Uint8List plain;
    try {
      plain = await MeowCrypto.openRpcResponse(ephemeral: ephemeral, masterPub: pub, body: body, key: keys.s2c);
    } catch (_) {
      final contentType = res.headers[Headers.contentTypeHeader]?.firstOrNull?.split(';').first.trim().toLowerCase();
      if (refreshOnRejection && res.statusCode == 400 && contentType == 'application/json' && _badEnvelope(body)) {
        // 主控在分发前拒绝了旧密钥，一次性码尚未兑换。仅用重新验签且已变更的密钥再发一次。
        final fresh = await masterPub(refresh: true);
        if (!listEquals(pub, fresh)) {
          return _sendRpc(path, method, payload, token, fresh, refreshOnRejection: false);
        }
        throw const PanelException('主控拒绝了加密请求，请检查用户入口是否连接到同一台主控');
      }
      if (contentType == 'text/html') {
        throw PanelException('$base/api/secure/rpc 返回了网页（HTTP ${res.statusCode}），请检查用户入口的反向代理');
      }
      if (body.length < 12 + 16) {
        throw PanelException('主控响应异常（HTTP ${res.statusCode}）');
      }
      // 主控可能换了密钥：丢弃缓存证书重拉一次
      await _cache.clear(_certCacheKey);
      _masterPub = null;
      throw PanelException('主控响应无法解密，请重试');
    }
    final status = res.statusCode ?? 200;
    final Object? decoded;
    try {
      decoded = json.decode(utf8.decode(plain));
    } on FormatException {
      // 内层应答不是 JSON（老主控对不认识的路径回纯文本的 404）：只带回状态码，body 为空，由调用方按状态码说明
      return (status: status, body: <String, dynamic>{});
    }
    if (decoded is Map) return (status: status, body: decoded.cast<String, dynamic>());
    return (status: status, body: <String, dynamic>{'data': decoded});
  }

  static bool _badEnvelope(List<int> body) {
    try {
      final error = json.decode(utf8.decode(body));
      return error is Map && error['error'] == 'bad envelope';
    } on FormatException {
      return false;
    }
  }

  static String _uuid() {
    final b = MeowCrypto.randomBytes(16);
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  // ---- 业务 ----

  static String? _error(Map<String, dynamic> r) {
    if (r['success'] == false || r['error'] != null || r['message'] != null && r['token'] == null && r['requires_2fa'] != true) {
      return (r['error'] ?? r['message'] ?? '请求失败').toString();
    }
    return null;
  }

  Future<LoginResult> login({required String username, required String password}) async {
    final r = await rpc('/login', payload: {'username': username, 'password': password, 'remember_me': true, 'turnstile_token': ''});
    return _loginResult(r);
  }

  Future<LoginResult> login2fa({required String twoFactorToken, required String code}) async {
    return _loginResult(await rpc('/login/2fa', payload: {'two_factor_token': twoFactorToken, 'code': code}));
  }

  Future<LoginResult> loginRecovery({required String twoFactorToken, required String recoveryCode}) async {
    return _loginResult(await rpc('/login/recovery', payload: {'two_factor_token': twoFactorToken, 'recovery_code': recoveryCode}));
  }

  /// 扫码登录：一次性码，无 token
  Future<LoginResult> loginQr(String code) async => _loginResult(await rpc('/login/qr', payload: {'code': code}));

  LoginResult _loginResult(Map<String, dynamic> r) {
    if (r['requires_2fa'] == true) {
      return LoginNeeds2FA(r['two_factor_token']?.toString() ?? '');
    }
    final ok = LoginSuccess.tryParse(r);
    if (ok != null) return ok;
    throw PanelException(_error(r) ?? '登录失败');
  }

  /// 订阅令牌（与会话 token 不同）
  Future<String> subscriptionToken(String token) async {
    final r = await rpc('/user/token', method: 'GET', token: token);
    final t = r['token']?.toString();
    if (t == null || t.isEmpty) throw PanelException(_error(r) ?? '未拿到订阅令牌');
    return t;
  }

  Future<List<RemoteSubscription>> subscriptions(String token) async {
    final r = await rpc('/subscriptions', method: 'GET', token: token);
    final err = _error(r);
    if (err != null && r['subscriptions'] == null && r['items'] == null && r['data'] == null) throw PanelException(err);
    return RemoteSubscription.parseList(r.containsKey('data') && r['data'] is List && r.length == 1 ? r['data'] : r);
  }

  /// 个人资料（昵称 / 头像）。主控回的是出错应答时抛 [PanelException]。
  Future<AccountProfile> profile(String token) async {
    final r = await rpc('/user/profile', method: 'GET', token: token);
    final p = AccountProfile.tryParse(r);
    if (p == null) throw PanelException(_error(r) ?? '未拿到个人资料');
    return p;
  }

  /// 主控功能开关（回程金牌 / 解锁检测）。
  Future<PanelFeatures> features(String token) async {
    return PanelFeatures.parse(await rpc('/user/features', method: 'GET', token: token));
  }

  Future<List<NodeUnlocks>> unlocks(String token) async {
    return NodeUnlocks.parseList(await rpc('/user/unlocks', method: 'GET', token: token));
  }

  Future<List<NodeMedal>> returnRoutes(String token) async {
    final r = await rpc('/user/return-routes', method: 'GET', token: token);
    return NodeMedal.parseList(r);
  }

  /// 测速榜上传凭证（`POST /user/speedtest/grant`，规格 speedtest-board.md §4）：主控代已登录用户向许可证服务要一张绑定
  /// [payloadHash]（上传正文的 sha256）的凭证。只看 `success`；拿不到（主控旧、没许可证、限流、连不上）回 null，不抛——
  /// 客户端退回匿名上传，不打扰用户。
  Future<String?> speedTestGrant(String token, String payloadHash) async {
    if (token.isEmpty) return null;
    try {
      final r = await rpc('/user/speedtest/grant', payload: {'payload_hash': payloadHash}, token: token);
      final grant = r['grant'];
      if (r['success'] == true && grant is String && grant.isNotEmpty) return grant;
    } catch (_) {}
    return null;
  }

  /// 主控下发的上报地址与开关状态。连接节点失败时仍需使用关闭状态下的地址。
  Future<PanelFirewallTarget?> firewallReportTarget(String token) async {
    final reply = await rpc('/user/firewall-token', method: 'GET', token: token);
    final address = reply['report_url'];
    if (reply['success'] != true || address is! String) {
      return null;
    }
    final uri = Uri.tryParse(address);
    if (uri == null || !['https', 'http'].contains(uri.scheme) ||
        uri.host.isEmpty || uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
      return null;
    }
    final segments = uri.pathSegments;
    if (segments.length < 4 ||
        segments[segments.length - 4] != 'api' ||
        segments[segments.length - 3] != 'fw' ||
        segments[segments.length - 2].isEmpty ||
        segments.last != 'add') {
      return null;
    }
    return (url: uri, enabled: reply['enabled'] != false);
  }

  /// 用户登记的 po0 服务器列表（客户端 IP 加白目标）；没有时为空列表。未登录 / 出错抛 [PanelException]。
  /// 每一条记下这台主控的主机名（本机覆盖按 `<主控主机名>#<server_id>` 认）。
  Future<List<Po0Server>> po0Servers(String token) async {
    final r = await rpc('/user/po0-servers', method: 'GET', token: token);
    final err = _error(r);
    if (err != null && r['servers'] == null) throw PanelException(err);
    return Po0Server.parse(r, panelHost: host);
  }
}

/// 主控 /api/secure/cert 失败时回的 {"error", "code", "cause"?, "retry_after"?} 转成给人看的原因。
/// code 见主控 internal/handler/app_secure.go：no_domain / no_license / domain_claimed / backoff / issuer_error，
/// 口径同面板的「客户端证书状态」（前端 src/lib/app-cert-error.ts）；不带 code 的老主控按 error 文本认。
/// 认不出的原样带上，不是 JSON（反代返回的 HTML / 404 页）时为空。
String certErrorReason(Object? data) {
  if (data is! Map) return '';
  final raw = (data['error']?.toString() ?? '').trim();
  final code = (data['code']?.toString() ?? '').trim();
  if (raw.isEmpty && code.isEmpty) return '';
  final retryAfter = switch (data['retry_after']) {
    num v => v.toInt(),
    String v => int.tryParse(v.trim()) ?? 0,
    _ => 0,
  };
  return _describeCertError(code, raw, cause: (data['cause']?.toString() ?? '').trim(), retryAfter: retryAfter);
}

const _certStatusHint = '管理员可在面板「系统设置 → 主控地址 → 客户端证书状态」查看';

String _describeCertError(String code, String raw, {String cause = '', int retryAfter = 0}) {
  // 按 error 文本认只给不带 code 的老主控用:带了 code 时 error 里也可能含这些片段
  // (退避中的 error 就是「license is not configured(29s 后重试)」),先按文本认会把退避信息吞掉。
  final legacy = code.isEmpty;
  if (code == 'no_domain' || (legacy && raw.contains('未配置对外域名'))) {
    return '主控还没填对外域名，请管理员在面板「系统设置 → 主控地址」填好后重试';
  }
  if (code == 'no_license' || (legacy && raw.contains('license is not configured'))) return '主控尚未激活许可证，无法登录客户端';
  if (code == 'domain_claimed' || (legacy && raw.contains('claimed by another license'))) {
    return '主控地址的域名已绑定在另一份许可证名下';
  }
  if (code == 'backoff') {
    // 别的请求正在签发（主控回「证书签发中」、不带 cause）不是失败，稍后重试即可
    if (retryAfter <= 0 || (cause.isEmpty && raw.contains('签发中'))) return '主控正在签发证书，请稍后重试';
    final wait = '上次签发证书失败，约 $retryAfter 秒后自动重试';
    if (cause.isNotEmpty && cause != 'backoff') return '$wait；${_describeCertError(cause, raw)}';
    return raw.isEmpty ? wait : '$wait；原因：$raw（$_certStatusHint）';
  }
  if (code == 'issuer_error') return '主控向许可证服务申请证书失败：${raw.isEmpty ? '未知错误' : raw}（$_certStatusHint）';
  return raw;
}

class PanelException implements Exception {
  const PanelException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 主控证书缓存：`masterCert.<host>` = {pub, expire}
abstract class CertCache {
  const CertCache();
  Future<Uint8List?> read(String host);
  Future<void> write(String host, Uint8List pub, int expireUnix);
  Future<void> clear(String host);
}

class PrefsCertCache extends CertCache {
  const PrefsCertCache();

  @override
  Future<Uint8List?> read(String host) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('masterCert.$host');
    if (raw == null) return null;
    try {
      final m = json.decode(raw) as Map;
      final expire = (m['expire'] as num).toInt();
      if (expire <= DateTime.now().millisecondsSinceEpoch ~/ 1000) return null;
      final pub = base64.decode(m['pub'] as String);
      return pub.length == 32 ? Uint8List.fromList(pub) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String host, Uint8List pub, int expireUnix) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('masterCert.$host', json.encode({'pub': base64.encode(pub), 'expire': expireUnix}));
  }

  @override
  Future<void> clear(String host) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('masterCert.$host');
  }
}

class MemoryCertCache extends CertCache {
  MemoryCertCache();
  final Map<String, (Uint8List, int)> _m = {};
  @override
  Future<Uint8List?> read(String host) async => _m[host]?.$1;
  @override
  Future<void> write(String host, Uint8List pub, int expireUnix) async => _m[host] = (pub, expireUnix);
  @override
  Future<void> clear(String host) async => _m.remove(host);
}
