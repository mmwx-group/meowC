import 'package:bett_box/common/common.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/l10n/l10n.dart';
import 'package:bett_box/meowx/pages/connections/conn_rule_card.dart';
import 'package:bett_box/meowx/pages/me/settings_rows.dart';
import 'package:bett_box/meowx/pages/settings/custom_rules_page.dart';
import 'package:bett_box/meowx/pages/settings/local_rules_sync_page.dart';
import 'package:bett_box/meowx/state/custom_rules.dart';
import 'package:bett_box/meowx/state/local_rules_sync.dart';
import 'package:bett_box/meowx/state/meow_settings.dart';
import 'package:bett_box/meowx/state/overrides.dart';
import 'package:bett_box/meowx/state/status.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:bett_box/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

// 本地规则（原「自定义规则」）的入口：动态页连接详情里的「这个域名走」、「我的 › 设置 › 本地规则」与它的「同步到主控」。
// MeowX 设置换成不落盘的替身，主代理组与代理组直接给定；主控换成记请求、回固定应答的替身，同步状态存内存。

class _Meow extends MeowSetting {
  _Meow(this.initial);
  final MeowSettings initial;

  @override
  MeowSettings build() => initial;

  @override
  void onUpdate(MeowSettings value) {}
}

class _Vpn extends VpnSetting {
  @override
  VpnProps build() => const VpnProps();

  @override
  void onUpdate(VpnProps value) {}
}

class _Patch extends PatchClashConfig {
  _Patch(this.mode);
  final Mode mode;

  @override
  ClashConfig build() => ClashConfig(mode: mode);

  @override
  void onUpdate(ClashConfig value) {}
}

const _p = MeowRuleAction.proxy;
const _ruleModeCaption = '只在规则模式下生效，优先于订阅规则；之后的新连接起生效。';

const _target = LocalRulesTarget(
  base: 'https://panel.example',
  token: 't',
  subKey: 'pkg:27',
  scope: 'panel.example|pkg:27',
  name: 'Pro 套餐',
);

class _MemoryStorage extends LocalRulesSyncStorage {
  _MemoryStorage(this.saved);
  LocalRulesSyncState saved;

  @override
  Future<LocalRulesSyncState> read() async => saved;

  @override
  Future<void> write(LocalRulesSyncState state) async => saved = state;
}

/// 主控的替身：记下每次请求，按 [reply] 给应答（状态码, JSON）。
class _Panel {
  final calls = <(String, Map<String, dynamic>)>[];
  ({int status, Map<String, dynamic>? body}) Function(String path, Map<String, dynamic> payload) reply =
      (_, _) => (status: 404, body: null);

  Future<({int status, Map<String, dynamic>? body})> call(LocalRulesTarget target, String path, Map<String, dynamic> payload) async {
    calls.add((path, payload));
    return reply(path, payload);
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  MeowSettings meow = const MeowSettings(),
  Size size = const Size(360, 900),
  double textScale = 1.4,
  Mode mode = Mode.rule,
  String? group = '节点选择',
  List<String> groups = const ['节点选择', 'AI'],
  LocalRulesAvailability availability = (target: null, reason: LocalRulesUnavailable.notLoggedIn),
  LocalRulesSyncState synced = const LocalRulesSyncState(),
  _Panel? panel,
  Locale? locale,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // mePush → BaseNavigator.push 按视口宽度选转场
  globalState.appState = AppState(
    viewSize: size,
    brightness: Brightness.light,
    version: 0,
    requests: FixedList(1),
    logs: FixedList(1),
    traffics: FixedList(1),
    totalTraffic: Traffic(),
    systemUiOverlayStyle: const SystemUiOverlayStyle(),
  );
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        isRunningProvider.overrideWithValue(false),
        meowSettingProvider.overrideWith(() => _Meow(meow)),
        vpnSettingProvider.overrideWith(_Vpn.new),
        patchClashConfigProvider.overrideWith(() => _Patch(mode)),
        mainProxyGroupProvider.overrideWithValue(group),
        proxyGroupsProvider.overrideWithValue((selectable: groups, all: groups.toSet())),
        localRulesAvailabilityProvider.overrideWithValue(availability),
        localRulesSyncStorageProvider.overrideWithValue(_MemoryStorage(synced)),
        localRulesRpcProvider.overrideWithValue((panel ?? _Panel()).call),
      ],
      child: MaterialApp(
        // 给了语言才挂多语言（挂了文案就走 arb）；不给 = 多语言没加载，文案用简体回落
        locale: locale,
        localizationsDelegates: locale == null
            ? null
            : const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate],
        supportedLocales: locale == null ? const [Locale('en', 'US')] : AppLocalizations.delegate.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

ProviderContainer _container(WidgetTester tester, Type type) => ProviderScope.containerOf(tester.element(find.byType(type).first));

List<MeowCustomRule> _rules(WidgetTester tester, Type type) => _container(tester, type).read(meowSettingProvider).customRules;

/// 动作按钮是不是高亮（选中态）
bool _selected(WidgetTester tester, String label) =>
    tester
        .widget<Semantics>(
          find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is Semantics && (w.properties.button ?? false))).first,
        )
        .properties
        .selected ??
    false;

/// 「当前规则」那一行（规则文本 → 去向，一段富文本）
Finder _current(String text) => find.text(text, findRichText: true);

