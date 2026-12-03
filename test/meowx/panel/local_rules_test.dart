import 'dart:convert';

import 'package:bett_box/meowx/config/meow_patch.dart';
import 'package:bett_box/meowx/config/subscription_meta.dart';
import 'package:bett_box/meowx/panel/local_rules.dart';
import 'package:bett_box/meowx/state/custom_rules.dart';
import 'package:bett_box/models/meow.dart';
import 'package:flutter_test/flutter_test.dart';

// 本地规则：指定代理组 + 同步到主控的线上格式、应答解析、同步状态（规格 MeowX 仓库 Design/local-rules.md）。
// 用例对照 MeowX 的 LocalRulesTests；`主控真实应答` 那几段是主控仓库 local_rules_test.go 跑出来的原文，一个字没改。

MeowCustomRule _r(String value, MeowRuleAction action, {MeowRuleMatch match = MeowRuleMatch.domain, String? group}) =>
    localRule(value: value, match: match, action: action, group: group);

/// 按键排序后的 JSON（同 Swift 的 `.sortedKeys`），用来和请求体原文逐字比
String _sortedJson(Object? v) {
  Object? sort(Object? x) => switch (x) {
    Map m => {for (final k in m.keys.map((k) => k.toString()).toList()..sort()) k: sort(m[k])},
    List l => [for (final e in l) sort(e)],
    _ => x,
  };
  return json.encode(sort(v));
}

const _proxy = MeowRuleAction.proxy, _direct = MeowRuleAction.direct, _reject = MeowRuleAction.reject;

