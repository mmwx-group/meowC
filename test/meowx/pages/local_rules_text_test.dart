import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/l10n/l10n.dart';
import 'package:bett_box/meowx/pages/settings/local_rules_text.dart';
import 'package:bett_box/meowx/panel/local_rules.dart';
import 'package:bett_box/meowx/state/custom_rules.dart';
import 'package:bett_box/models/meow.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

// 本地规则的文案（本地规则页 / 同步到主控 / 连接详情）：不要界面也能验。
// - 简体回落（多语言没加载时用的那份）逐条等于 arb 的 zh_CN，arb 里 localRules 开头的每一条都接上了；
// - 加载了多语言时取到的就是 arb 里那种语言的那一句（简体 / 繁体 / 英文）；
// - 由值拼出来的句子（去向、不能同步的原因、出错、同步页的说明与小结）。

typedef _Entry = (String key, List<String> params, String Function(LocalRulesText t, List<String> args) text);

_Entry _e0(String key, String Function(LocalRulesText t) text) => (key, const [], (t, _) => text(t));
_Entry _e1(String key, String param, String Function(LocalRulesText t, String a) text) => (key, [param], (t, a) => text(t, a[0]));

final _entries = <_Entry>[
  _e0('localRulesTitle', (t) => t.title),
  _e0('localRulesActionDirect', (t) => t.actionDirect),
  _e0('localRulesActionProxy', (t) => t.actionProxy),
  _e0('localRulesActionReject', (t) => t.actionReject),
  _e0('localRulesMatchDomain', (t) => t.matchDomain),
  _e0('localRulesMatchSuffix', (t) => t.matchSuffix),
  _e0('localRulesMatchIp', (t) => t.matchIp),
  _e1('localRulesProxyVia', 'group', (t, a) => t.proxyVia(a)),
  _e1('localRulesGroupMissing', 'group', (t, a) => t.groupMissing(a)),
  _e0('localRulesNoGroupInactive', (t) => t.noGroupInactive),
  _e1('localRulesFollowMain', 'group', (t, a) => t.followMain(a)),
  _e0('localRulesChooseGroup', (t) => t.chooseGroup),
  _e1('localRulesNotInSubscription', 'group', (t, a) => t.notInSubscription(a)),
  _e0('localRulesDelete', (t) => t.delete),
  _e0('localRulesCancel', (t) => t.cancel),
  _e0('localRulesSave', (t) => t.save),
  _e0('localRulesOk', (t) => t.ok),
  _e0('localRulesRouteIp', (t) => t.routeIp),
  _e0('localRulesRouteDomain', (t) => t.routeDomain),
  _e0('localRulesNoGroup', (t) => t.noGroup),
  _e0('localRulesCurrent', (t) => t.current),
  _e0('localRulesDeleteRule', (t) => t.deleteRule),
  _e0('localRulesNone', (t) => t.none),
  _e0('localRulesModeGlobal', (t) => t.modeGlobal),
  _e0('localRulesModeDirect', (t) => t.modeDirect),
  _e1('localRulesOtherMode', 'mode', (t, a) => t.otherMode(a)),
  _e0('localRulesRuleModeNote', (t) => t.ruleModeNote),
  _e1('localRulesLimit', 'n', (t, a) => t.limit(a)),
  _e0('localRulesEmpty', (t) => t.empty),
  _e1('localRulesAdded', 'n', (t, a) => t.added(a)),
  _e0('localRulesListNote', (t) => t.listNote),
  _e0('localRulesSyncEntry', (t) => t.syncEntry),
  _e0('localRulesSyncTitle', (t) => t.syncTitle),
  _e1('localRulesAllSynced', 'name', (t, a) => t.allSynced(a)),
  ('localRulesPending', const ['n', 'name'], (t, a) => t.pending(a[0], a[1])),
  _e0('localRulesUploadNote', (t) => t.uploadNote),
  _e0('localRulesSynced', (t) => t.synced),
  _e0('localRulesNotSynced', (t) => t.notSynced),
  _e1('localRulesRemoveRemoteTitle', 'value', (t, a) => t.removeRemoteTitle(a)),
  _e0('localRulesRemoveRemoteNote', (t) => t.removeRemoteNote),
  _e0('localRulesRemoveRemoteConfirm', (t) => t.removeRemoteConfirm),
  _e0('localRulesRemoveLocalOnly', (t) => t.removeLocalOnly),
  _e0('localRulesRemoveRemoteFailed', (t) => t.removeRemoteFailed),
  _e0('localRulesAddRule', (t) => t.addRule),
  _e0('localRulesEditRule', (t) => t.editRule),
  _e0('localRulesInputHint', (t) => t.inputHint),
  _e0('localRulesInputNote', (t) => t.inputNote),
  _e0('localRulesMatchType', (t) => t.matchType),
  _e0('localRulesInputIsIp', (t) => t.inputIsIp),
  _e0('localRulesSuffixNote', (t) => t.suffixNote),
  _e0('localRulesDomainNote', (t) => t.domainNote),
  _e0('localRulesAction', (t) => t.actionHeader),
  _e0('localRulesProxyGroup', (t) => t.proxyGroup),
  _e0('localRulesGroupNote', (t) => t.groupNote),
  _e0('localRulesInvalidInput', (t) => t.invalidInput),
  _e0('localRulesNeedLogin', (t) => t.needLogin),
  _e0('localRulesNoSubscription', (t) => t.noSubscription),
  _e0('localRulesNotOwnPanel', (t) => t.notOwnPanel),
  _e0('localRulesNoSubKey', (t) => t.noSubKey),
  _e0('localRulesUnavailableNow', (t) => t.unavailableNow),
  _e0('localRulesUnreachable', (t) => t.unreachable),
  _e0('localRulesUnsupported', (t) => t.unsupported),
  _e0('localRulesExpired', (t) => t.expired),
  _e0('localRulesUnparseable', (t) => t.unparseable),
  _e1('localRulesRejected', 'status', (t, a) => t.rejected(a)),
  _e0('localRulesPreviewing', (t) => t.previewing),
  _e0('localRulesRetry', (t) => t.retry),
  _e0('localRulesDone', (t) => t.done),
  _e0('localRulesDestination', (t) => t.destination),
  _e1('localRulesCurrentSubscription', 'name', (t, a) => t.currentSubscription(a)),
  _e1('localRulesTemplateNamed', 'name', (t, a) => t.templateNamed(a)),
  _e0('localRulesTemplate', (t) => t.template),
  _e1('localRulesAlsoAffects', 'names', (t, a) => t.alsoAffectsTitle(a)),
  _e0('localRulesAlsoAffectsNote', (t) => t.alsoAffectsNote),
  _e0('localRulesNameSeparator', (t) => t.nameSeparator),
  _e0('localRulesThisSync', (t) => t.thisSync),
  _e0('localRulesCountAdd', (t) => t.countAdd),
  _e0('localRulesCountUpdate', (t) => t.countUpdate),
  _e0('localRulesCountUnchanged', (t) => t.countUnchanged),
  _e0('localRulesCountSkip', (t) => t.countSkip),
  _e1('localRulesRemoteTotal', 'n', (t, a) => t.remoteTotal(a)),
  _e0('localRulesMissingTitle', (t) => t.missingTitle),
  _e0('localRulesMissingSkip', (t) => t.missingSkip),
  _e1('localRulesMissingMain', 'group', (t, a) => t.missingMain(a)),
  _e0('localRulesMissingNote', (t) => t.missingNote),
  _e1('localRulesRulesCount', 'n', (t, a) => t.rulesCount(a)),
  _e0('localRulesWriteNote', (t) => t.writeNote),
  _e0('localRulesSyncedTitle', (t) => t.syncedTitle),
  _e0('localRulesSyncedNote', (t) => t.syncedNote),
  _e0('localRulesTemplateOnlyNote', (t) => t.templateOnlyNote),
  _e0('localRulesTemplateAdminNote', (t) => t.templateAdminNote),
  _e1('localRulesTemplateAdminNoteSkipped', 'n', (t, a) => t.templateAdminNoteSkipped(a)),
  _e0('localRulesCantSync', (t) => t.cantSync),
  _e0('localRulesNothingToSync', (t) => t.nothingToSync),
  _e1('localRulesConfirm', 'n', (t, a) => t.confirm(a)),
  _e1('localRulesSumAdd', 'n', (t, a) => t.sumAdd(a)),
  _e1('localRulesSumUpdate', 'n', (t, a) => t.sumUpdate(a)),
  _e1('localRulesSumRemove', 'n', (t, a) => t.sumRemove(a)),
  _e1('localRulesSumSkip', 'n', (t, a) => t.sumSkip(a)),
  _e1('localRulesSumTemplateOnly', 'name', (t, a) => t.sumTemplateOnly(a)),
  _e1('localRulesSumTemplateAlso', 'name', (t, a) => t.sumTemplateAlso(a)),
  _e1('localRulesOutcomeMissing', 'group', (t, a) => t.outcomeMissing(a)),
  _e1('localRulesOutcomeSkipped', 'reason', (t, a) => t.outcomeSkipped(a)),
  _e0('localRulesOutcomeRejected', (t) => t.outcomeRejected),
];

