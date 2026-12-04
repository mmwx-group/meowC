// 本地规则同步到主控（规格 MeowX 仓库 Design/local-rules.md §3）：线上格式、请求体、应答解析、本机的同步状态、
// 能不能同步的判断。都是纯函数与值类型，可单测；发请求与落盘在 state/local_rules_sync.dart。
// 与 iOS / macOS 的 `LocalRulesSync.swift` + `LocalRulesSyncStore` 同一口径。这里不出给用户看的文字：
// 不能同步的原因、出错的种类都是值，界面经 `pages/settings/local_rules_text.dart` 的 `LocalRulesText` 换成当前语言的句子。

import 'package:bett_box/models/meow.dart';
import 'package:collection/collection.dart';

import '../config/mesh_whitelist.dart';
import '../config/subscription_meta.dart';
import '../state/custom_rules.dart';

// ---- 线上格式 ----

/// 线上的一条：`{"match": "suffix", "value": "openai.com", "action": "proxy", "group": "🤖 AI"}`（不带组的不写 `group`）。
/// match 的线上写法 `domain` / `suffix` / `ip` 就是枚举名。
Map<String, dynamic> localRuleWire(MeowCustomRule rule) {
  final group = rule.action == MeowRuleAction.proxy ? rule.group : null;
  return {
    'match': rule.match.name,
    'value': rule.value,
    'action': rule.action.name,
    if (group != null && group.isNotEmpty) 'group': group,
  };
}

/// 只带身份的那种（`remove` 列表）
Map<String, dynamic> localRuleWireIdentity(MeowCustomRule rule) => {'match': rule.match.name, 'value': rule.value};

/// 线上的一条 → 规则；match / action 不认识、没有值返回 null。
MeowCustomRule? localRuleFromWire(Object? obj) {
  if (obj is! Map) return null;
  final match = MeowRuleMatch.values.firstWhereOrNull((m) => m.name == obj['match']);
  final action = MeowRuleAction.values.firstWhereOrNull((a) => a.name == obj['action']);
  final value = obj['value'];
  if (match == null || action == null || value is! String || value.isEmpty) return null;
  final group = obj['group'];
  return localRule(value: value, match: match, action: action, group: group is String ? group : null);
}

/// 线上的（match, value）→ 本机的规则 id（[customRuleId]）；match 不认识返回 null。
String? localRuleIdFromWire(Object? obj) {
  if (obj is! Map) return null;
  final match = MeowRuleMatch.values.firstWhereOrNull((m) => m.name == obj['match']);
  final value = obj['value'];
  if (match == null || value is! String) return null;
  return '${match.name}:$value';
}

/// 指定的组在主控那份订阅里不存在时怎么办
enum LocalRulesOnMissing {
  /// 跳过这条（缺省）
  skip,

  /// 改走主代理组
  main,
}

/// preview / sync 共用的请求体
Map<String, dynamic> localRulesPayload({
  required String subKey,
  required List<MeowCustomRule> rules,
  List<MeowCustomRule> remove = const [],
  LocalRulesOnMissing onMissing = LocalRulesOnMissing.skip,
}) => {
  'sub_key': subKey,
  'rules': [for (final r in rules) localRuleWire(r)],
  'remove': [for (final r in remove) localRuleWireIdentity(r)],
  'on_missing': onMissing.name,
};

const localRulesPreviewPath = '/user/local-rules/preview';
const localRulesSyncPath = '/user/local-rules/sync';

/// `GET /user/local-rules?sub_key=…` 的路径（加密通道里 path 可以带查询串）
String localRulesListPath(String subKey) => '/user/local-rules?sub_key=${Uri.encodeQueryComponent(subKey).replaceAll('+', '%20')}';

// ---- 应答 ----

enum LocalRulesItemStatus { ok, missingGroup, invalid }

/// 应答里的一条规则
class LocalRulesItem {
  const LocalRulesItem({required this.id, required this.status, this.target, this.line, this.group, this.reason});

  /// 本机的规则 id（[customRuleId]）
  final String id;
  final LocalRulesItemStatus status;

  /// 主控那边实际写的目标（`ok` 时）
  final String? target;

  /// 主控那边的规则行（`ok` 时）
  final String? line;

  /// 缺的那个组（`missing_group` 时）
  final String? group;

  /// 主控给的原因（`invalid` 时，可能没有）
  final String? reason;

  @override
  bool operator ==(Object other) =>
      other is LocalRulesItem &&
      other.id == id &&
      other.status == status &&
      other.target == target &&
      other.line == line &&
      other.group == group &&
      other.reason == reason;

  @override
  int get hashCode => Object.hash(id, status, target, line, group, reason);
}

