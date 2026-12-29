// 面板返回的数据模型与纯解析函数（可单测）。
import 'node_match.dart';
import 'unlock_catalog.dart';

/// 「我的订阅」条目。
class RemoteSubscription {
  const RemoteSubscription({
    required this.name,
    required this.filename,
    required this.subscriptionPath,
    this.expireAt,
    this.trafficUsed,
    this.trafficTotal,
  });

  final String name;
  final String filename;
  final String subscriptionPath;
  final DateTime? expireAt;

  /// 旧面板缺失 → null
  final int? trafficUsed, trafficTotal;

  /// 顶层数组或 `subscriptions | items | data` 包裹
  static List<RemoteSubscription> parseList(dynamic json) {
    final list = switch (json) {
      List l => l,
      Map m => (m['subscriptions'] ?? m['items'] ?? m['data']) is List ? (m['subscriptions'] ?? m['items'] ?? m['data']) as List : const [],
      _ => const [],
    };
    return [
      for (final e in list)
        if (e is Map)
          RemoteSubscription(
            name: e['name']?.toString() ?? e['filename']?.toString() ?? '订阅',
            filename: e['filename']?.toString() ?? '',
            subscriptionPath: e['subscription_path']?.toString() ?? '',
            expireAt: DateTime.tryParse(e['expire_at']?.toString() ?? ''),
            trafficUsed: _int(e['traffic_used']),
            trafficTotal: _int(e['traffic_total']),
          ),
    ];
  }

  /// 下载地址：`base + subscription_path` 优先，回退 `/api/clash/subscribe?token=&filename=&t=clash`。
  /// `subscription_path` 只有是短链（`/x/{code}`）时才自带凭证、原样用；主控关掉短链接（或这份订阅没有短码）时给的是
  /// `/api/clash/subscribe?filename=…`、`/api/user/package-subscribe?assignment_id=…` / `?merged=1`，要补
  /// `token=<订阅令牌>`（主控网页 buildSubscriptionURL 同样这么拼）。以前不补，主控按令牌无效回「⚠️ 订阅已过期 /
  /// ⚠️ 请联系管理员」的占位配置、也没有 profile-title，订阅名落成主控的主机名。与 iOS / macOS `SubAccountStore.importURL` 同规则。
  String downloadUrl(String base, {required String subscriptionToken}) {
    final b = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    if (subscriptionPath.isNotEmpty) {
      final url = subscriptionPath.startsWith('/') ? '$b$subscriptionPath' : '$b/$subscriptionPath';
      final uri = Uri.tryParse(url);
      if (uri == null ||
          _normalizedPath(subscriptionPath).startsWith('/x/') ||
          uri.path.replaceFirst(RegExp(r'/+$'), '').endsWith('/api/user/device-subscribe') ||
          uri.queryParameters.keys.any((k) => k.toLowerCase() == 'device_token' || k.toLowerCase() == 'token') ||
          subscriptionToken.isEmpty) {
        return url;
      }
      return uri.replace(queryParameters: {...uri.queryParameters, 'token': subscriptionToken}).toString();
    }
    final q = Uri(queryParameters: {'token': subscriptionToken, 'filename': filename, 't': 'clash'}).query;
    return '$b/api/clash/subscribe?$q';
  }
}

int? _int(dynamic v) => switch (v) {
  int i => i,
  num n => n.toInt(),
  String s => int.tryParse(s),
  _ => null,
};

/// 登录结果：拿到 token，或需要二步验证。
sealed class LoginResult {
  const LoginResult();
}

class LoginSuccess extends LoginResult {
  const LoginSuccess({required this.token, required this.username, required this.nickname, required this.avatarUrl});
  final String token, username, nickname, avatarUrl;