Map<String, String> _arb(String name) => {
  for (final e in (json.decode(File('arb/intl_$name.arb').readAsStringSync()) as Map<String, dynamic>).entries)
    if (e.key.startsWith('localRules')) e.key: e.value as String,
};

/// arb 里的一句，把 {参数} 换成实参
String _fill(String template, List<String> params, List<String> args) {
  var out = template;
  for (final (i, p) in params.indexed) {
    out = out.replaceAll('{$p}', args[i]);
  }
  return out;
}

List<String> _args(_Entry e) => [for (final p in e.$2) '<$p>'];

MeowCustomRule _r(String value, MeowRuleAction action, {String? group}) =>
    localRule(value: value, match: MeowRuleMatch.domain, action: action, group: group);

void main() {
  const zh = LocalRulesText.zh();
  tearDown(() => Intl.defaultLocale = null);

  test('简体回落逐条等于 arb 的 zh_CN；arb 里 localRules 开头的每一条都接上了，三种语言的条目与参数一样', () {
    final cn = _arb('zh_CN');
    expect(cn.keys.toSet(), {for (final e in _entries) e.$1});
    expect(_entries.length, cn.length); // 没有重复接同一条
    for (final e in _entries) {
      expect(e.$3(zh, _args(e)), _fill(cn[e.$1]!, e.$2, _args(e)), reason: e.$1);
    }
    for (final other in [_arb('zh_TC'), _arb('en')]) {
      expect(other.keys.toSet(), cn.keys.toSet());
      for (final e in _entries) {
        for (final p in e.$2) {
          expect(other[e.$1], contains('{$p}'), reason: e.$1);
        }
        expect(RegExp(r'\{\w+\}').allMatches(other[e.$1]!).length, e.$2.length, reason: e.$1);
      }
    }
  });

  test('加载了多语言：取到的是 arb 里那种语言的那一句（简体 / 繁体 / 英文）', () async {
    for (final (locale, name) in [
      (const Locale('zh', 'CN'), 'zh_CN'),
      (const Locale('zh', 'TC'), 'zh_TC'),
      (const Locale('en'), 'en'),
    ]) {
      final t = LocalRulesText.from(await AppLocalizations.load(locale));
      final arb = _arb(name);
      for (final e in _entries) {
        expect(e.$3(t, _args(e)), _fill(arb[e.$1]!, e.$2, _args(e)), reason: '$name ${e.$1}');
      }
    }
  });

  test('英文照 MeowX 的写法（抽几句）', () async {
    final en = LocalRulesText.from(await AppLocalizations.load(const Locale('en')));
    expect(en.title, 'Local Rules');
    expect(en.followMainOf('Proxy'), 'Follow main group (Proxy)');
    expect(en.followMainOf(null), 'Follow main group (—)');
    expect(en.otherModeOf(Mode.global), 'Currently in Global mode. Local rules only apply in Rule mode.');
    expect(en.pending('2', 'Pro'), '2 not synced · writes to “Pro”');
    expect(en.unavailable(LocalRulesUnavailable.notOwnPanel), 'The subscription in use doesn’t belong to the panel you’re signed in to');
    expect(en.failure(const LocalRulesFailure(LocalRulesFailureKind.rejected, status: 400)), 'The panel rejected the request (400)');
    expect(
      en.display(_r('a', MeowRuleAction.proxy, group: 'JP'), mainGroup: 'Proxy', groups: const {'Proxy'}),
      (text: 'JP', inactiveReason: '“JP” isn’t in the current subscription. Inactive for now.'),
    );
    expect(en.display(_r('a', MeowRuleAction.proxy), mainGroup: 'Proxy', groups: const {'Proxy'}).text, 'Proxy (Proxy)');
    const reply = LocalRulesReply(
      success: true,
      subscriptionOk: true,
      templateWrite: true,
      templateFilename: 'default.yaml',
      templateSkipped: 1,
      counts: LocalRulesCounts(add: 2, update: 1, skip: 1, remove: 1),
    );
    expect(en.confirmTitle(reply), 'Sync 3 to Panel');
    expect(en.doneSummary(reply), '2 new · 1 updated · 1 removed · 1 skipped · also wrote template default.yaml');
    expect(
      en.templateNote(reply),
      'You’re an admin and this subscription is linked to this template: every subscription using it gets these rules. '
      '(1 not written to the template: their groups aren’t in it)',
    );
    expect(en.alsoAffects(const LocalRulesReply(alsoAffects: ['Joint test', 'B'])), 'Also affects: Joint test, B');
  });

  group('由值拼出来的句子（简体）', () {
    test('去向：直连 / 代理（主代理组）/ 组名 / 拒绝；不生效的带原因', () {
      const groups = {'节点选择', 'AI'};
      expect(zh.display(_r('a', MeowRuleAction.direct), mainGroup: '节点选择', groups: groups), (text: '直连', inactiveReason: null));
      expect(zh.display(_r('a', MeowRuleAction.reject), mainGroup: '节点选择', groups: groups), (text: '拒绝', inactiveReason: null));
      expect(zh.display(_r('a', MeowRuleAction.proxy), mainGroup: '节点选择', groups: groups), (text: '代理（节点选择）', inactiveReason: null));
      expect(zh.display(_r('a', MeowRuleAction.proxy, group: 'AI'), mainGroup: '节点选择', groups: groups), (text: 'AI', inactiveReason: null));
      expect(
        zh.display(_r('a', MeowRuleAction.proxy, group: '日本'), mainGroup: '节点选择', groups: groups),
        (text: '日本', inactiveReason: '「日本」不在当前订阅，暂不生效'),
      );
      expect(
        zh.display(_r('a', MeowRuleAction.proxy), mainGroup: null, groups: const {}),
        (text: '代理', inactiveReason: '当前订阅没有代理组，暂不生效'),
      );
      expect([for (final a in MeowRuleAction.values) zh.action(a)], ['直连', '代理', '拒绝']);
      expect([for (final m in MeowRuleMatch.values) zh.match(m)], ['仅此域名', '含子域名', 'IP']);
      expect(zh.followMainOf('节点选择'), '跟随主代理组（节点选择）');
      expect(zh.followMainOf(null), '跟随主代理组（—）');
    });

    test('不在规则模式的提示；满了的提示', () {
      expect(zh.otherModeOf(Mode.rule), isNull);
      expect(zh.otherModeOf(Mode.global), '当前是全局模式，本地规则不生效（只在规则模式下生效）。');
      expect(zh.otherModeOf(Mode.direct), '当前是直连模式，本地规则不生效（只在规则模式下生效）。');
      expect(zh.limit('1000'), '最多 1000 条');
    });

    test('不能同步的原因、出错', () {
      expect([for (final r in LocalRulesUnavailable.values) zh.unavailable(r)], [
        '登录主控后才能同步',
        '当前没有在用的订阅',
        '当前在用的不是登录的这台主控的订阅',
        '这份订阅没有带订阅标识：刷新一次订阅再试；仍然没有说明主控版本太旧',
      ]);
      String f(LocalRulesFailureKind kind, {String? message, int status = 0}) =>
          zh.failure(LocalRulesFailure(kind, message: message, status: status));
      expect(f(LocalRulesFailureKind.unsupported), '这台主控还不支持同步本地规则，请先更新主控');
      expect(f(LocalRulesFailureKind.expired), '登录已过期，重新登录后再试');
      expect(f(LocalRulesFailureKind.unparseable), '主控应答无法解析');
      expect(f(LocalRulesFailureKind.rejected, status: 400), '主控拒绝了这次请求（400）');
      expect(f(LocalRulesFailureKind.message, message: '写入失败'), '写入失败');
      expect(f(LocalRulesFailureKind.unreachable), '连不上主控');
      expect(f(LocalRulesFailureKind.unavailable), '现在连不上主控的这份订阅');
      // 状态码与应答一路变成句子
      expect(zh.failure(localRulesCallResult(404, null).failure!), '这台主控还不支持同步本地规则，请先更新主控');
      expect(zh.failure(localRulesCallResult(500, const {'success': false, 'error': '写入失败'}).failure!), '写入失败');
    });

    test('同步页的说明、确认按钮、小结、逐条结果', () {
      const reply = LocalRulesReply(
        success: true,
        subscriptionOk: true,
        templateWrite: true,
        templateFilename: 'default.yaml',
        templateSkipped: 1,
        counts: LocalRulesCounts(add: 2, update: 1, unchanged: 2, skip: 1, remove: 1, remoteTotal: 9),
      );
      expect(zh.confirmTitle(reply), '同步 3 条到主控');
      expect(zh.templateNote(reply), '你是管理员，这份订阅关联了这个模板：用它的订阅都会带上这些规则（1 条指定的组模板里没有，不写进模板）');
      expect(zh.doneSummary(reply), '新增 2 · 更新 1 · 删除 1 · 跳过 1 · 同时写了模板 default.yaml');

      const same = LocalRulesReply(success: true, subscriptionOk: true, templateWrite: true, counts: LocalRulesCounts(unchanged: 3, remoteTotal: 3));
      expect(zh.confirmTitle(same), '没有要同步的改动');
      expect(zh.templateNote(same), '你是管理员，这份订阅关联了这个模板：用它的订阅都会带上这些规则');
      expect(zh.doneSummary(const LocalRulesReply(success: true, subscriptionOk: true)), '新增 0 · 更新 0');

      const denied = LocalRulesReply(success: true, subscriptionReason: '没有权限', counts: LocalRulesCounts(add: 1));
      expect(zh.confirmTitle(denied), '不能同步');

      const templateOnly = LocalRulesReply(
        success: true,
        templateOnly: true,
        templateWrite: true,
        templateFilename: 'base.yaml',
        counts: LocalRulesCounts(add: 1),
      );
      expect(zh.templateNote(templateOnly), '规则只写进这个模板：用它的订阅都会带上这些规则');
      expect(zh.doneSummary(templateOnly), '新增 1 · 更新 0 · 写进了模板 base.yaml');

      expect(zh.alsoAffects(templateOnly), isNull); // 没有 also_affects 时不出那一行
      const shared = LocalRulesReply(success: true, subscriptionOk: true, alsoAffects: ['本地规则联测', 'B']);
      expect(zh.alsoAffects(shared), '同时影响：本地规则联测、B');
      expect(zh.alsoAffectsNote, '这组规则在主控上按账号存一份，这些订阅也挂着它，会一起更新');

      expect(
        zh.outcome(const LocalRulesItem(id: 'domain:a', status: LocalRulesItemStatus.ok, line: 'DOMAIN,a,AI', target: 'AI')),
        (text: 'DOMAIN,a,AI', ok: true),
      );
      expect(
        zh.outcome(const LocalRulesItem(id: 'domain:a', status: LocalRulesItemStatus.missingGroup, group: '日本')),
        (text: '主控那份里没有「日本」，跳过', ok: false),
      );
      expect(
        zh.outcome(const LocalRulesItem(id: 'domain:a', status: LocalRulesItemStatus.invalid, reason: '值不合法')),
        (text: '跳过：值不合法', ok: false),
      );
      expect(
        zh.outcome(const LocalRulesItem(id: 'domain:a', status: LocalRulesItemStatus.invalid)),
        (text: '主控不接受这条规则，跳过', ok: false),
      );
    });
  });
}
