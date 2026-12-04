// 改文案时 arb（intl_zh_CN / intl_zh_TC / intl_en，跑 `dart run intl_utils:generate`）与这里的简体回落一起改；
// 简体逐字等于 MeowX iOS / macOS（英文照它的 Localizable.xcstrings）。两边对不对得上有测试看着（local_rules_text_test.dart）。
import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/l10n/l10n.dart';
import 'package:bett_box/models/meow.dart';
import 'package:flutter/widgets.dart';

import '../../panel/local_rules.dart';
import '../../state/custom_rules.dart';

/// 一条规则在界面上怎么写：[text] 是去向（直连 / 代理（主代理组名）/ 组名 / 拒绝）；
/// [inactiveReason] 是不生效的原因（指定的组不在当前订阅、没有代理组），null = 生效。
typedef LocalRuleDisplay = ({String text, String? inactiveReason});

/// 本地规则（本地规则页 / 同步到主控 / 连接详情「这个域名走」）的文案：走 arb（zh_CN / zh_TC / en，别的语言回落英文），
/// 多语言没加载时（单测）用简体。纯逻辑（`panel/local_rules.dart`、`state/custom_rules.dart`）只出值，句子都在这里拼，
/// 所以不要 BuildContext 也能验：`const LocalRulesText.zh()`，或 `LocalRulesText.from(await AppLocalizations.load(…))`。
class LocalRulesText {
  LocalRulesText.of(BuildContext context) : _l = AppLocalizations.maybeOf(context);
  const LocalRulesText.zh() : _l = null;
  const LocalRulesText.from(AppLocalizations l) : _l = l;

  final AppLocalizations? _l;

  // ---- 通用 ----
  String get title => _l?.localRulesTitle ?? '本地规则';
  String get actionDirect => _l?.localRulesActionDirect ?? '直连';
  String get actionProxy => _l?.localRulesActionProxy ?? '代理';
  String get actionReject => _l?.localRulesActionReject ?? '拒绝';
  String get matchDomain => _l?.localRulesMatchDomain ?? '仅此域名';
  String get matchSuffix => _l?.localRulesMatchSuffix ?? '含子域名';
  String get matchIp => _l?.localRulesMatchIp ?? 'IP';
  String proxyVia(String group) => _l?.localRulesProxyVia(group) ?? '代理（$group）';
  String groupMissing(String group) => _l?.localRulesGroupMissing(group) ?? '「$group」不在当前订阅，暂不生效';
  String get noGroupInactive => _l?.localRulesNoGroupInactive ?? '当前订阅没有代理组，暂不生效';
  String followMain(String group) => _l?.localRulesFollowMain(group) ?? '跟随主代理组（$group）';
  String get chooseGroup => _l?.localRulesChooseGroup ?? '指定代理组';
  String notInSubscription(String group) => _l?.localRulesNotInSubscription(group) ?? '$group（不在当前订阅）';
  String get delete => _l?.localRulesDelete ?? '删除';
  String get cancel => _l?.localRulesCancel ?? '取消';
  String get save => _l?.localRulesSave ?? '保存';
  String get ok => _l?.localRulesOk ?? '好';

  // ---- 连接详情 ----
  String get routeIp => _l?.localRulesRouteIp ?? '这个 IP 走';
  String get routeDomain => _l?.localRulesRouteDomain ?? '这个域名走';
  String get noGroup => _l?.localRulesNoGroup ?? '无代理组';
  String get current => _l?.localRulesCurrent ?? '当前规则';
  String get deleteRule => _l?.localRulesDeleteRule ?? '删除规则';
  String get none => _l?.localRulesNone ?? '还没有本地规则，按订阅规则分流';
  String get modeGlobal => _l?.localRulesModeGlobal ?? '全局';
  String get modeDirect => _l?.localRulesModeDirect ?? '直连';
  String otherMode(String mode) => _l?.localRulesOtherMode(mode) ?? '当前是$mode模式，本地规则不生效（只在规则模式下生效）。';
  String get ruleModeNote => _l?.localRulesRuleModeNote ?? '只在规则模式下生效，优先于订阅规则；之后的新连接起生效。';
  String limit(String n) => _l?.localRulesLimit(n) ?? '最多 $n 条';