class LocalRulesCounts {
  const LocalRulesCounts({this.add = 0, this.update = 0, this.unchanged = 0, this.skip = 0, this.remove = 0, this.remoteTotal = 0});

  final int add, update, unchanged, skip, remove, remoteTotal;

  /// 这次会让主控上的内容变的条数
  int get changes => add + update + remove;

  @override
  bool operator ==(Object other) =>
      other is LocalRulesCounts &&
      other.add == add &&
      other.update == update &&
      other.unchanged == unchanged &&
      other.skip == skip &&
      other.remove == remove &&
      other.remoteTotal == remoteTotal;

  @override
  int get hashCode => Object.hash(add, update, unchanged, skip, remove, remoteTotal);
}

/// preview / sync 的应答。宽松解析：缺的字段按空算，不认识的忽略。
class LocalRulesReply {
  const LocalRulesReply({
    this.success = false,
    this.error,
    this.subscriptionOk = false,
    this.subscriptionName = '',
    this.subscriptionReason = '',
    this.templateWrite = false,
    this.templateFilename = '',
    this.templateReason = '',
    this.templateSkipped = 0,
    this.templateOnly = false,
    this.mainGroup,
    this.groups = const [],
    this.rules = const [],
    this.counts = const LocalRulesCounts(),
    this.synced = const [],
    this.alsoAffects = const [],
  });

  final bool success;
  final String? error;
  final bool subscriptionOk;
  final String subscriptionName;
  final String subscriptionReason;
  final bool templateWrite;
  final String templateFilename;
  final String templateReason;

  /// 进了订阅但没进模板的条数（模板里没有那个组）
  final int templateSkipped;

  /// 这份订阅在主控上没有地方单独存规则（没绑套餐的管理员订阅 `pkg:0`），这次只写模板：
  /// [subscriptionOk] 为假但整次能同步，[rules] / [counts] / [synced] 说的都是模板那一半
  final bool templateOnly;
  final String? mainGroup;
  final List<String> groups;
  final List<LocalRulesItem> rules;
  final LocalRulesCounts counts;

  /// sync 才有：这次生效的规则 id
  final List<String> synced;

  /// 主控上这组规则按账号存一行，这一行除了当前订阅还挂在这些订阅上，同步会一起改到它们（订阅名，没有名字用 sub_key）。
  /// 旧主控不带 `also_affects`，为空
  final List<String> alsoAffects;

  /// 这次有地方可写：订阅写得了，或者只写模板且模板写得了
  bool get canWrite => subscriptionOk || (templateOnly && templateWrite);

  int get missingGroupCount => rules.where((r) => r.status == LocalRulesItemStatus.missingGroup).length;

  static String? _nonEmpty(Object? v) => v is String && v.isNotEmpty ? v : null;
  static int _int(Object? v) => v is num ? v.toInt() : 0;

  /// [obj] 不是 JSON 对象返回 null。
  static LocalRulesReply? parse(Object? obj) {
    if (obj is! Map) return null;
    final sub = obj['subscription'];
    final template = obj['template'];
    final counts = obj['counts'];
    final rules = obj['rules'];
    final synced = obj['synced'];
    final groups = obj['groups'];
    final alsoAffects = obj['also_affects'];
    return LocalRulesReply(
      success: obj['success'] == true,
      error: _nonEmpty(obj['error']),
      subscriptionOk: sub is Map && sub['ok'] == true,
      subscriptionName: sub is Map && sub['name'] is String ? sub['name'] as String : '',
      subscriptionReason: sub is Map && sub['reason'] is String ? sub['reason'] as String : '',
      templateWrite: template is Map && template['write'] == true,
      templateFilename: template is Map && template['filename'] is String ? template['filename'] as String : '',
      templateReason: template is Map && template['reason'] is String ? template['reason'] as String : '',
      templateSkipped: template is Map ? _int(template['skipped']) : 0,
      templateOnly: obj['template_only'] == true,
      mainGroup: _nonEmpty(obj['main_group']),
      groups: [
        if (groups is List)
          for (final g in groups)
            if (g is String) g,
      ],
      rules: [
        if (rules is List)
          for (final item in rules)
            if (localRuleIdFromWire(item) case final id?)
              LocalRulesItem(
                id: id,
                status: switch ((item as Map)['status']) {
                  'ok' => LocalRulesItemStatus.ok,
                  'missing_group' => LocalRulesItemStatus.missingGroup,
                  _ => LocalRulesItemStatus.invalid,
                },
                target: item['target'] is String ? item['target'] as String : null,
                line: item['line'] is String ? item['line'] as String : null,
                group: item['group'] is String ? item['group'] as String : null,
                reason: _nonEmpty(item['reason']),
              ),
      ],
      counts: counts is Map
          ? LocalRulesCounts(
              add: _int(counts['add']),
              update: _int(counts['update']),
              unchanged: _int(counts['unchanged']),
              skip: _int(counts['skip']),
              remove: _int(counts['remove']),
              remoteTotal: _int(counts['remote_total']),
            )
          : const LocalRulesCounts(),
      synced: [
        if (synced is List)
          for (final item in synced) ?localRuleIdFromWire(item),
      ],
      alsoAffects: [
        if (alsoAffects is List)
          for (final item in alsoAffects)
            if (item is Map) ?(_nonEmpty(item['name']) ?? _nonEmpty(item['sub_key'])),
      ],
    );
  }
}