void main() {
  group('指定代理组', () {
    test('组只对「代理」有意义：空串 = 不指定，别的动作不带组', () {
      expect(_r('a.test', _proxy, group: 'AI').group, 'AI');
      expect(_r('a.test', _proxy, group: '').group, isNull);
      expect(_r('a.test', _direct, group: 'AI').group, isNull);
      expect(_r('a.test', _reject, group: 'AI').group, isNull);
    });

    test('去向：跟随主代理组 / 指定的组 / 组不在 = 不生效（不退回主代理组）/ 没有代理组', () {
      bool exists(String name) => const {'主', 'AI'}.contains(name);
      final follow = _r('a.test', _proxy);
      final ai = _r('a.test', _proxy, group: 'AI');
      final gone = _r('a.test', _proxy, group: '日本');
      expect(resolveCustomRule(follow, mainGroup: '主', groupExists: exists), const LocalRuleTarget('主'));
      expect(resolveCustomRule(follow, mainGroup: null, groupExists: exists), const LocalRuleNoProxyGroup());
      expect(resolveCustomRule(ai, mainGroup: '主', groupExists: exists), const LocalRuleTarget('AI'));
      expect(resolveCustomRule(gone, mainGroup: '主', groupExists: exists), const LocalRuleMissingGroup('日本'));
      expect(customRuleLine(gone, '主', groupExists: exists), isNull);
      expect(customRuleLine(ai, '主', groupExists: exists), 'DOMAIN,a.test,AI');
      expect(
        resolveCustomRule(_r('1.2.3.4', _direct, match: MeowRuleMatch.ip), mainGroup: null, groupExists: exists),
        const LocalRuleTarget('DIRECT'),
      );
      // 手改过配置：别的动作带了组的不认
      const odd = MeowCustomRule(value: 'a.test', match: MeowRuleMatch.domain, action: _direct, group: 'AI');
      expect(customRuleLine(odd, '主', groupExists: exists), 'DOMAIN,a.test,DIRECT');
      expect(customRuleSyncSignature(odd), 'direct|');
    });

    test('落盘：旧数据没有 group；带组的读回来一样；不带组的不写这个键', () {
      final old = MeowCustomRule.fromJson(const {'value': 'a.test', 'match': 'suffix', 'action': 'proxy'});
      expect(old.group, isNull);
      expect(old.action, _proxy);
      final withGroup = _r('a.test', _proxy, match: MeowRuleMatch.suffix, group: '🤖 AI');
      expect(MeowCustomRule.fromJson(json.decode(json.encode(withGroup.toJson())) as Map<String, Object?>), withGroup);
      expect(old.toJson().containsKey('group'), isFalse);
      expect(json.encode(old.toJson()).contains('group'), isFalse);
    });

    test('可选的组：订阅里的顺序，不列隐藏的与 GLOBAL；判断组在不在时隐藏的也算', () {
      const groups = [
        {'name': '节点选择', 'type': 'select'},
        {'name': '藏', 'type': 'select', 'hidden': true},
        {'name': 'GLOBAL', 'type': 'select'},
        {'name': 'AI', 'type': 'select'},
        'x',
        {'type': 'select'},
      ];
      expect(selectableProxyGroups(groups), ['节点选择', 'AI']);
      expect(proxyGroupNames(groups), {'节点选择', '藏', 'GLOBAL', 'AI'});
      expect(selectableProxyGroups(null), isEmpty);
      expect(proxyGroupNames('x'), isEmpty);
    });

    test('交给内核的规则表：指定组走那个组；组不在当前配置里不生成、落到订阅规则', () {
      final meow = MeowSettings(
        customRules: [
          _r('ai.local-rule.test', _proxy, group: 'AI'),
          _r('gone.local-rule.test', _proxy, group: '日本'),
          _r('main.local-rule.test', _proxy),
          _r('hidden.local-rule.test', _proxy, group: '藏'),
        ],
      );
      const groups = [
        {'name': '节点选择', 'type': 'select'},
        {'name': 'AI', 'type': 'select'},
        {'name': '藏', 'type': 'select', 'hidden': true},
      ];
      const subscription = ['DOMAIN-SUFFIX,local-rule.test,REJECT', 'MATCH,节点选择'];
      expect(meowRuleTable(meow, rules: subscription, proxyGroups: groups), [
        'DOMAIN,ai.local-rule.test,AI',
        'DOMAIN,main.local-rule.test,节点选择',
        'DOMAIN,hidden.local-rule.test,藏',
        ...subscription,
      ]);
      // 换了一份没有 AI 组的订阅：那条也不生成（组回来了自动恢复）
      expect(
        meowRuleTable(meow, rules: const ['MATCH,代理'], proxyGroups: const [
          {'name': '代理', 'type': 'select'},
        ]),
        ['DOMAIN,main.local-rule.test,代理', 'MATCH,代理'],
      );
    });

    test('界面上怎么写：直连 / 代理（主代理组）/ 组名 / 拒绝；不生效的带原因', () {
      const groups = {'节点选择', 'AI'};
      expect(customRuleDisplay(_r('a', _direct), mainGroup: '节点选择', groups: groups), (text: '直连', inactiveReason: null));
      expect(customRuleDisplay(_r('a', _reject), mainGroup: '节点选择', groups: groups), (text: '拒绝', inactiveReason: null));
      expect(customRuleDisplay(_r('a', _proxy), mainGroup: '节点选择', groups: groups), (text: '代理（节点选择）', inactiveReason: null));
      expect(customRuleDisplay(_r('a', _proxy, group: 'AI'), mainGroup: '节点选择', groups: groups), (text: 'AI', inactiveReason: null));
      expect(
        customRuleDisplay(_r('a', _proxy, group: '日本'), mainGroup: '节点选择', groups: groups),
        (text: '日本', inactiveReason: '「日本」不在当前订阅，暂不生效'),
      );
      expect(
        customRuleDisplay(_r('a', _proxy), mainGroup: null, groups: const {}),
        (text: '代理', inactiveReason: '当前订阅没有代理组，暂不生效'),
      );
      expect(customRuleText(_r('a.test', _direct, match: MeowRuleMatch.suffix)), 'DOMAIN-SUFFIX,a.test');
      expect(customRuleText(_r('1.2.3.4', _direct, match: MeowRuleMatch.ip)), 'IP-CIDR,1.2.3.4/32');
      expect(customRuleText(_r('2001:db8::1', _direct, match: MeowRuleMatch.ip)), 'IP-CIDR6,2001:db8::1/128');
    });

    test('改去向（组）不新增：同值同匹配方式原位改', () {
      final list = [_r('a.test', _proxy)];
      expect(upsertCustomRule(list, _r('a.test', _proxy, group: 'AI')), [_r('a.test', _proxy, group: 'AI')]);
      expect(promoteCustomRule([_r('b.test', _direct), ...list], _r('a.test', _proxy, group: 'AI')), [
        _r('a.test', _proxy, group: 'AI'),
        _r('b.test', _direct),
      ]);
    });
  });

  group('线上格式', () {
    final rules = [
      _r('openai.com', _proxy, match: MeowRuleMatch.suffix, group: '🤖 AI'),
      _r('a.example', _direct),
      _r('203.0.113.8', _reject, match: MeowRuleMatch.ip),
    ];

    test('请求体与 MeowX 发的逐字一样（主控那边的用例喂的就是这份原文）', () {
      final payload = localRulesPayload(subKey: 'pkg:27', rules: rules, remove: [rules[1]], onMissing: LocalRulesOnMissing.main);
      expect(
        _sortedJson(payload),
        r'{"on_missing":"main","remove":[{"match":"domain","value":"a.example"}],"rules":[{"action":"proxy","group":"🤖 AI","match":"suffix","value":"openai.com"},{"action":"direct","match":"domain","value":"a.example"},{"action":"reject","match":"ip","value":"203.0.113.8"}],"sub_key":"pkg:27"}',
      );
      expect(localRulesPayload(subKey: 'pkg:1', rules: const [])['on_missing'], 'skip');
    });

    test('线上的一条读回规则；match 不认识的不要；GET 的路径', () {
      expect([for (final r in rules) localRuleFromWire(localRuleWire(r))], rules);
      expect(localRuleFromWire(const {'match': 'cidr', 'value': '1.0.0.0/8', 'action': 'direct'}), isNull);
      expect(localRuleFromWire(const {'match': 'domain', 'value': '', 'action': 'direct'}), isNull);
      expect(localRuleFromWire('x'), isNull);
      expect(localRulesListPath('pkg:27'), '/user/local-rules?sub_key=pkg%3A27');
      expect(localRulesListPath('file:我的 订阅.yaml').contains(' '), isFalse);
      expect(localRulesListPath('file:a b.yaml'), '/user/local-rules?sub_key=file%3Aa%20b.yaml');
      expect(customRuleId(rules[0]), 'suffix:openai.com');
      expect(customRuleSyncSignature(rules[0]), 'proxy|🤖 AI');
      expect(customRuleSyncSignature(rules[1]), 'direct|');
    });
  });

  group('应答', () {
    test('主控真实应答：管理员同步（订阅 + 模板）', () {
      final reply = LocalRulesReply.parse(
        json.decode(
          r'{"success":true,"subscription":{"ok":true,"name":"A","reason":""},"template":{"write":true,"filename":"base.yaml","reason":""},"main_group":"节点选择","groups":["节点选择","AI"],"rules":[{"match":"suffix","value":"openai.com","status":"ok","target":"AI","line":"DOMAIN-SUFFIX,openai.com,AI"},{"match":"domain","value":"a.example","status":"ok","target":"节点选择","line":"DOMAIN,a.example,节点选择"}],"counts":{"add":2,"update":0,"unchanged":0,"skip":0,"remove":0,"remote_total":2},"synced":[{"match":"suffix","value":"openai.com"},{"match":"domain","value":"a.example"}]}',
        ),
      )!;
      expect(reply.success && reply.subscriptionOk && reply.templateWrite && reply.canWrite && !reply.templateOnly, isTrue);
      expect((reply.subscriptionName, reply.templateFilename, reply.mainGroup), ('A', 'base.yaml', '节点选择'));
      expect(reply.rules.map((r) => r.status), [LocalRulesItemStatus.ok, LocalRulesItemStatus.ok]);
      expect(reply.rules[0].line, 'DOMAIN-SUFFIX,openai.com,AI');
      expect(reply.counts, const LocalRulesCounts(add: 2, remoteTotal: 2));
      expect(reply.synced, ['suffix:openai.com', 'domain:a.example']);
    });

    test('主控真实应答：指定的组主控那份里没有', () {
      final reply = LocalRulesReply.parse(
        json.decode(
          r'{"success":true,"subscription":{"ok":true,"name":"A","reason":""},"template":{"write":false,"filename":"","reason":""},"main_group":"节点选择","groups":["节点选择","AI"],"rules":[{"match":"suffix","value":"jp.example","status":"missing_group","group":"🇯🇵 日本"},{"match":"domain","value":"ai.example","status":"ok","target":"AI","line":"DOMAIN,ai.example,AI"}],"counts":{"add":1,"update":0,"unchanged":0,"skip":1,"remove":0,"remote_total":1},"synced":[{"match":"domain","value":"ai.example"}]}',
        ),
      )!;
      expect(reply.missingGroupCount, 1);
      expect(reply.rules[0].group, '🇯🇵 日本');
      expect(reply.templateWrite, isFalse);
      expect(reply.synced, ['domain:ai.example']);
      expect(reply.counts.skip, 1);
    });

    test('主控真实应答：只写模板（没绑套餐的管理员订阅）——订阅那一半不写，但整次能同步', () {
      final reply = LocalRulesReply.parse(
        json.decode(
          r'{"success":true,"subscription":{"ok":false,"name":"全部节点","reason":"这份订阅没有绑定套餐,规则只写进它用的模板"},"template":{"write":true,"filename":"base.yaml","reason":""},"main_group":"节点选择","groups":["节点选择","AI"],"rules":[{"match":"suffix","value":"openai.com","status":"ok","target":"AI","line":"DOMAIN-SUFFIX,openai.com,AI"},{"match":"domain","value":"a.example","status":"ok","target":"DIRECT","line":"DOMAIN,a.example,DIRECT"},{"match":"domain","value":"b.example","status":"missing_group","group":"没有这个组"}],"counts":{"add":2,"update":0,"unchanged":0,"skip":1,"remove":0,"remote_total":2},"template_only":true}',
        ),
      )!;
      expect(reply.templateOnly && reply.canWrite && !reply.subscriptionOk, isTrue);
      expect((reply.subscriptionName, reply.counts.changes, reply.missingGroupCount), ('全部节点', 2, 1));
      expect(localRulesCanSync(reply), isTrue);
      expect(localRulesTemplateNote(reply), '规则只写进这个模板：用它的订阅都会带上这些规则');
    });

    test('宽松解析：不认识的状态按 invalid、match 不认识的条目丢掉；出错应答；不是对象', () {
      final reply = LocalRulesReply.parse(
        json.decode('''
        {"success":true,
         "subscription":{"ok":true,"name":"Pro","reason":""},
         "template":{"write":true,"filename":"default.yaml","reason":"","skipped":2},
         "main_group":"🚀 节点选择","groups":["🚀 节点选择","🤖 AI"],
         "rules":[
           {"match":"suffix","value":"openai.com","status":"ok","target":"🤖 AI","line":"DOMAIN-SUFFIX,openai.com,🤖 AI"},
           {"match":"ip","value":"203.0.113.8","status":"missing_group","group":"🇯🇵 日本"},
           {"match":"domain","value":"x","status":"whatever","reason":"值不合法"},
           {"match":"cidr","value":"y","status":"ok"}],
         "counts":{"add":3,"update":1,"unchanged":1,"skip":1,"remove":0,"remote_total":7},
         "synced":[{"match":"suffix","value":"openai.com"}]}
        '''),
      )!;
      expect(reply.success && reply.subscriptionOk, isTrue);
      expect((reply.subscriptionName, reply.templateFilename, reply.templateSkipped), ('Pro', 'default.yaml', 2));
      expect((reply.mainGroup, reply.groups.length), ('🚀 节点选择', 2));
      expect(reply.rules.map((r) => r.id), ['suffix:openai.com', 'ip:203.0.113.8', 'domain:x']);
      expect(reply.rules.map((r) => r.status), [
        LocalRulesItemStatus.ok,
        LocalRulesItemStatus.missingGroup,
        LocalRulesItemStatus.invalid,
      ]);
      expect((reply.rules[1].group, reply.missingGroupCount, reply.rules[2].reason), ('🇯🇵 日本', 1, '值不合法'));
      expect(reply.counts, const LocalRulesCounts(add: 3, update: 1, unchanged: 1, skip: 1, remoteTotal: 7));
      expect(reply.counts.changes, 4);
      expect(reply.synced, ['suffix:openai.com']);
      expect(reply.canWrite && !reply.templateOnly, isTrue);

      final failed = LocalRulesReply.parse(json.decode('{"success":false,"error":"写入失败"}'))!;
      expect((failed.success, failed.error, failed.subscriptionOk, failed.canWrite), (false, '写入失败', false, false));
      expect(LocalRulesReply.parse(json.decode('[]')), isNull);
      expect(LocalRulesReply.parse(null), isNull);
    });

    test('状态码与应答变成结果或给用户看的一句话', () {
      const ok = {
        'success': true,
        'subscription': {'ok': true, 'name': 'A'},
      };
      expect(localRulesCallResult(200, ok).reply?.subscriptionName, 'A');
      expect(localRulesCallResult(200, ok).error, isNull);
      // 老主控没有这个接口：纯文本 404（解不出 JSON）或不带 error 的 404
      expect(localRulesCallResult(404, null), (reply: null, error: '这台主控还不支持同步本地规则，请先更新主控'));
      expect(localRulesCallResult(404, const {}).error, '这台主控还不支持同步本地规则，请先更新主控');
      expect(localRulesCallResult(404, const {'error': '找不到这份订阅'}).error, '找不到这份订阅');
      expect(localRulesCallResult(401, const {'error': 'unauthorized'}).error, '登录已过期，重新登录后再试');
      expect(localRulesCallResult(200, null).error, '主控应答无法解析');
      expect(localRulesCallResult(500, const {'success': false, 'error': '写入失败'}).error, '写入失败');
      expect(localRulesCallResult(400, const {'success': false}).error, '主控拒绝了这次请求（400）');
    });

    test('同步页上的文字', () {
      const reply = LocalRulesReply(
        success: true,
        subscriptionOk: true,
        templateWrite: true,
        templateFilename: 'default.yaml',
        templateSkipped: 1,
        counts: LocalRulesCounts(add: 2, update: 1, unchanged: 2, skip: 1, remove: 1, remoteTotal: 9),
      );
      expect(localRulesCanSync(reply), isTrue);
      expect(localRulesConfirmTitle(reply), '同步 3 条到主控');
      expect(localRulesTemplateNote(reply), '你是管理员，这份订阅关联了这个模板：用它的订阅都会带上这些规则（1 条指定的组模板里没有，不写进模板）');
      expect(localRulesDoneSummary(reply), '新增 2 · 更新 1 · 删除 1 · 跳过 1 · 同时写了模板 default.yaml');
      expect(localRulesSyncedLog(reply), '本地规则已同步到主控：新增 2、更新 1、删除 1、跳过 1（同时写了模板 default.yaml）');

      const same = LocalRulesReply(success: true, subscriptionOk: true, counts: LocalRulesCounts(unchanged: 3, remoteTotal: 3));
      expect(localRulesCanSync(same), isFalse);
      expect(localRulesConfirmTitle(same), '没有要同步的改动');
      expect(localRulesDoneSummary(same), '新增 0 · 更新 0');

      const denied = LocalRulesReply(success: true, subscriptionReason: '没有权限', counts: LocalRulesCounts(add: 1));
      expect(localRulesCanSync(denied), isFalse);
      expect(localRulesConfirmTitle(denied), '不能同步');

      const templateOnly = LocalRulesReply(
        success: true,
        templateOnly: true,
        templateWrite: true,
        templateFilename: 'base.yaml',
        counts: LocalRulesCounts(add: 1),
      );
      expect(localRulesDoneSummary(templateOnly), '新增 1 · 更新 0 · 写进了模板 base.yaml');
      expect(localRulesSyncedLog(templateOnly), '本地规则已同步到主控：新增 1、更新 0、删除 0、跳过 0（只写了模板 base.yaml）');

      expect(
        localRulesOutcome(const LocalRulesItem(id: 'domain:a', status: LocalRulesItemStatus.ok, line: 'DOMAIN,a,AI', target: 'AI')),
        (text: 'DOMAIN,a,AI', ok: true),
      );
      expect(
        localRulesOutcome(const LocalRulesItem(id: 'domain:a', status: LocalRulesItemStatus.missingGroup, group: '日本')),
        (text: '主控那份里没有「日本」，跳过', ok: false),
      );
      expect(
        localRulesOutcome(const LocalRulesItem(id: 'domain:a', status: LocalRulesItemStatus.invalid, reason: '值不合法')),
        (text: '跳过：值不合法', ok: false),
      );
      expect(
        localRulesOutcome(const LocalRulesItem(id: 'domain:a', status: LocalRulesItemStatus.invalid)),
        (text: '主控不接受这条规则，跳过', ok: false),
      );
    });
  });

  group('同步状态', () {
    final a = _r('a.test', _proxy, match: MeowRuleMatch.suffix, group: 'AI');
    final b = _r('b.test', _direct);
    final scope = LocalRulesSyncState.scopeOf(panelHost: 'Panel.Example', subKey: 'pkg:1');

    test('按「主控主机|订阅键」记；改了去向 / 组、换了订阅都变回未同步', () {
      expect(scope, 'panel.example|pkg:1');
      var state = const LocalRulesSyncState();
      expect(state.unsyncedCount([a, b], scope), 2);
      state = state.marking(synced: [customRuleId(a), 'domain:gone.test'], rules: [a, b], scope: scope);
      expect(state.isSynced(a, scope), isTrue);
      expect(state.isSynced(b, scope), isFalse);
      expect(state.entries.length, 1); // 本机没有的不记
      expect(state.unsyncedCount([a, b], scope), 1);
      // 改了去向 / 组：变回未同步
      expect(state.isSynced(a.copyWith(group: null), scope), isFalse);
      expect(state.isSynced(_r('a.test', _direct, match: MeowRuleMatch.suffix), scope), isFalse);
      // 换了订阅 / 没有可同步的订阅：都算未同步
      expect(state.isSynced(a, 'panel.example|pkg:2'), isFalse);
      expect(state.isSynced(a, null), isFalse);
      // 换订阅后同步：旧记录清掉
      final other = state.marking(synced: [customRuleId(b)], rules: [a, b], scope: 'panel.example|pkg:2');
      expect(other.entries, {customRuleId(b): customRuleSyncSignature(b)});
      expect(state.removing(customRuleId(a)).entries, isEmpty);
      expect(identical(state.removing('domain:none'), state), isTrue);
    });

    test('落盘读回；坏数据 = 空', () {
      final state = const LocalRulesSyncState().marking(synced: [customRuleId(a)], rules: [a], scope: scope);
      expect(LocalRulesSyncState.fromJson(json.decode(json.encode(state.toJson()))), state);
      expect(LocalRulesSyncState.fromJson('x'), const LocalRulesSyncState());
      expect(LocalRulesSyncState.fromJson(const {'scope': 1, 'entries': []}), const LocalRulesSyncState());
    });
  });

  group('能不能同步', () {
    SubscriptionMeta meta({String key = 'pkg:27', String realtimeUrl = ''}) =>
        SubscriptionMeta(url: 'https://panel.example/x/abc', key: key, realtimeUrl: realtimeUrl);

    test('登录着、当前订阅是这台主控的、带了订阅键：能同步', () {
      final a = localRulesAvailability(
        host: 'https://Panel.Example/',
        token: 't',
        profileUrl: 'https://panel.example/x/abc',
        profileName: 'Pro',
        meta: meta(),
      );
      expect(a.reason, isNull);
      expect(
        a.target,
        const LocalRulesTarget(base: 'https://panel.example', token: 't', subKey: 'pkg:27', scope: 'panel.example|pkg:27', name: 'Pro'),
      );
      // 订阅挂在订阅域名上：靠拉订阅时主控给的实时通道地址认
      final viaSubDomain = localRulesAvailability(
        host: 'panel.example',
        token: 't',
        profileUrl: 'https://sub.example/x/abc',
        profileName: 'Pro',
        meta: SubscriptionMeta(url: 'https://sub.example/x/abc', key: 'file:a.yaml', realtimeUrl: 'https://panel.example'),
      );
      expect(viaSubDomain.target?.scope, 'panel.example|file:a.yaml');
    });

    test('不能同步时各写各的原因', () {
      String? reason({String host = 'panel.example', String token = 't', String? url = 'https://panel.example/x/abc', SubscriptionMeta? m}) =>
          localRulesAvailability(host: host, token: token, profileUrl: url, profileName: 'Pro', meta: m).reason;
      expect(reason(token: '', m: meta()), '登录主控后才能同步');
      expect(reason(host: '', m: meta()), '登录主控后才能同步');
      expect(reason(url: null), '当前没有在用的订阅');
      expect(reason(url: ' '), '当前没有在用的订阅');
      expect(reason(url: 'https://other.example/sub', m: meta()), '当前在用的不是登录的这台主控的订阅');
      expect(
        reason(url: 'https://sub.example/x/abc', m: meta(realtimeUrl: 'https://other-panel.example')),
        '当前在用的不是登录的这台主控的订阅',
      );
      expect(reason(m: meta(key: '')), '这份订阅没有带订阅标识：刷新一次订阅再试；仍然没有说明主控版本太旧');
      expect(reason(), '这份订阅没有带订阅标识：刷新一次订阅再试；仍然没有说明主控版本太旧');
    });
  });
}