  // ---- 本地规则页 ----
  String get empty => _l?.localRulesEmpty ?? '尚未添加';
  String added(String n) => _l?.localRulesAdded(n) ?? '已添加（$n）';
  String get listNote =>
      _l?.localRulesListNote ??
      '只在规则模式下生效，排在订阅规则之前；从上往下匹配，新加的在最前。「代理」可以跟随订阅的主代理组，也可以指定一个代理组；'
          '指定的组不在当前订阅里时这条暂不生效。连接中即时生效，已建立的连接不受影响。也可以在「动态」里点开一条连接直接设置。';
  String get syncEntry => _l?.localRulesSyncEntry ?? '同步到主控…';
  String get syncTitle => _l?.localRulesSyncTitle ?? '同步到主控';
  String allSynced(String name) => _l?.localRulesAllSynced(name) ?? '都已同步到「$name」';
  String pending(String n, String name) => _l?.localRulesPending(n, name) ?? '$n 条未同步 · 写进「$name」';
  String get uploadNote =>
      _l?.localRulesUploadNote ?? '只上传：把本机的规则写进当前订阅（管理员在订阅关联了模板时同时写进模板），按域名合并，别的设备传的保留。先预览、确认后才写入。';
  String get synced => _l?.localRulesSynced ?? '已同步';
  String get notSynced => _l?.localRulesNotSynced ?? '未同步';
  String removeRemoteTitle(String value) => _l?.localRulesRemoveRemoteTitle(value) ?? '「$value」已经同步到主控，也从主控删掉吗？';
  String get removeRemoteNote => _l?.localRulesRemoveRemoteNote ?? '不删的话，订阅里仍会带着这条规则。';
  String get removeRemoteConfirm => _l?.localRulesRemoveRemoteConfirm ?? '从主控删掉';
  String get removeLocalOnly => _l?.localRulesRemoveLocalOnly ?? '只删本机';
  String get removeRemoteFailed => _l?.localRulesRemoveRemoteFailed ?? '没能从主控删掉';

  // ---- 编辑框 ----
  String get addRule => _l?.localRulesAddRule ?? '添加规则';
  String get editRule => _l?.localRulesEditRule ?? '编辑规则';
  String get inputHint => _l?.localRulesInputHint ?? '域名或 IP，如 example.com';
  String get inputNote => _l?.localRulesInputNote ?? '可以直接粘贴网址，会去掉协议头、路径与端口。不支持通配符与网段。';
  String get matchType => _l?.localRulesMatchType ?? '匹配方式';
  String get inputIsIp => _l?.localRulesInputIsIp ?? '输入的是 IP，按 IP 匹配';
  String get suffixNote => _l?.localRulesSuffixNote ?? 'example.com 与它的所有子域名（DOMAIN-SUFFIX）';
  String get domainNote => _l?.localRulesDomainNote ?? '只匹配这一个域名（DOMAIN）';
  String get actionHeader => _l?.localRulesAction ?? '动作';
  String get proxyGroup => _l?.localRulesProxyGroup ?? '代理组';
  String get groupNote =>
      _l?.localRulesGroupNote ?? '跟随主代理组：订阅里兜底规则指向的那个组，换订阅后自动跟着变。指定的组不在当前订阅里时这条规则暂不生效。';
  String get invalidInput => _l?.localRulesInvalidInput ?? '格式不对：填域名或单个 IP，如 example.com、1.2.3.4（不支持通配符与网段）';

  // ---- 能不能同步、出错 ----
  String get needLogin => _l?.localRulesNeedLogin ?? '登录主控后才能同步';
  String get noSubscription => _l?.localRulesNoSubscription ?? '当前没有在用的订阅';
  String get notOwnPanel => _l?.localRulesNotOwnPanel ?? '当前在用的不是登录的这台主控的订阅';
  String get noSubKey => _l?.localRulesNoSubKey ?? '这份订阅没有带订阅标识：刷新一次订阅再试；仍然没有说明主控版本太旧';
  String get unavailableNow => _l?.localRulesUnavailableNow ?? '现在连不上主控的这份订阅';
  String get unreachable => _l?.localRulesUnreachable ?? '连不上主控';
  String get unsupported => _l?.localRulesUnsupported ?? '这台主控还不支持同步本地规则，请先更新主控';
  String get expired => _l?.localRulesExpired ?? '登录已过期，重新登录后再试';
  String get unparseable => _l?.localRulesUnparseable ?? '主控应答无法解析';
  String rejected(String status) => _l?.localRulesRejected(status) ?? '主控拒绝了这次请求（$status）';