/// 一次请求没成的原因（界面经 `LocalRulesText.failure` 换成句子）。
enum LocalRulesFailureKind {
  /// 主控太旧，没有这些接口（404 且没有 error）
  unsupported,

  /// 登录过期（401）
  expired,

  /// 应答不是 JSON 对象
  unparseable,

  /// 主控回了 `success: false` 却没说原因（带 HTTP 状态码）
  rejected,

  /// 主控给了原因（[LocalRulesFailure.message]），或发请求时抛的错带着说明：原样给用户看
  message,

  /// 没连上（没有可用的说明）
  unreachable,

  /// 现在不能同步（没登录 / 当前订阅不是这台主控的 / 没有订阅键）
  unavailable,
}

class LocalRulesFailure {
  const LocalRulesFailure(this.kind, {this.message, this.status = 0});

  final LocalRulesFailureKind kind;

  /// [LocalRulesFailureKind.message] 时的原文
  final String? message;

  /// [LocalRulesFailureKind.rejected] 时的 HTTP 状态码
  final int status;

  @override
  bool operator ==(Object other) =>
      other is LocalRulesFailure && other.kind == kind && other.message == message && other.status == status;

  @override
  int get hashCode => Object.hash(kind, message, status);

  @override
  String toString() => 'LocalRulesFailure(${kind.name}${message == null ? '' : ', $message'}${status == 0 ? '' : ', $status'})';
}

/// 一次请求的结果：[reply] 与 [failure] 恰有一个不为 null。
typedef LocalRulesCallResult = ({LocalRulesReply? reply, LocalRulesFailure? failure});

/// 把加密通道带回的（HTTP 状态码, 解密后的 JSON）变成应答或出错的种类。
/// [body] 不是 JSON 对象时为 null（老主控对不认识的路径回纯文本 404）。
LocalRulesCallResult localRulesCallResult(int status, Map<String, dynamic>? body) {
  LocalRulesCallResult fail(LocalRulesFailureKind kind, {String? message}) =>
      (reply: null, failure: LocalRulesFailure(kind, message: message, status: kind == LocalRulesFailureKind.rejected ? status : 0));
  final reply = LocalRulesReply.parse(body);
  if (status == 404 && reply?.error == null) return fail(LocalRulesFailureKind.unsupported);
  if (status == 401) return fail(LocalRulesFailureKind.expired);
  if (reply == null) return fail(LocalRulesFailureKind.unparseable);
  if (!reply.success) {
    final error = reply.error;
    return error == null ? fail(LocalRulesFailureKind.rejected) : fail(LocalRulesFailureKind.message, message: error);
  }
  return (reply: reply, failure: null);
}

// ---- 本机的同步状态 ----

/// 本机记的同步状态：哪份订阅（[scope] = 主控主机 + 订阅键）、每条规则上次同步成功时的去向指纹。
/// 「已同步」= 还是那份订阅、且这条规则现在的（去向, 组）与记下的一样；换了订阅 / 改了去向就变回「未同步」。
class LocalRulesSyncState {
  const LocalRulesSyncState({this.scope = '', this.entries = const {}});

  final String scope;

  /// 规则 id → 同步成功时的指纹（[customRuleSyncSignature]）
  final Map<String, String> entries;

  static String scopeOf({required String panelHost, required String subKey}) => '${panelHost.toLowerCase()}|$subKey';

  factory LocalRulesSyncState.fromJson(Object? j) {
    if (j is! Map) return const LocalRulesSyncState();
    final entries = j['entries'];
    return LocalRulesSyncState(
      scope: j['scope'] is String ? j['scope'] as String : '',
      entries: {
        if (entries is Map)
          for (final e in entries.entries)
            if (e.value is String) e.key.toString(): e.value as String,
      },
    );
  }

  Map<String, dynamic> toJson() => {'scope': scope, 'entries': entries};

  bool isSynced(MeowCustomRule rule, String? scope) =>
      scope != null && scope == this.scope && entries[customRuleId(rule)] == customRuleSyncSignature(rule);

  int unsyncedCount(List<MeowCustomRule> rules, String? scope) => rules.where((r) => !isSynced(r, scope)).length;