  static LoginSuccess? tryParse(Map<String, dynamic> json) {
    final token = json['token']?.toString();
    if (token == null || token.isEmpty) return null;
    final username = json['username']?.toString() ?? '';
    return LoginSuccess(
      token: token,
      username: username,
      nickname: (json['nickname']?.toString() ?? '').isNotEmpty ? json['nickname'].toString() : username,
      avatarUrl: json['avatar_url']?.toString() ?? '',
    );
  }
}

/// 个人资料里账户卡要的两项（`GET /user/profile`，字段同登录应答）：显示名与头像地址。
class AccountProfile {
  const AccountProfile({required this.nickname, required this.avatarUrl});
  final String nickname, avatarUrl;

  /// 没有 `username` 的（主控的出错应答 `{"error": …}`）返回 null：调用方不动现有的昵称和头像，
  /// 别把一次会话过期当成「用户把头像删了」。
  static AccountProfile? tryParse(Map<String, dynamic> json) {
    final username = json['username']?.toString() ?? '';
    if (username.isEmpty) return null;
    final nickname = json['nickname']?.toString() ?? '';
    return AccountProfile(
      nickname: nickname.isNotEmpty ? nickname : username,
      avatarUrl: json['avatar_url']?.toString() ?? '',
    );
  }
}

/// 头像地址补成绝对的。在主控上传的头像给的是站内路径（`/api/user/avatar/<key>?v=<时间戳>`，不带鉴权就能取），
/// 要接在主控地址后面才取得到——原样交给 Image.network 加载不出来，一直是品牌头像。
/// 用户自己填的外链原样返回；空 = 没设头像。[base] 是主控地址（`https://host[:port]`）。
String absoluteAvatarUrl(String raw, String base) {
  final s = raw.trim();
  if (s.isEmpty) return '';
  final uri = Uri.tryParse(s);
  if (uri == null || uri.hasScheme || !s.startsWith('/')) return s;
  final b = Uri.tryParse(base.trim());
  if (b == null || !b.hasScheme || b.host.isEmpty) return s;
  return b.resolveUri(uri).toString();
}

class LoginNeeds2FA extends LoginResult {
  const LoginNeeds2FA(this.twoFactorToken);
  final String twoFactorToken;
}

/// 节点回程奖牌。
class ReturnRoute {
  const ReturnRoute({required this.carrier, this.region, required this.routeType, required this.gold});
  final String carrier;
  final String? region;
  final String routeType;
  final bool gold;
}

class NodeMedal {
  const NodeMedal({required this.name, required this.medal, required this.routes, this.key});
  final String name;

  /// gold | silver
  final String medal;
  final List<ReturnRoute> routes;

  /// 订阅里这个节点的 type / server / port（新主控才带）：名字对不上时按它认，见 [NodeMatchKey]。
  final NodeMatchKey? key;

  /// 展示内容是否相同（不看名字与键）。
  bool samePayload(NodeMedal other) {
    if (medal != other.medal || routes.length != other.routes.length) return false;
    for (var i = 0; i < routes.length; i++) {
      final a = routes[i], b = other.routes[i];
      if (a.carrier != b.carrier || a.region != b.region || a.routeType != b.routeType || a.gold != b.gold) return false;
    }
    return true;
  }

  /// 按名字建索引（同名后写的生效）。
  static Map<String, NodeMedal> index(List<NodeMedal> list) => {for (final m in list) m.name: m};

  static Map<String, NodeMedal> parse(dynamic json) => index(parseList(json));

  /// 主控给的全部条目（同名的几个协议都在）。
  static List<NodeMedal> parseList(dynamic json) {
    if (json is! Map || json['success'] != true || json['nodes'] is! List) return const [];
    final out = <NodeMedal>[];
    for (final n in json['nodes'] as List) {
      if (n is! Map) continue;
      final name = n['name']?.toString() ?? '';
      final medal = n['medal']?.toString() ?? '';
      if (name.isEmpty || medal.isEmpty) continue;
      out.add(NodeMedal(
        name: name,
        medal: medal,
        key: NodeMatchKey.of(type: n['type'], server: n['server'], port: n['port']),
        routes: [
          for (final r in (n['routes'] is List ? n['routes'] as List : const []))
            if (r is Map)
              ReturnRoute(
                carrier: r['carrier']?.toString() ?? '',
                region: r['region']?.toString(),
                routeType: r['route_type']?.toString() ?? '',
                gold: r['gold'] == true,
              ),
        ],
      ));
    }
    return out;
  }
}