  // ---- 同步页 ----
  String get previewing => _l?.localRulesPreviewing ?? '正在向主控预览…';
  String get retry => _l?.localRulesRetry ?? '重试';
  String get done => _l?.localRulesDone ?? '完成';
  String get destination => _l?.localRulesDestination ?? '写到哪里';
  String currentSubscription(String name) => _l?.localRulesCurrentSubscription(name) ?? '当前订阅「$name」';
  String templateNamed(String name) => _l?.localRulesTemplateNamed(name) ?? '模板 $name';
  String get template => _l?.localRulesTemplate ?? '模板';
  String alsoAffectsTitle(String names) => _l?.localRulesAlsoAffects(names) ?? '同时影响：$names';
  String get alsoAffectsNote => _l?.localRulesAlsoAffectsNote ?? '这组规则在主控上按账号存一份，这些订阅也挂着它，会一起更新';
  String get nameSeparator => _l?.localRulesNameSeparator ?? '、';
  String get thisSync => _l?.localRulesThisSync ?? '这次同步';
  String get countAdd => _l?.localRulesCountAdd ?? '新增';
  String get countUpdate => _l?.localRulesCountUpdate ?? '更新去向';
  String get countUnchanged => _l?.localRulesCountUnchanged ?? '已经一样';
  String get countSkip => _l?.localRulesCountSkip ?? '跳过';
  String remoteTotal(String n) => _l?.localRulesRemoteTotal(n) ?? '同步后主控上这组规则共 $n 条（别的设备传的保留）。';
  String get missingTitle => _l?.localRulesMissingTitle ?? '指定的组主控那份里没有';
  String get missingSkip => _l?.localRulesMissingSkip ?? '跳过这些规则';
  String missingMain(String group) => _l?.localRulesMissingMain(group) ?? '改走主代理组（$group）';
  String get missingNote => _l?.localRulesMissingNote ?? '主控不会替你新建代理组。';
  String rulesCount(String n) => _l?.localRulesRulesCount(n) ?? '规则（$n）';
  String get writeNote => _l?.localRulesWriteNote ?? '写入后主控会更新订阅，在线的客户端（包括这台）稍后自动换上新配置。本机的规则仍然保留。';
  String get syncedTitle => _l?.localRulesSyncedTitle ?? '已同步到主控';
  String get syncedNote => _l?.localRulesSyncedNote ?? '主控会更新订阅，在线的客户端稍后自动换上新配置。';
  String get templateOnlyNote => _l?.localRulesTemplateOnlyNote ?? '规则只写进这个模板：用它的订阅都会带上这些规则';
  String get templateAdminNote => _l?.localRulesTemplateAdminNote ?? '你是管理员，这份订阅关联了这个模板：用它的订阅都会带上这些规则';
  String templateAdminNoteSkipped(String n) =>
      _l?.localRulesTemplateAdminNoteSkipped(n) ?? '你是管理员，这份订阅关联了这个模板：用它的订阅都会带上这些规则（$n 条指定的组模板里没有，不写进模板）';
  String get cantSync => _l?.localRulesCantSync ?? '不能同步';
  String get nothingToSync => _l?.localRulesNothingToSync ?? '没有要同步的改动';
  String confirm(String n) => _l?.localRulesConfirm(n) ?? '同步 $n 条到主控';
  String sumAdd(String n) => _l?.localRulesSumAdd(n) ?? '新增 $n';
  String sumUpdate(String n) => _l?.localRulesSumUpdate(n) ?? '更新 $n';
  String sumRemove(String n) => _l?.localRulesSumRemove(n) ?? '删除 $n';
  String sumSkip(String n) => _l?.localRulesSumSkip(n) ?? '跳过 $n';
  String sumTemplateOnly(String name) => _l?.localRulesSumTemplateOnly(name) ?? '写进了模板 $name';
  String sumTemplateAlso(String name) => _l?.localRulesSumTemplateAlso(name) ?? '同时写了模板 $name';
  String outcomeMissing(String group) => _l?.localRulesOutcomeMissing(group) ?? '主控那份里没有「$group」，跳过';
  String outcomeSkipped(String reason) => _l?.localRulesOutcomeSkipped(reason) ?? '跳过：$reason';
  String get outcomeRejected => _l?.localRulesOutcomeRejected ?? '主控不接受这条规则，跳过';

  // ---- 由值拼出来的句子 ----