  /// 同步成功：[synced] 里的 id 按 [rules] 现在的去向记下。换了订阅时先清空旧的；本机已经没有的规则不留记录。
  LocalRulesSyncState marking({required List<String> synced, required List<MeowCustomRule> rules, required String scope}) {
    final byId = <String, MeowCustomRule>{};
    for (final r in rules) {
      byId.putIfAbsent(customRuleId(r), () => r);
    }
    final next = <String, String>{if (scope == this.scope) ...entries};
    for (final id in synced) {
      final rule = byId[id];
      if (rule != null) next[id] = customRuleSyncSignature(rule);
    }
    next.removeWhere((id, _) => !byId.containsKey(id));
    return LocalRulesSyncState(scope: scope, entries: next);
  }

  LocalRulesSyncState removing(String id) =>
      entries.containsKey(id) ? LocalRulesSyncState(scope: scope, entries: {...entries}..remove(id)) : this;

  @override
  bool operator ==(Object other) =>
      other is LocalRulesSyncState && other.scope == scope && const MapEquality<String, String>().equals(other.entries, entries);

  @override
  int get hashCode => Object.hash(scope, const MapEquality<String, String>().hash(entries));
}

// ---- 能不能同步 ----

/// 发请求要的东西；[scope] 用来认「还是不是那份订阅」
class LocalRulesTarget {
  const LocalRulesTarget({required this.base, required this.token, required this.subKey, required this.scope, required this.name});

  /// 登录的主控（规范化过的 `scheme://host[:port]`）
  final String base;
  final String token;
  final String subKey;
  final String scope;

  /// 当前订阅的名字（界面上「写进「名字」」）
  final String name;

  @override
  bool operator ==(Object other) =>
      other is LocalRulesTarget &&
      other.base == base &&
      other.token == token &&
      other.subKey == subKey &&
      other.scope == scope &&
      other.name == name;

  @override
  int get hashCode => Object.hash(base, token, subKey, scope, name);
}

/// 不能同步的原因（界面经 `LocalRulesText.unavailable` 换成句子）。
enum LocalRulesUnavailable {
  /// 没登录主控
  notLoggedIn,

  /// 当前没有在用的订阅
  noSubscription,

  /// 当前在用的不是登录的这台主控的订阅
  notOwnPanel,

  /// 这份订阅没有带订阅标识（`mmwx-sub-key`）
  noSubKey,
}

/// [target] 不为 null = 能同步；否则 [reason] 是原因。
typedef LocalRulesAvailability = ({LocalRulesTarget? target, LocalRulesUnavailable? reason});

/// 能不能同步到主控：要登录着、当前在用的是登录的这台主控的订阅、这份订阅拉的时候主控给了订阅键（`mmwx-sub-key`）。
/// [profileUrl] / [profileName]：当前订阅档的地址与名字（没有档、内置直连档、本地文件档的地址为空）；
/// [meta]：拉这份订阅时记下的应答头（换过地址的旧记录不作数，由调用方用 `currentMeta` 给）。
LocalRulesAvailability localRulesAvailability({
  required String host,
  required String token,
  required String? profileUrl,
  required String profileName,
  required SubscriptionMeta? meta,
}) {
  final login = PanelLogin.of(host, token);
  if (login == null) return (target: null, reason: LocalRulesUnavailable.notLoggedIn);
  final url = (profileUrl ?? '').trim();
  if (url.isEmpty) return (target: null, reason: LocalRulesUnavailable.noSubscription);
  if (!isOwnPanelSubscription(url, login.base, realtimeBase: meta?.realtimeBase)) {
    return (target: null, reason: LocalRulesUnavailable.notOwnPanel);
  }
  final subKey = meta?.key ?? '';
  if (subKey.isEmpty) return (target: null, reason: LocalRulesUnavailable.noSubKey);
  return (
    target: LocalRulesTarget(
      base: login.base,
      token: login.token,
      subKey: subKey,
      scope: LocalRulesSyncState.scopeOf(panelHost: login.host, subKey: subKey),
      name: profileName,
    ),
    reason: null,
  );
}

// ---- 同步页 ----

/// 确认按钮可不可点：有地方可写、且这次真的有改动
bool localRulesCanSync(LocalRulesReply reply) => reply.canWrite && reply.counts.changes > 0;

/// 同步成功后记进日志的那一行（日志一律简体，不跟界面语言走）
String localRulesSyncedLog(LocalRulesReply reply) =>
    '本地规则已同步到主控：新增 ${reply.counts.add}、更新 ${reply.counts.update}、删除 ${reply.counts.remove}、跳过 ${reply.counts.skip}'
    '${reply.templateWrite ? '（${reply.templateOnly ? '只写了' : '同时写了'}模板 ${reply.templateFilename}）' : ''}';
