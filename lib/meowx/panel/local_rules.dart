// 本地规则同步到主控（规格 MeowX 仓库 Design/local-rules.md §3）：线上格式、请求体、应答解析、本机的同步状态、
// 能不能同步的判断、同步页上的文字。都是纯函数与值类型，可单测；发请求与落盘在 state/local_rules_sync.dart。
// 与 iOS / macOS 的 `LocalRulesSync.swift` + `LocalRulesSyncStore` 同一口径，文字逐字一致。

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
    );
  }
}

/// 一次请求的结果：[reply] 与 [error] 恰有一个不为 null。
typedef LocalRulesCallResult = ({LocalRulesReply? reply, String? error});

/// 把加密通道带回的（HTTP 状态码, 解密后的 JSON）变成结果或给用户看的一句话。
/// [body] 不是 JSON 对象时为 null（老主控对不认识的路径回纯文本 404）。
LocalRulesCallResult localRulesCallResult(int status, Map<String, dynamic>? body) {
  final reply = LocalRulesReply.parse(body);
  if (status == 404 && reply?.error == null) return (reply: null, error: '这台主控还不支持同步本地规则，请先更新主控');
  if (status == 401) return (reply: null, error: '登录已过期，重新登录后再试');
  if (reply == null) return (reply: null, error: '主控应答无法解析');
  if (!reply.success) return (reply: null, error: reply.error ?? '主控拒绝了这次请求（$status）');
  return (reply: reply, error: null);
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

/// [target] 不为 null = 能同步；否则 [reason] 是给用户看的原因。
typedef LocalRulesAvailability = ({LocalRulesTarget? target, String? reason});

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
  if (login == null) return (target: null, reason: '登录主控后才能同步');
  final url = (profileUrl ?? '').trim();
  if (url.isEmpty) return (target: null, reason: '当前没有在用的订阅');
  if (!isOwnPanelSubscription(url, login.base, realtimeBase: meta?.realtimeBase)) {
    return (target: null, reason: '当前在用的不是登录的这台主控的订阅');
  }
  final subKey = meta?.key ?? '';
  if (subKey.isEmpty) return (target: null, reason: '这份订阅没有带订阅标识：刷新一次订阅再试；仍然没有说明主控版本太旧');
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

// ---- 同步页上的文字 ----

/// 确认按钮可不可点：有地方可写、且这次真的有改动
bool localRulesCanSync(LocalRulesReply reply) => reply.canWrite && reply.counts.changes > 0;

/// 「模板」那一行下面的说明：管理员、关联了模板；有几条因为模板里没有那个组没写进去的也说一句
String localRulesTemplateNote(LocalRulesReply reply) {
  if (reply.templateOnly) return '规则只写进这个模板：用它的订阅都会带上这些规则';
  var text = '你是管理员，这份订阅关联了这个模板：用它的订阅都会带上这些规则';
  if (reply.templateSkipped > 0) text += '（${reply.templateSkipped} 条指定的组模板里没有，不写进模板）';
  return text;
}

String localRulesConfirmTitle(LocalRulesReply reply) {
  if (!reply.canWrite) return '不能同步';
  if (reply.counts.changes == 0) return '没有要同步的改动';
  return '同步 ${reply.counts.add + reply.counts.update} 条到主控';
}

String localRulesDoneSummary(LocalRulesReply reply) {
  final parts = [
    '新增 ${reply.counts.add}',
    '更新 ${reply.counts.update}',
    if (reply.counts.remove > 0) '删除 ${reply.counts.remove}',
    if (reply.counts.skip > 0) '跳过 ${reply.counts.skip}',
  ];
  var text = parts.join(' · ');
  if (reply.templateOnly) {
    text += ' · 写进了模板 ${reply.templateFilename}';
  } else if (reply.templateWrite) {
    text += ' · 同时写了模板 ${reply.templateFilename}';
  }
  return text;
}

/// 一条规则在主控那边的结果：规则行，或者为什么跳过
({String text, bool ok}) localRulesOutcome(LocalRulesItem item) => switch (item.status) {
  LocalRulesItemStatus.ok => (text: item.line ?? item.target ?? '', ok: true),
  LocalRulesItemStatus.missingGroup => (text: '主控那份里没有「${item.group ?? ''}」，跳过', ok: false),
  LocalRulesItemStatus.invalid => (text: item.reason == null ? '主控不接受这条规则，跳过' : '跳过：${item.reason}', ok: false),
};

/// 同步成功后记进日志的那一行
String localRulesSyncedLog(LocalRulesReply reply) =>
    '本地规则已同步到主控：新增 ${reply.counts.add}、更新 ${reply.counts.update}、删除 ${reply.counts.remove}、跳过 ${reply.counts.skip}'
    '${reply.templateWrite ? '（${reply.templateOnly ? '只写了' : '同时写了'}模板 ${reply.templateFilename}）' : ''}';