/// 浏览器里的用户门户和扫码登录共用一套地址整理规则，保留自定义部署的路径前缀。
String? panelLoginBase(String raw) {
  final input = raw.trim();
  final hasScheme = RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false).hasMatch(input);
  final uri = Uri.tryParse(hasScheme ? input : 'https://$input');
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.host.isEmpty || uri.userInfo.isNotEmpty || uri.host.contains(' ')) {
    return null;
  }
  const pages = {
    'login', 'app-login', 'change-password', 'settings', 'nodes', 'packages', 'subscription',
    'subscribe-files', 'user-exits', 'user', 'dashboard', 'subscriptions', 'x', 't', 'api',
  };
  final prefix = uri.pathSegments.takeWhile((part) => !pages.contains(part)).where((part) => part.isNotEmpty);
  return Uri.parse(uri.origin).replace(pathSegments: prefix).toString();
}

/// 深链解析：`miaomiaowu://login?host=<base>&code=<一次性码>`（host 缺 scheme 补 https）。
({String base, String code})? parseLoginLink(Uri uri) {
  if (uri.scheme != 'miaomiaowu' || uri.host != 'login') return null;
  final base = panelLoginBase(uri.queryParameters['host'] ?? '');
  final code = uri.queryParameters['code'] ?? '';
  return base == null || code.isEmpty ? null : (base: base, code: code);
}

/// 主控开了哪些「节点附加信息」功能：没开的既不调接口也不显示图标。
class PanelFeatures {
  const PanelFeatures({this.returnRoutes = false, this.unlockCheck = false});
  final bool returnRoutes, unlockCheck;

  static PanelFeatures parse(dynamic json) {
    if (json is! Map || json['success'] != true) return const PanelFeatures();
    return PanelFeatures(returnRoutes: json['return_routes'] == true, unlockCheck: json['unlock_check'] == true);
  }
}

/// 单项解锁结论。
class UnlockEntry {
  const UnlockEntry({required this.service, required this.status, this.region});
  final String service, status;
  final String? region;

  UnlockServiceMeta get meta => unlockServiceMeta(service);
  bool get unlocked => isUnlocked(status);

  /// 行内状态文本：普通服务「已解锁 · HK」；信息类服务 yes 时只显示 region。
  String get statusText {
    if (meta.info && status == 'yes') return (region?.isNotEmpty ?? false) ? region! : '—';
    final label = unlockStatusMeta(status).label;
    return (region?.isNotEmpty ?? false) ? '$label · $region' : label;
  }
}

/// 解锁徽标三态：全部解锁 / 部分解锁 / 一个都没解锁（三端同一套）。
enum UnlockLevel {
  full('全部解锁'),
  partial('部分解锁'),
  none('未解锁');

  const UnlockLevel(this.label);
  final String label;
}

/// 徽标 / 头行 / 分类标签共用口径，与主控一致（前端 UnlockHoverIcon、后端 summarizeNodeUnlocks；三端同一套）：
/// 检测失败的不进分子分母；地区 · 信息类照常计数，yes 算解锁。
/// 以前客户端把信息类排除在外，同一个节点主控显示 20/21、客户端是 13/14，颜色也对不上。
class UnlockSummary {
  const UnlockSummary({required this.unlocked, required this.total});
  final int unlocked, total;