  String action(MeowRuleAction a) => switch (a) {
    MeowRuleAction.direct => actionDirect,
    MeowRuleAction.proxy => actionProxy,
    MeowRuleAction.reject => actionReject,
  };

  String match(MeowRuleMatch m) => switch (m) {
    MeowRuleMatch.domain => matchDomain,
    MeowRuleMatch.suffix => matchSuffix,
    MeowRuleMatch.ip => matchIp,
  };

  /// 「跟随主代理组（节点选择）」；没有主代理组时括号里是「—」。
  String followMainOf(String? mainGroup) => followMain(mainGroup ?? '—');

  /// 不在规则模式时的提示（规则模式返回 null）
  String? otherModeOf(Mode mode) => switch (mode) {
    Mode.rule => null,
    Mode.global => otherMode(modeGlobal),
    Mode.direct => otherMode(modeDirect),
  };

  /// 一条规则的去向怎么写。[groups]：当前配置里的全部代理组名（含隐藏的，见 [proxyGroupNames]）。
  LocalRuleDisplay display(MeowCustomRule rule, {required String? mainGroup, required Set<String> groups}) =>
      switch (resolveCustomRule(rule, mainGroup: mainGroup, groupExists: groups.contains)) {
        LocalRuleTarget(:final target) => (
          text: rule.action != MeowRuleAction.proxy ? action(rule.action) : (customRuleGroup(rule) == null ? proxyVia(target) : target),
          inactiveReason: null,
        ),
        LocalRuleMissingGroup(:final group) => (text: group, inactiveReason: groupMissing(group)),
        LocalRuleNoProxyGroup() => (text: action(rule.action), inactiveReason: noGroupInactive),
      };

  String unavailable(LocalRulesUnavailable reason) => switch (reason) {
    LocalRulesUnavailable.notLoggedIn => needLogin,
    LocalRulesUnavailable.noSubscription => noSubscription,
    LocalRulesUnavailable.notOwnPanel => notOwnPanel,
    LocalRulesUnavailable.noSubKey => noSubKey,
  };

  String failure(LocalRulesFailure f) => switch (f.kind) {
    LocalRulesFailureKind.unsupported => unsupported,
    LocalRulesFailureKind.expired => expired,
    LocalRulesFailureKind.unparseable => unparseable,
    LocalRulesFailureKind.rejected => rejected('${f.status}'),
    LocalRulesFailureKind.message => f.message ?? unreachable,
    LocalRulesFailureKind.unreachable => unreachable,
    LocalRulesFailureKind.unavailable => unavailableNow,
  };

  /// 「模板」那一行下面的说明：管理员、关联了模板；有几条因为模板里没有那个组没写进去的也说一句
  String templateNote(LocalRulesReply reply) {
    if (reply.templateOnly) return templateOnlyNote;
    return reply.templateSkipped > 0 ? templateAdminNoteSkipped('${reply.templateSkipped}') : templateAdminNote;
  }

  /// 「同时影响：A、B」：主控上这组规则那一行还挂着的别的订阅；没有时为 null
  String? alsoAffects(LocalRulesReply reply) =>
      reply.alsoAffects.isEmpty ? null : alsoAffectsTitle(reply.alsoAffects.join(nameSeparator));

  String confirmTitle(LocalRulesReply reply) {
    if (!reply.canWrite) return cantSync;
    if (reply.counts.changes == 0) return nothingToSync;
    return confirm('${reply.counts.add + reply.counts.update}');
  }

  String doneSummary(LocalRulesReply reply) => [
    sumAdd('${reply.counts.add}'),
    sumUpdate('${reply.counts.update}'),
    if (reply.counts.remove > 0) sumRemove('${reply.counts.remove}'),
    if (reply.counts.skip > 0) sumSkip('${reply.counts.skip}'),
    if (reply.templateOnly)
      sumTemplateOnly(reply.templateFilename)
    else if (reply.templateWrite)
      sumTemplateAlso(reply.templateFilename),
  ].join(' · ');

  /// 一条规则在主控那边的结果：规则行，或者为什么跳过
  ({String text, bool ok}) outcome(LocalRulesItem item) => switch (item.status) {
    LocalRulesItemStatus.ok => (text: item.line ?? item.target ?? '', ok: true),
    LocalRulesItemStatus.missingGroup => (text: outcomeMissing(item.group ?? ''), ok: false),
    LocalRulesItemStatus.invalid => (text: item.reason == null ? outcomeRejected : outcomeSkipped(item.reason!), ok: false),
  };
}