/// 打开「代理 ▾」的组菜单，点其中一项
Future<void> _pickGroup(WidgetTester tester, String item) async {
  await tester.tap(find.text('代理'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('连接详情：直连 / 代理 ▾ / 拒绝，「代理」点开选组、选一项立刻保存，按钮下小字是实际走的组；已有规则显示出来、可删除；1.4 倍字号窄卡不溢出', (tester) async {
    await _pump(
      tester,
      const Center(child: SizedBox(width: 268, child: ConnRuleCard(host: 'WWW.YouTube.com', ip: '198.51.100.44'))),
    );
    expect(find.text('这个域名走'), findsOneWidget);
    expect(find.text('www.youtube.com'), findsOneWidget);
    expect(find.text('直连'), findsOneWidget);
    expect(find.text('代理'), findsOneWidget);
    expect(find.text('节点选择'), findsOneWidget); // 「代理」下面的小字
    expect(find.text('拒绝'), findsOneWidget);
    expect(find.text('当前规则'), findsNothing);
    expect(find.text('还没有本地规则，按订阅规则分流'), findsOneWidget);
    expect(find.text(_ruleModeCaption), findsOneWidget);
    // 分段的顺序同 MeowX：「含子域名」在前、「仅此域名」在后
    expect(tester.getCenter(find.text('含子域名')).dx, lessThan(tester.getCenter(find.text('仅此域名')).dx));

    // 点「代理」：弹出组菜单，最上面是跟随主代理组；默认含子域名
    await tester.tap(find.text('代理'));
    await tester.pumpAndSettle();
    expect(find.text('跟随主代理组（节点选择）'), findsOneWidget);
    expect(find.text('指定代理组'), findsOneWidget);
    expect(find.text('AI'), findsOneWidget);
    expect(_rules(tester, ConnRuleCard), isEmpty); // 还没选，不保存
    await tester.tap(find.text('跟随主代理组（节点选择）'));
    await tester.pumpAndSettle();
    expect(_rules(tester, ConnRuleCard), [const MeowCustomRule(value: 'www.youtube.com', match: MeowRuleMatch.suffix, action: _p)]);
    expect(_current('DOMAIN-SUFFIX,www.youtube.com → 代理（节点选择）'), findsOneWidget);
    expect(_selected(tester, '代理'), isTrue);
    expect(_selected(tester, '直连'), isFalse);

    // 已是代理时再点 = 改组：不新增，小字换成指定的组
    await _pickGroup(tester, 'AI');
    expect(_rules(tester, ConnRuleCard), [
      const MeowCustomRule(value: 'www.youtube.com', match: MeowRuleMatch.suffix, action: _p, group: 'AI'),
    ]);
    expect(_current('DOMAIN-SUFFIX,www.youtube.com → AI'), findsOneWidget);
    expect(find.text('节点选择'), findsNothing);
    expect(_selected(tester, '代理'), isTrue);

    // 同一档再点别的动作：改动作，不新增；组清掉
    await tester.tap(find.text('直连'));
    await tester.pumpAndSettle();
    expect(_rules(tester, ConnRuleCard), [const MeowCustomRule(value: 'www.youtube.com', match: MeowRuleMatch.suffix)]);
    expect(_selected(tester, '直连'), isTrue);
    expect(find.text('节点选择'), findsOneWidget); // 小字回到主代理组

    // 仅此域名 + 拒绝：新加一条放最前，「当前规则」换成它
    await tester.tap(find.text('仅此域名'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('拒绝'));
    await tester.pumpAndSettle();
    expect(_rules(tester, ConnRuleCard).map((r) => (r.match, r.action)), [
      (MeowRuleMatch.domain, MeowRuleAction.reject),
      (MeowRuleMatch.suffix, MeowRuleAction.direct),
    ]);
    expect(_current('DOMAIN,www.youtube.com → 拒绝'), findsOneWidget);

    // 删除当前规则：下一条命中的接着显示
    await tester.tap(find.byTooltip('删除规则'));
    await tester.pumpAndSettle();
    expect(_rules(tester, ConnRuleCard), [const MeowCustomRule(value: 'www.youtube.com', match: MeowRuleMatch.suffix)]);
    expect(_current('DOMAIN-SUFFIX,www.youtube.com → 直连'), findsOneWidget);
  });

  testWidgets('连接详情：指定的组不在当前订阅 = 灰色 + 原因，菜单里照样列着它；换成在的组就恢复', (tester) async {
    await _pump(
      tester,
      const ConnRuleCard(host: 'abema.tv', ip: ''),
      meow: const MeowSettings(customRules: [MeowCustomRule(value: 'abema.tv', action: _p, group: '日本专线')]),
    );
    expect(_current('DOMAIN-SUFFIX,abema.tv → 日本专线'), findsOneWidget);
    expect(find.text('「日本专线」不在当前订阅，暂不生效'), findsOneWidget);
    expect(_selected(tester, '代理'), isTrue);
    await tester.tap(find.text('代理'));
    await tester.pumpAndSettle();
    expect(find.text('日本专线（不在当前订阅）'), findsOneWidget);
    await tester.tap(find.text('AI'));
    await tester.pumpAndSettle();
    expect(_rules(tester, ConnRuleCard).single.group, 'AI');
    expect(find.text('「日本专线」不在当前订阅，暂不生效'), findsNothing);
  });

  testWidgets('连接详情：同一条规则被前面更宽的规则挡住时不高亮，点了挪到最前、立即生效', (tester) async {
    // 先「仅此域名 → 直连」、后来又加了「含子域名 → 拒绝」（放在最前）：生效的是拒绝
    await _pump(
      tester,
      const ConnRuleCard(host: 'www.youtube.com', ip: ''),
      meow: const MeowSettings(
        customRules: [
          MeowCustomRule(value: 'www.youtube.com', action: MeowRuleAction.reject),
          MeowCustomRule(value: 'www.youtube.com', match: MeowRuleMatch.domain),
        ],
      ),
    );
    // 停在生效的那一档（含子域名），高亮拒绝
    expect(_current('DOMAIN-SUFFIX,www.youtube.com → 拒绝'), findsOneWidget);
    expect(_selected(tester, '拒绝'), isTrue);

    // 切到仅此域名：那条「直连」被挡住，不高亮
    await tester.tap(find.text('仅此域名'));
    await tester.pumpAndSettle();
    expect(_selected(tester, '直连'), isFalse);
    expect(_selected(tester, '拒绝'), isFalse);

    // 点直连：挪到最前，当前规则换成它
    await tester.tap(find.text('直连'));
    await tester.pumpAndSettle();
    expect(_rules(tester, ConnRuleCard), const [
      MeowCustomRule(value: 'www.youtube.com', match: MeowRuleMatch.domain),
      MeowCustomRule(value: 'www.youtube.com', action: MeowRuleAction.reject),
    ]);
    expect(_current('DOMAIN,www.youtube.com → 直连'), findsOneWidget);
    expect(_selected(tester, '直连'), isTrue);
  });

  testWidgets('连接详情：父域名的规则也算「当前规则」（不高亮本域名的按钮）；只有 IP 的连接按 IP 加（没有匹配方式可选）', (tester) async {
    await _pump(
      tester,
      const ConnRuleCard(host: 'mail.google.com', ip: ''),
      meow: const MeowSettings(customRules: [MeowCustomRule(value: 'google.com', action: _p)]),
    );
    expect(_current('DOMAIN-SUFFIX,google.com → 代理（节点选择）'), findsOneWidget);
    expect(_selected(tester, '代理'), isFalse);

    await _pump(tester, const ConnRuleCard(host: '', ip: '2001:DB8::1'));
    expect(find.text('这个 IP 走'), findsOneWidget);
    expect(find.text('含子域名'), findsNothing);
    await tester.tap(find.text('拒绝'));
    await tester.pumpAndSettle();
    expect(_rules(tester, ConnRuleCard), [const MeowCustomRule(value: '2001:db8::1', match: MeowRuleMatch.ip, action: MeowRuleAction.reject)]);
    expect(_current('IP-CIDR6,2001:db8::1/128 → 拒绝'), findsOneWidget);

    // 域名、IP 都没有：不显示
    await _pump(tester, const ConnRuleCard(host: '', ip: ''));
    expect(find.text('这个 IP 走'), findsNothing);
    expect(find.text('这个域名走'), findsNothing);
  });

  testWidgets('连接详情：域名连接不拿详情里的目标 IP 去比 IP 规则（内核里 IP 规则是 no-resolve，匹配时还没有这个 IP）', (tester) async {
    await _pump(
      tester,
      const ConnRuleCard(host: 'www.example.com', ip: '1.2.3.4'),
      meow: const MeowSettings(customRules: [MeowCustomRule(value: '1.2.3.4', match: MeowRuleMatch.ip, action: MeowRuleAction.reject)]),
    );
    expect(find.text('这个域名走'), findsOneWidget);
    expect(find.text('当前规则'), findsNothing);
    // 域名带下划线也按域名加（同 iOS），不退回 IP 规则
    await _pump(tester, const ConnRuleCard(host: 'foo_bar.example.com', ip: '1.2.3.4'));
    expect(find.text('这个域名走'), findsOneWidget);
    expect(find.text('foo_bar.example.com'), findsOneWidget);
  });

  testWidgets('连接详情：不在规则模式时提示本地规则不生效；没有代理组时「代理」不弹菜单、小字写无代理组', (tester) async {
    await _pump(tester, const ConnRuleCard(host: 'www.example.com', ip: ''), mode: Mode.global, group: null, groups: const []);
    expect(find.text('当前是全局模式，本地规则不生效（只在规则模式下生效）。'), findsOneWidget);
    expect(find.text(_ruleModeCaption), findsNothing);
    expect(find.text('无代理组'), findsOneWidget);
    await tester.tap(find.text('代理'));
    await tester.pumpAndSettle();
    expect(find.text('指定代理组'), findsNothing);
    expect(_rules(tester, ConnRuleCard), [const MeowCustomRule(value: 'www.example.com', action: _p)]);
    expect(find.text('当前订阅没有代理组，暂不生效'), findsOneWidget);
  });

  testWidgets('连接详情：满 1000 条时新加提示「最多 1000 条」、不加；已有的照样能改', (tester) async {
    final full = [for (var i = 0; i < overridesLimit; i++) MeowCustomRule(value: 'h$i.example.com')];
    await _pump(tester, const ConnRuleCard(host: 'new.example.com', ip: ''), meow: MeowSettings(customRules: full));
    await tester.tap(find.text('拒绝'));
    await tester.pumpAndSettle();
    expect(find.text(overridesLimitMessage), findsOneWidget);
    expect(_rules(tester, ConnRuleCard), full);

    await _pump(tester, const ConnRuleCard(host: 'h5.example.com', ip: ''), meow: MeowSettings(customRules: full));
    await tester.tap(find.text('拒绝'));
    await tester.pumpAndSettle();
    expect(find.text(overridesLimitMessage), findsNothing);
    final after = _rules(tester, ConnRuleCard);
    expect(after, hasLength(overridesLimit));
    expect(after.first, const MeowCustomRule(value: 'h5.example.com', action: MeowRuleAction.reject));
  });

  testWidgets('设置：入口行显示条数，进子页列出域名 / 匹配方式 / 去向；新增（链接规范化）、编辑、删除', (tester) async {
    const meow = MeowSettings(
      customRules: [
        MeowCustomRule(value: 'example.org', action: _p),
        MeowCustomRule(value: '1.2.3.4', match: MeowRuleMatch.ip, action: MeowRuleAction.reject),
      ],
    );
    await _pump(tester, const SingleChildScrollView(child: TrafficRows()), meow: meow);
    expect(find.text('本地规则'), findsOneWidget);
    expect(find.text('2 条'), findsOneWidget);
    await tester.tap(find.text('本地规则'));
    await tester.pumpAndSettle();

    expect(find.byType(CustomRulesPage), findsOneWidget);
    expect(find.text('已添加（2）'), findsOneWidget);
    expect(find.text('example.org'), findsOneWidget);
    expect(find.text('含子域名 · 未同步', findRichText: true), findsOneWidget);
    expect(find.text('代理（节点选择）'), findsOneWidget);
    expect(find.text('1.2.3.4'), findsOneWidget);
    expect(find.text('IP · 未同步', findRichText: true), findsOneWidget);
    expect(find.text('拒绝'), findsOneWidget);
    // 没登录：同步那一行灰着写原因
    expect(find.text('同步到主控'), findsOneWidget);
    expect(find.text('登录主控后才能同步'), findsOneWidget);

    // 新增：不合法 → 提示、不保存
    await tester.tap(find.byTooltip('添加规则'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    // 编辑框的文字逐字同 MeowX
    expect(find.descendant(of: dialog, matching: find.text('添加规则')), findsOneWidget);
    expect(find.text('域名或 IP，如 example.com'), findsOneWidget);
    expect(find.text('可以直接粘贴网址，会去掉协议头、路径与端口。不支持通配符与网段。'), findsOneWidget);
    expect(find.text('匹配方式'), findsOneWidget);
    // 缺省选「含子域名」，它排在「仅此域名」前面（同 MeowX）
    expect(find.text('example.com 与它的所有子域名（DOMAIN-SUFFIX）'), findsOneWidget);
    expect(
      tester.getCenter(find.descendant(of: dialog, matching: find.text('含子域名'))).dx,
      lessThan(tester.getCenter(find.descendant(of: dialog, matching: find.text('仅此域名'))).dx),
    );
    expect(find.text('动作'), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('代理组')), findsNothing); // 动作不是代理时没有这一行
    expect(find.text('删除规则'), findsNothing); // 新增时没有
    // 还没输入：保存不可点
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, '保存')).onPressed, isNull);
    final field = find.descendant(of: dialog, matching: find.byType(TextField));
    await tester.enterText(field, '*.bad.example');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pump();
    expect(find.text('格式不对：填域名或单个 IP，如 example.com、1.2.3.4（不支持通配符与网段）'), findsOneWidget);

    // 整条链接 → 域名；仅此域名 + 拒绝；新的放最前
    await tester.enterText(field, 'https://Ads.Example.com:8443/track?id=1');
    await tester.pump();
    await tester.tap(find.descendant(of: dialog, matching: find.text('仅此域名')));
    await tester.pumpAndSettle();
    expect(find.text('只匹配这一个域名（DOMAIN）'), findsOneWidget);
    await tester.ensureVisible(find.descendant(of: dialog, matching: find.text('拒绝')));
    await tester.tap(find.descendant(of: dialog, matching: find.text('拒绝')));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(_rules(tester, CustomRulesPage).first, const MeowCustomRule(value: 'ads.example.com', match: MeowRuleMatch.domain, action: MeowRuleAction.reject));
    expect(find.text('仅此域名 · 未同步', findRichText: true), findsOneWidget);
    expect(find.text('已添加（3）'), findsOneWidget);

    // 编辑：点一条，改成直连
    await tester.tap(find.text('example.org'));
    await tester.pumpAndSettle();
    expect(find.text('编辑规则'), findsOneWidget);
    expect(find.text('删除规则'), findsOneWidget);
    await tester.ensureVisible(find.descendant(of: dialog, matching: find.text('直连')));
    await tester.tap(find.descendant(of: dialog, matching: find.text('直连')));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(_rules(tester, CustomRulesPage)[1], const MeowCustomRule(value: 'example.org'));
    expect(find.text('直连'), findsOneWidget);

    // 删除（没同步过的不问主控）
    await tester.tap(find.byTooltip('删除').first);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(_rules(tester, CustomRulesPage).map((r) => r.value), ['example.org', '1.2.3.4']);

    // 编辑框里的「删除规则」：输入的是 IP 时不给选匹配方式
    await tester.tap(find.text('1.2.3.4'));
    await tester.pumpAndSettle();
    expect(find.text('输入的是 IP，按 IP 匹配'), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('仅此域名')), findsNothing);
    await tester.ensureVisible(find.text('删除规则'));
    await tester.tap(find.text('删除规则'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(_rules(tester, CustomRulesPage).map((r) => r.value), ['example.org']);
  });

  testWidgets('编辑框：屏宽 400 以上（对话框宽度不再被钉死）、各种字号下打开都不抛版面例外；内容定宽', (tester) async {
    // AlertDialog 按固有宽度排版，分段里的 LayoutBuilder 报不出固有宽度：以前 debug 下宽于 360 就抛
    // 「LayoutBuilder does not support returning intrinsic dimensions」
    for (final (size, scale) in const [(Size(400, 900), 1.0), (Size(412, 915), 1.4), (Size(840, 600), 1.0), (Size(1280, 800), 1.0)]) {
      await _pump(
        tester,
        const CustomRulesPage(),
        meow: const MeowSettings(customRules: [MeowCustomRule(value: 'openai.com', action: _p, group: 'AI')]),
        size: size,
        textScale: scale,
      );
      // 新增（直连）
      await tester.tap(find.byTooltip('添加规则'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size 新增');
      expect(find.byType(AlertDialog), findsOneWidget);
      // 宽屏上对话框不跟着屏幕变宽：内容 400 + 两侧内边距
      final width = tester.getSize(find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first).width;
      expect(width, lessThanOrEqualTo(customRuleEditorWidth + 48), reason: '$size');
      expect(width, size.width >= 560 ? customRuleEditorWidth + 48 : size.width - 80, reason: '$size');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      // 编辑（代理 + 指定组：多「代理组」一栏与「删除规则」）
      await tester.tap(find.text('openai.com'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size 编辑');
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('代理组')), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('设置：动作选「代理」时多一行「代理组」，可以跟随主代理组或指定一个组；改成别的动作组就清掉', (tester) async {
    await _pump(
      tester,
      const CustomRulesPage(),
      meow: const MeowSettings(customRules: [MeowCustomRule(value: 'openai.com', action: _p)]),
    );
    await tester.tap(find.text('openai.com'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(find.descendant(of: dialog, matching: find.text('代理组')), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('跟随主代理组（节点选择）')), findsOneWidget);
    expect(
      find.text('跟随主代理组：订阅里兜底规则指向的那个组，换订阅后自动跟着变。指定的组不在当前订阅里时这条规则暂不生效。'),
      findsOneWidget,
    );
    await tester.tap(find.descendant(of: dialog, matching: find.text('跟随主代理组（节点选择）')));
    await tester.pumpAndSettle();
    expect(find.text('指定代理组'), findsOneWidget);
    await tester.tap(find.text('AI').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(_rules(tester, CustomRulesPage), [const MeowCustomRule(value: 'openai.com', action: _p, group: 'AI')]);
    expect(find.text('AI'), findsOneWidget); // 列表里去向写组名

    // 再编辑成拒绝：组不留
    await tester.tap(find.text('openai.com'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.descendant(of: dialog, matching: find.text('拒绝')));
    await tester.tap(find.descendant(of: dialog, matching: find.text('拒绝')));
    await tester.pump();
    expect(find.descendant(of: dialog, matching: find.text('代理组')), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(_rules(tester, CustomRulesPage), [const MeowCustomRule(value: 'openai.com', action: MeowRuleAction.reject)]);
  });

  testWidgets('设置：指定的组不在当前订阅 = 去向灰色删除线 + 原因，编辑框里照样列着它', (tester) async {
    await _pump(
      tester,
      const CustomRulesPage(),
      meow: const MeowSettings(customRules: [MeowCustomRule(value: 'abema.tv', action: _p, group: '日本专线')]),
    );
    expect(find.text('「日本专线」不在当前订阅，暂不生效'), findsOneWidget);
    expect(tester.widget<Text>(find.text('日本专线')).style?.decoration, TextDecoration.lineThrough);
    await tester.tap(find.text('abema.tv'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('日本专线（不在当前订阅）')), findsOneWidget);
    // 不动它直接保存：组还在
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(_rules(tester, CustomRulesPage).single.group, '日本专线');
  });

  testWidgets('设置：订阅里没有代理组时「代理」不带组名、标暂不生效；编辑框里「代理组」只有跟随主代理组（—）', (tester) async {
    await _pump(
      tester,
      const CustomRulesPage(),
      meow: const MeowSettings(customRules: [MeowCustomRule(value: 'example.org', action: _p)]),
      group: null,
      groups: const [],
    );
    expect(find.text('代理'), findsOneWidget);
    expect(find.text('当前订阅没有代理组，暂不生效'), findsOneWidget);
    await tester.tap(find.text('example.org'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(find.descendant(of: dialog, matching: find.text('跟随主代理组（—）')), findsOneWidget);
    await tester.ensureVisible(find.descendant(of: dialog, matching: find.text('跟随主代理组（—）')));
    await tester.tap(find.descendant(of: dialog, matching: find.text('跟随主代理组（—）')));
    await tester.pumpAndSettle();
    expect(find.text('指定代理组'), findsNothing); // 没有可选的组：不画空的小标题
  });

  testWidgets('英文：三处页面的文字走 arb（照 MeowX 的英文）', (tester) async {
    addTearDown(() => Intl.defaultLocale = null);
    const en = Locale('en');
    const rules = [
      MeowCustomRule(value: 'openai.com', action: _p, group: 'AI'),
      MeowCustomRule(value: 'abema.tv', action: _p, group: 'JP'),
      MeowCustomRule(value: 'a.example', match: MeowRuleMatch.domain),
    ];
    await _pump(
      tester,
      const CustomRulesPage(),
      meow: const MeowSettings(customRules: rules),
      group: 'Proxy',
      groups: const ['Proxy', 'AI'],
      availability: (target: _target, reason: null),
      textScale: 1,
      locale: en,
    );
    await tester.pumpAndSettle();
    expect(find.text('Local Rules'), findsOneWidget);
    expect(find.text('Sync to Panel…'), findsOneWidget);
    expect(find.text('3 not synced · writes to “Pro 套餐”'), findsOneWidget);
    expect(find.text('Added (3)'), findsOneWidget);
    expect(find.text('Include Subdomains · Not synced', findRichText: true), findsNWidgets(2));
    expect(find.text('This Domain Only · Not synced', findRichText: true), findsOneWidget);
    expect(find.text('Direct'), findsOneWidget);
    expect(find.text('“JP” isn’t in the current subscription. Inactive for now.'), findsOneWidget);
    expect(find.textContaining('本地规则'), findsNothing);

    // 编辑框
    await tester.tap(find.text('openai.com'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    for (final text in ['Edit Rule', 'Match Type', 'Action', 'Proxy Groups', 'Delete Rule', 'Cancel', 'Save', 'Reject']) {
      expect(find.descendant(of: dialog, matching: find.text(text)), findsOneWidget, reason: text);
    }
    expect(find.text('example.com and all its subdomains (DOMAIN-SUFFIX)'), findsOneWidget);
    expect(
      tester.getCenter(find.descendant(of: dialog, matching: find.text('Include Subdomains'))).dx,
      lessThan(tester.getCenter(find.descendant(of: dialog, matching: find.text('This Domain Only'))).dx),
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // 不能同步的原因
    await _pump(
      tester,
      const CustomRulesPage(),
      meow: const MeowSettings(customRules: rules),
      availability: (target: null, reason: LocalRulesUnavailable.noSubscription),
      locale: en,
    );
    await tester.pumpAndSettle();
    expect(find.text('Sync to Panel'), findsOneWidget);
    expect(find.text('No subscription in use'), findsOneWidget);

    // 连接详情
    await _pump(
      tester,
      const ConnRuleCard(host: 'chat.openai.com', ip: ''),
      meow: const MeowSettings(customRules: rules),
      group: 'Proxy',
      groups: const ['Proxy', 'AI'],
      mode: Mode.direct,
      textScale: 1,
      locale: en,
    );
    await tester.pumpAndSettle();
    expect(find.text('Route This Domain'), findsOneWidget);
    expect(find.text('Current Rule'), findsOneWidget);
    expect(_current('DOMAIN-SUFFIX,openai.com → AI'), findsOneWidget);
    expect(find.text('Currently in Direct mode. Local rules only apply in Rule mode.'), findsOneWidget);
    await tester.tap(find.text('Proxy').first);
    await tester.pumpAndSettle();
    expect(find.text('Follow main group (Proxy)'), findsOneWidget);
    expect(find.text('Choose a Group'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    // 同步页
    final panel = _Panel()
      ..reply = (_, _) => (
        status: 200,
        body: {
          'success': true,
          'subscription': {'ok': true, 'name': 'Pro', 'reason': ''},
          'template': {'write': true, 'filename': 'default.yaml', 'reason': ''},
          'main_group': 'Proxy',
          'rules': [
            {'match': 'suffix', 'value': 'openai.com', 'status': 'ok', 'target': 'AI', 'line': 'DOMAIN-SUFFIX,openai.com,AI'},
            {'match': 'suffix', 'value': 'abema.tv', 'status': 'missing_group', 'group': 'JP'},
          ],
          'counts': {'add': 1, 'update': 0, 'unchanged': 0, 'skip': 1, 'remove': 0, 'remote_total': 4},
        },
      );
    await _pump(
      tester,
      LocalRulesSyncPage(rules: rules),
      meow: const MeowSettings(customRules: rules),
      availability: (target: _target, reason: null),
      panel: panel,
      // 测试字体每个字符一样宽（等于字号），英文的小标题比真机上宽得多：给宽一点
      size: const Size(520, 1600),
      textScale: 1,
      locale: en,
    );
    await tester.pumpAndSettle();
    for (final text in [
      'Sync to Panel',
      'Destination',
      'Current subscription “Pro”',
      'Template default.yaml',
      'This Sync',
      'Skipped',
      'After syncing, the panel holds 4 rules in this set (rules from other devices are kept).',
      'Groups Missing on the Panel',
      'Skip These Rules',
      'Use main group (Proxy)',
      'Rules (2)',
      '“JP” doesn’t exist on the panel. Skipped.',
      'Sync 1 to Panel',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  group('同步到主控', () {
    const rules = [
      MeowCustomRule(value: 'openai.com', action: _p, group: 'AI'),
      MeowCustomRule(value: 'a.example', match: MeowRuleMatch.domain),
      MeowCustomRule(value: 'abema.tv', action: _p, group: '日本专线'),
    ];
    const meow = MeowSettings(customRules: rules);
    final syncedA = const LocalRulesSyncState().marking(synced: ['domain:a.example'], rules: rules, scope: _target.scope);

    Map<String, dynamic> preview({bool main = false, bool templateOnly = false, bool alsoAffects = false}) => {
      'success': true,
      'subscription': templateOnly
          ? {'ok': false, 'name': '全部节点', 'reason': '这份订阅没有绑定套餐,规则只写进它用的模板'}
          : {'ok': true, 'name': 'Pro', 'reason': ''},
      'template': {'write': true, 'filename': 'default.yaml', 'reason': ''},
      if (templateOnly) 'template_only': true,
      if (alsoAffects)
        'also_affects': [
          {'sub_key': 'pkg:52', 'name': '本地规则联测'},
          {'sub_key': 'pkg:53', 'name': ''},
        ],
      'main_group': '节点选择',
      'groups': ['节点选择', 'AI'],
      'rules': [
        {'match': 'suffix', 'value': 'openai.com', 'status': 'ok', 'target': 'AI', 'line': 'DOMAIN-SUFFIX,openai.com,AI'},
        {'match': 'domain', 'value': 'a.example', 'status': 'ok', 'target': 'DIRECT', 'line': 'DOMAIN,a.example,DIRECT'},
        main
            ? {'match': 'suffix', 'value': 'abema.tv', 'status': 'ok', 'target': '节点选择', 'line': 'DOMAIN-SUFFIX,abema.tv,节点选择'}
            : {'match': 'suffix', 'value': 'abema.tv', 'status': 'missing_group', 'group': '日本专线'},
      ],
      'counts': {'add': main ? 2 : 1, 'update': 0, 'unchanged': 1, 'skip': main ? 0 : 1, 'remove': 0, 'remote_total': main ? 3 : 2},
    };

    testWidgets('本地规则页：能同步时带未同步条数，每条标已同步 / 未同步；都同步了换一句', (tester) async {
      await _pump(tester, const CustomRulesPage(), meow: meow, availability: (target: _target, reason: null), synced: syncedA);
      expect(find.text('同步到主控…'), findsOneWidget);
      expect(find.text('2 条未同步 · 写进「Pro 套餐」'), findsOneWidget);
      expect(find.text('仅此域名 · 已同步', findRichText: true), findsOneWidget);
      expect(find.text('含子域名 · 未同步', findRichText: true), findsNWidgets(2));

      final all = const LocalRulesSyncState().marking(synced: [for (final r in rules) customRuleId(r)], rules: rules, scope: _target.scope);
      await _pump(tester, const CustomRulesPage(), meow: meow, availability: (target: _target, reason: null), synced: all);
      expect(find.text('都已同步到「Pro 套餐」'), findsOneWidget);

      // 换了订阅（scope 不一样）：都变回未同步
      const other = LocalRulesTarget(base: 'https://panel.example', token: 't', subKey: 'pkg:9', scope: 'panel.example|pkg:9', name: '另一份');
      await _pump(tester, const CustomRulesPage(), meow: meow, availability: (target: other, reason: null), synced: all);
      expect(find.text('3 条未同步 · 写进「另一份」'), findsOneWidget);

      // 不能同步：写原因
      await _pump(
        tester,
        const CustomRulesPage(),
        meow: meow,
        availability: (target: null, reason: LocalRulesUnavailable.notOwnPanel),
        synced: all,
      );
      expect(find.text('当前在用的不是登录的这台主控的订阅'), findsOneWidget);
      expect(find.text('同步到主控…'), findsNothing);
    });

    testWidgets('先预览：写到哪里、这次同步几条、逐条结果；主控那份里没有的组可以改走主代理组（重新预览）；确认后写入并记下已同步', (tester) async {
      final panel = _Panel()
        ..reply = (path, payload) {
          final body = preview(main: payload['on_missing'] == 'main');
          if (path == localRulesSyncPath) {
            body['synced'] = [
              for (final r in body['rules'] as List)
                if (r['status'] == 'ok') {'match': r['match'], 'value': r['value']},
            ];
          }
          return (status: 200, body: body);
        };
      await _pump(tester, const CustomRulesPage(), meow: meow, availability: (target: _target, reason: null), panel: panel);
      await tester.tap(find.text('同步到主控…'));
      await tester.pumpAndSettle();
      expect(find.byType(LocalRulesSyncPage), findsOneWidget);

      // 预览请求：三条规则、on_missing = skip
      expect(panel.calls.single.$1, localRulesPreviewPath);
      expect(panel.calls.single.$2['sub_key'], 'pkg:27');
      expect(panel.calls.single.$2['on_missing'], 'skip');
      expect(panel.calls.single.$2['rules'], [
        {'match': 'suffix', 'value': 'openai.com', 'action': 'proxy', 'group': 'AI'},
        {'match': 'domain', 'value': 'a.example', 'action': 'direct'},
        {'match': 'suffix', 'value': 'abema.tv', 'action': 'proxy', 'group': '日本专线'},
      ]);
      expect(panel.calls.single.$2['remove'], isEmpty);

      expect(find.text('写到哪里'), findsOneWidget);
      expect(find.text('当前订阅「Pro」'), findsOneWidget);
      expect(find.text('模板 default.yaml'), findsOneWidget);
      expect(find.text('你是管理员，这份订阅关联了这个模板：用它的订阅都会带上这些规则'), findsOneWidget);
      expect(find.text('这次同步'), findsOneWidget);
      expect(find.text('同步后主控上这组规则共 2 条（别的设备传的保留）。'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('同步 1 条到主控'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('指定的组主控那份里没有'), findsOneWidget);
      expect(find.text('主控不会替你新建代理组。'), findsOneWidget);
      expect(find.text('规则（3）'), findsOneWidget);
      expect(find.text('DOMAIN-SUFFIX,openai.com,AI'), findsOneWidget);
      expect(find.text('主控那份里没有「日本专线」，跳过'), findsOneWidget);

      // 改走主代理组：重新预览
      await tester.ensureVisible(find.text('改走主代理组（节点选择）'));
      await tester.tap(find.text('改走主代理组（节点选择）'));
      await tester.pumpAndSettle();
      expect(panel.calls.length, 2);
      expect(panel.calls.last.$1, localRulesPreviewPath);
      expect(panel.calls.last.$2['on_missing'], 'main');
      await tester.scrollUntilVisible(find.text('同步 2 条到主控'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('DOMAIN-SUFFIX,abema.tv,节点选择'), findsOneWidget);
      expect(find.text('指定的组主控那份里没有'), findsOneWidget); // 选了「改走主代理组」之后这一组还在，能改回去

      // 确认：写入
      await tester.tap(find.text('同步 2 条到主控'));
      await tester.pumpAndSettle();
      expect(panel.calls.last.$1, localRulesSyncPath);
      expect(panel.calls.last.$2['on_missing'], 'main');
      expect(find.text('已同步到主控'), findsOneWidget);
      expect(find.text('新增 2 · 更新 0 · 同时写了模板 default.yaml'), findsOneWidget);
      final container = _container(tester, LocalRulesSyncPage);
      final state = container.read(localRulesSyncProvider).state;
      expect(state.scope, _target.scope);
      expect(state.unsyncedCount(rules, _target.scope), 0);

      // 完成：回到本地规则页，三条都标已同步；同步页的状态复位
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(find.byType(LocalRulesSyncPage), findsNothing);
      expect(find.text('都已同步到「Pro 套餐」'), findsOneWidget);
      expect(container.read(localRulesSyncProvider).phase, LocalRulesPhase.idle);
      expect(container.read(localRulesSyncProvider).onMissing, LocalRulesOnMissing.skip);

      // 改了去向：那一条变回未同步
      await tester.tap(find.text('a.example'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('拒绝')));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '保存'));
      await tester.pumpAndSettle();
      expect(find.text('1 条未同步 · 写进「Pro 套餐」'), findsOneWidget);
    });

    testWidgets('只写模板：订阅那一行是灰色的「不写」而不是出错，确认按钮可点', (tester) async {
      final panel = _Panel()..reply = (_, _) => (status: 200, body: preview(templateOnly: true));
      await _pump(tester, LocalRulesSyncPage(rules: rules), meow: meow, availability: (target: _target, reason: null), panel: panel);
      await tester.pumpAndSettle();
      expect(find.text('当前订阅「全部节点」'), findsOneWidget);
      expect(find.text('这份订阅没有绑定套餐,规则只写进它用的模板'), findsOneWidget);
      expect(find.byIcon(Icons.remove_circle_rounded), findsOneWidget);
      expect(find.byIcon(Icons.cancel_rounded), findsNothing);
      expect(find.text('规则只写进这个模板：用它的订阅都会带上这些规则'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('同步 1 条到主控'), 200, scrollable: find.byType(Scrollable).last);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, '同步 1 条到主控')).onPressed, isNotNull);
    });

    testWidgets('主控说这组规则还挂在别的订阅上：「写到哪里」多一行「同时影响」', (tester) async {
      final panel = _Panel()..reply = (_, _) => (status: 200, body: preview(alsoAffects: true));
      await _pump(tester, LocalRulesSyncPage(rules: rules), meow: meow, availability: (target: _target, reason: null), panel: panel);
      await tester.pumpAndSettle();
      expect(find.text('同时影响：本地规则联测、pkg:53'), findsOneWidget);
      expect(find.text('这组规则在主控上按账号存一份，这些订阅也挂着它，会一起更新'), findsOneWidget);
    });

    testWidgets('旧主控不带 also_affects：没有「同时影响」那一行', (tester) async {
      final panel = _Panel()..reply = (_, _) => (status: 200, body: preview());
      await _pump(tester, LocalRulesSyncPage(rules: rules), meow: meow, availability: (target: _target, reason: null), panel: panel);
      await tester.pumpAndSettle();
      expect(find.textContaining('同时影响'), findsNothing);
    });

    testWidgets('不能写 / 没有改动时确认按钮不可点；主控太旧、出错时写原因、可重试', (tester) async {
      final panel = _Panel()
        ..reply = (_, _) => (
          status: 200,
          body: {
            'success': true,
            'subscription': {'ok': false, 'name': '', 'reason': '这个账号没有开通套餐覆写'},
            'template': {'write': false, 'filename': '', 'reason': ''},
            'counts': {'add': 3},
          },
        );
      await _pump(tester, LocalRulesSyncPage(rules: rules), meow: meow, availability: (target: _target, reason: null), panel: panel);
      await tester.pumpAndSettle();
      expect(find.text('当前订阅「Pro 套餐」'), findsOneWidget); // 主控没给名字：用本机的订阅名
      expect(find.text('这个账号没有开通套餐覆写'), findsOneWidget);
      expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, '不能同步')).onPressed, isNull);

      panel.reply = (_, _) => (status: 404, body: null);
      await _pump(tester, LocalRulesSyncPage(rules: rules), meow: meow, availability: (target: _target, reason: null), panel: panel);
      await tester.pumpAndSettle();
      expect(find.text('这台主控还不支持同步本地规则，请先更新主控'), findsOneWidget);
      panel.reply = (_, _) => (status: 200, body: preview()..['counts'] = {'unchanged': 3, 'remote_total': 3});
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('没有要同步的改动'), 200, scrollable: find.byType(Scrollable).last);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, '没有要同步的改动')).onPressed, isNull);
    });

    testWidgets('删掉一条已同步的规则：问「也从主控删掉吗」，选是立刻发一次只带 remove 的同步；失败给提示', (tester) async {
      final panel = _Panel()..reply = (_, _) => (status: 200, body: {'success': true, 'synced': []});
      await _pump(tester, const CustomRulesPage(), meow: meow, availability: (target: _target, reason: null), synced: syncedA, panel: panel);
      // 第二条（a.example）是已同步的
      await tester.tap(find.byTooltip('删除').at(1));
      await tester.pumpAndSettle();
      expect(find.text('「a.example」已经同步到主控，也从主控删掉吗？'), findsOneWidget);
      expect(find.text('不删的话，订阅里仍会带着这条规则。'), findsOneWidget);
      // 本机已经删了、同步状态不留
      expect(_rules(tester, CustomRulesPage).map((r) => r.value), ['openai.com', 'abema.tv']);
      expect(_container(tester, CustomRulesPage).read(localRulesSyncProvider).state.entries, isEmpty);
      await tester.tap(find.text('从主控删掉'));
      await tester.pumpAndSettle();
      expect(panel.calls.single.$1, localRulesSyncPath);
      expect(panel.calls.single.$2['rules'], isEmpty);
      expect(panel.calls.single.$2['remove'], [
        {'match': 'domain', 'value': 'a.example'},
      ]);
      expect(find.byType(AlertDialog), findsNothing);

      // 只删本机：不发请求
      panel.calls.clear();
      await _pump(tester, const CustomRulesPage(), meow: meow, availability: (target: _target, reason: null), synced: syncedA, panel: panel);
      await tester.tap(find.byTooltip('删除').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('只删本机'));
      await tester.pumpAndSettle();
      expect(panel.calls, isEmpty);
      // 没同步过的那条：不问
      await tester.tap(find.byTooltip('删除').first);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);

      // 从编辑框里的「删除规则」删已同步的那条：同样问
      panel.calls.clear();
      await _pump(tester, const CustomRulesPage(), meow: meow, availability: (target: _target, reason: null), synced: syncedA, panel: panel);
      await tester.tap(find.text('a.example'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('删除规则'));
      await tester.tap(find.text('删除规则'));
      await tester.pumpAndSettle();
      expect(find.text('编辑规则'), findsNothing);
      expect(find.text('「a.example」已经同步到主控，也从主控删掉吗？'), findsOneWidget);
      expect(_rules(tester, CustomRulesPage).map((r) => r.value), ['openai.com', 'abema.tv']);
      await tester.tap(find.text('从主控删掉'));
      await tester.pumpAndSettle();
      expect(panel.calls.single.$2['remove'], [
        {'match': 'domain', 'value': 'a.example'},
      ]);

      // 主控那边没删成：给提示
      panel.reply = (_, _) => (status: 500, body: {'success': false, 'error': '写入失败'});
      await _pump(tester, const CustomRulesPage(), meow: meow, availability: (target: _target, reason: null), synced: syncedA, panel: panel);
      await tester.tap(find.byTooltip('删除').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('从主控删掉'));
      await tester.pumpAndSettle();
      expect(find.text('没能从主控删掉'), findsOneWidget);
      expect(find.text('写入失败'), findsOneWidget);
      await tester.tap(find.text('好'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  });
}