  static UnlockSummary of(List<UnlockEntry> entries) {
    final tested = entries.where((e) => !isUnlockCheckFailed(e.status)).toList();
    return UnlockSummary(unlocked: tested.where((e) => e.unlocked).length, total: tested.length);
  }

  UnlockLevel get level {
    if (total > 0 && unlocked >= total) return UnlockLevel.full;
    return unlocked > 0 ? UnlockLevel.partial : UnlockLevel.none;
  }
}

/// 一个节点的解锁结论（按目录顺序）。
class NodeUnlocks {
  const NodeUnlocks({required this.name, required this.entries, this.key});
  final String name;
  final List<UnlockEntry> entries;

  /// 订阅里这个节点的 type / server / port（新主控才带）：名字对不上时按它认，见 [NodeMatchKey]。
  final NodeMatchKey? key;

  /// 展示内容是否相同（不看名字与键）。
  bool samePayload(NodeUnlocks other) {
    if (entries.length != other.entries.length) return false;
    for (var i = 0; i < entries.length; i++) {
      final a = entries[i], b = other.entries[i];
      if (a.service != b.service || a.status != b.status || a.region != b.region) return false;
    }
    return true;
  }

  /// 按名字建索引（同名后写的生效）。
  static Map<String, NodeUnlocks> index(List<NodeUnlocks> list) => {for (final u in list) u.name: u};

  int get unlockedCount => entries.where((e) => e.unlocked).length;
  UnlockSummary get summary => UnlockSummary.of(entries);
  UnlockLevel get level => summary.level;

  /// 按分类分组，组内保持目录顺序；目录里没有的 key 归「其他」。
  Map<UnlockCategory, List<UnlockEntry>> get grouped {
    final sorted = [...entries]..sort((a, b) => _orderOf(a.service).compareTo(_orderOf(b.service)));
    final out = {for (final c in UnlockCategory.values) c: <UnlockEntry>[]};
    for (final e in sorted) {
      out[e.meta.category]!.add(e);
    }
    return out;
  }

  static int _orderOf(String key) {
    final i = unlockServices.indexWhere((s) => s.key == key);
    return i == -1 ? 999 : i;
  }

  static Map<String, NodeUnlocks> parse(dynamic json) => index(parseList(json));

  /// 主控给的全部有结论的条目（同名的几个协议都在）。
  static List<NodeUnlocks> parseList(dynamic json) {
    if (json is! Map || json['success'] != true || json['nodes'] is! List) return const [];
    final out = <NodeUnlocks>[];
    for (final n in json['nodes'] as List) {
      if (n is! Map) continue;
      final name = n['name']?.toString() ?? '';
      final list = n['unlocks'];
      if (name.isEmpty || list is! List) continue;
      final entries = [
        for (final u in list)
          if (u is Map && (u['service']?.toString().isNotEmpty ?? false))
            UnlockEntry(service: u['service'].toString(), status: u['status']?.toString() ?? 'failed', region: u['region']?.toString()),
      ];
      if (entries.isNotEmpty) {
        out.add(NodeUnlocks(name: name, entries: entries, key: NodeMatchKey.of(type: n['type'], server: n['server'], port: n['port'])));
      }
    }
    return out;
  }
}

/// 登录后自动导入哪一份（null = 不自动导入）：当前没在用订阅（内置直连档 / 没有档）、本机还没有这个主控的订阅、
/// 账户下恰好一份。多份不替用户选，在用别家订阅时也不替用户换。与 iOS / macOS 端同一套规则。
/// [host] 是主控地址（`https://host[:port]`），按主机名与本机各订阅的地址比；另外这一份按 [notDownloadedSubscriptions]
/// 的规则已在本机（开了「订阅域名」、本机那份挂在别的域名上）也不导入。
RemoteSubscription? autoImportCandidate({
  required List<RemoteSubscription> remote,
  required String host,
  required Iterable<String> localUrls,
  required bool usingSubscription,
}) {
  final h = Uri.tryParse(host)?.host.toLowerCase() ?? '';
  if (usingSubscription || remote.length != 1 || h.isEmpty) return null;
  final hasLocal = localUrls.any((u) => u.isNotEmpty && Uri.tryParse(u)?.host.toLowerCase() == h);
  if (hasLocal) return null;
  return notDownloadedSubscriptions(remote: remote, host: host, localUrls: localUrls).firstOrNull;
}

/// 账户下还没下载到本机的订阅（首页切换菜单的「账户订阅 · 未下载」），与 iOS / macOS 的 `SubAccountStore.notDownloaded` 同一套规则：
/// - 短链路径（`subscription_path`，可能不带前导斜杠、可能带查询串）与本机某份订阅地址的**路径**相同就算已下载，**不比主机名**：
///   开了主控的「订阅域名」后，本机那份可能挂在别的域名上；
/// - 只有 filename 的旧式地址：本机有「主控同主机 + 路径 `/api/clash/subscribe` + 查询参数 filename 相同」的那份才算；
///   不知道主控地址（[host] 空）时这条认不出，短链照认。
/// [host] 是主控地址（`https://host[:port]`）；[localUrls] 里的空串（内置直连档、本地配置）不参与比较。
List<RemoteSubscription> notDownloadedSubscriptions({
  required List<RemoteSubscription> remote,
  required String host,
  required Iterable<String> localUrls,
}) {
  final locals = [
    for (final u in localUrls)
      if (u.isNotEmpty) ?Uri.tryParse(u),
  ];
  final localPaths = {
    for (final u in locals)
      if (_normalizedPath(u.path).startsWith('/x/')) _normalizedPath(u.path),
  };
  final localApis = {for (final u in locals) ?_apiIdentity(u)};
  final h = Uri.tryParse(host)?.host.toLowerCase() ?? '';
  return [
    for (final s in remote)
      if (!_isDownloaded(s, locals, localPaths, localApis, h)) s,
  ];
}

bool _isDownloaded(RemoteSubscription s, List<Uri> locals, Set<String> localPaths, Set<String> localApis, String host) {
  final sub = s.subscriptionPath.isEmpty ? null : Uri.tryParse(s.subscriptionPath);
  if (sub != null && sub.path.isNotEmpty) {
    final path = _normalizedPath(sub.path);
    if (path.startsWith('/x/')) {
      if (localPaths.contains(path)) return true;
    } else if (host.isNotEmpty) {
      // 主控关了短链接时的接口地址：同一个路径（如 /api/user/package-subscribe）下靠 assignment_id 等区分，只比路径会把几份套餐当成一份
      final id = _apiIdentity(Uri(scheme: 'https', host: host, path: path, query: sub.hasQuery ? sub.query : null));
      if (id != null && localApis.contains(id)) return true;
    }
  }
  if (host.isEmpty || s.filename.isEmpty) return false;
  return locals.any(
    (u) =>
        u.host.toLowerCase() == host &&
        _normalizedPath(u.path) == '/api/clash/subscribe' &&
        u.queryParameters['filename'] == s.filename,
  );
}

/// 接口式订阅地址的身份：主机 + 路径 + 除 token / t 以外的查询参数（排好序）。短链与没有主机的地址返回 null。
String? _apiIdentity(Uri u) {
  final host = u.host.toLowerCase();
  final path = _normalizedPath(u.path);
  if (host.isEmpty || path == '/' || path.startsWith('/x/')) return null;
  final query = [
    for (final e in u.queryParameters.entries)
      if (e.key != 'token' && e.key != 't') '${e.key}=${e.value}',
  ]..sort();
  return '$host$path?${query.join('&')}';
}

/// `x/abc/` → `/x/abc`：补前导斜杠、去结尾斜杠，路径比较不受写法影响。
String _normalizedPath(String path) {
  var p = path.startsWith('/') ? path : '/$path';
  while (p.length > 1 && p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  return p;
}
