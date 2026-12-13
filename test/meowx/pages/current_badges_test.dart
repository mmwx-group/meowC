import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/panel/account.dart';
import 'package:bett_box/meowx/panel/realtime.dart';
import 'package:bett_box/meowx/pages/proxies/entry_badge.dart';
import 'package:bett_box/meowx/pages/proxies/node_info_badge.dart';
import 'package:bett_box/meowx/pages/proxies/node_parts.dart';
import 'package:bett_box/meowx/state/meow_settings.dart';
import 'package:bett_box/meowx/state/mesh.dart';
import 'package:bett_box/meowx/state/realtime_sync.dart';
import 'package:bett_box/meowx/theme/tokens.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';

class _Meow extends MeowSetting {
  _Meow(this.initial);
  final MeowSettings initial;

  @override
  MeowSettings build() => initial;

  @override
  void onUpdate(MeowSettings value) {}
}

/// 组卡「当前选中」后面的小标：当前节点（沿选中链解析到叶子）是经喵窝拨号的白名单节点时画喵窝小标（同 MeowX iOS 的组卡）；
/// 回程 / 解锁合成一颗信息按钮，受「节点小标」开关管。
Future<void> _pump(
  WidgetTester tester, {
  required String selected,
  String? nested,
  Map<String, NodeMedal> medals = const {},
  Map<String, NodeUnlocks> unlocks = const {},
  MeowSettings settings = const MeowSettings(),
  EntryOverride? entry,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());   // 换一份设置重摆：先拆掉上一个 ProviderScope
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        getSelectedProxyNameProvider('节点选择').overrideWith((ref) => selected),
        getSelectedProxyNameProvider(selected).overrideWith((ref) => nested),
        // 叶子不是组：没有选中项
        if (nested != null) getSelectedProxyNameProvider(nested).overrideWith((ref) => null),
        nodeMedalsProvider.overrideWithValue(medals),
        nodeUnlocksProvider.overrideWithValue(unlocks),
        meowSettingProvider.overrideWith(() => _Meow(settings)),
        // 主控给当前节点（叶子）指定的入口；别的名字没有
        nodeEntryOverrideProvider(nested ?? selected).overrideWith((ref) => entry),
      ],
      child: const MaterialApp(home: Scaffold(body: Center(child: CurrentBadges(groupName: '节点选择')))),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(() => meshRuntime.whitelistNodes.value = const ['华东 · 喵窝']);
  tearDown(() => meshRuntime.whitelistNodes.value = const []);

  testWidgets('组当前选中的是经喵窝的白名单节点：画喵窝小标（可点开看链路）', (tester) async {
    await _pump(tester, selected: '华东 · 喵窝');
    expect(find.byTooltip('经喵窝连接'), findsOneWidget);
  });

  testWidgets('选的是一个组、组里再选中白名单节点：沿选中链找到叶子', (tester) async {
    await _pump(tester, selected: '自动选择', nested: '华东 · 喵窝');
    expect(find.byTooltip('经喵窝连接'), findsOneWidget);
  });

  testWidgets('普通节点：没有小标、不占位', (tester) async {
    await _pump(tester, selected: '香港');
    expect(find.byTooltip('经喵窝连接'), findsNothing);
    expect(find.byType(Row), findsNothing);
  });

  testWidgets('回程 + 解锁合成一颗信息按钮（裸符号），点开的气泡里节点名只写一次', (tester) async {
    const medal = NodeMedal(name: '香港', medal: 'silver', routes: []);
    const unlocks = NodeUnlocks(name: '香港', entries: [
      UnlockEntry(service: 'netflix', status: 'yes', region: 'HK'),
      UnlockEntry(service: 'disney', status: 'no'),
    ]);
    await _pump(tester, selected: '香港', medals: const {'香港': medal}, unlocks: const {'香港': unlocks});
    expect(find.byType(NodeInfoBadge), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
    final icon = tester.widget<Icon>(find.byIcon(Icons.auto_awesome_rounded));
    expect(icon.color, tester.element(find.byType(NodeInfoBadge)).mm.good, reason: '银牌 + 部分解锁 = 绿');
    expect(tester.widget<NodeInfoBadge>(find.byType(NodeInfoBadge)).fill, isNull);

    await tester.tap(find.byType(NodeInfoBadge));
    await tester.pumpAndSettle();
    expect(find.text('香港'), findsOneWidget);
    expect(find.text('回程'), findsOneWidget);
    expect(find.text('解锁'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('「节点小标」关掉的不参与：只关解锁按回程取色，两个都关没有信息按钮；喵窝小标不受控', (tester) async {
    const medals = {'华东 · 喵窝': NodeMedal(name: '华东 · 喵窝', medal: 'silver', routes: [])};
    const unlocks = {
      '华东 · 喵窝': NodeUnlocks(name: '华东 · 喵窝', entries: [UnlockEntry(service: 'netflix', status: 'yes')]),
    };
    await _pump(tester, selected: '华东 · 喵窝', medals: medals, unlocks: unlocks);
    final mm = tester.element(find.byType(NodeInfoBadge)).mm;
    expect(tester.widget<Icon>(find.byIcon(Icons.auto_awesome_rounded)).color, mm.gold, reason: '全部解锁 = 金');

    await _pump(
      tester,
      selected: '华东 · 喵窝',
      medals: medals,
      unlocks: unlocks,
      settings: const MeowSettings(nodeBadgeUnlock: false),
    );
    expect(tester.widget<Icon>(find.byIcon(Icons.auto_awesome_rounded)).color, mm.silver, reason: '只剩银牌回程 = 灰');
    await tester.tap(find.byType(NodeInfoBadge));
    await tester.pumpAndSettle();
    expect(find.text('回程'), findsOneWidget);
    expect(find.text('解锁'), findsNothing);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();

    await _pump(
      tester,
      selected: '华东 · 喵窝',
      medals: medals,
      unlocks: unlocks,
      settings: const MeowSettings(nodeBadgeUnlock: false, nodeBadgeRoute: false),
    );
    expect(find.byType(NodeInfoBadge), findsNothing);
    expect(find.byTooltip('经喵窝连接'), findsOneWidget);
  });
  testWidgets('当前节点有主控指定的入口（转发链入口）：画入口小标，排在喵窝后面、信息按钮前面；「节点小标」关掉就不画', (tester) async {
    const entry = EntryOverride(server: 'hk.example', ips: ['203.0.113.1', '203.0.113.2']);
    const medals = {'华东 · 喵窝': NodeMedal(name: '华东 · 喵窝', medal: 'gold', routes: [])};
    await _pump(tester, selected: '华东 · 喵窝', medals: medals, entry: entry);
    expect(find.byType(EntryOverrideBadge), findsOneWidget);
    expect(find.byIcon(Icons.alt_route_rounded), findsOneWidget);
    final mesh = tester.getCenter(find.byTooltip('经喵窝连接')).dx;
    final fork = tester.getCenter(find.byIcon(Icons.alt_route_rounded)).dx;
    final info = tester.getCenter(find.byType(NodeInfoBadge)).dx;
    expect(mesh < fork && fork < info, isTrue, reason: '顺序同 iOS：喵窝 → 入口 → 信息按钮');

    await _pump(
      tester,
      selected: '华东 · 喵窝',
      medals: medals,
      entry: entry,
      settings: const MeowSettings(nodeBadgeEntry: false),
    );
    expect(find.byIcon(Icons.alt_route_rounded), findsNothing);
    expect(find.byType(NodeInfoBadge), findsOneWidget);

    // 只有入口、没有别的小标：照样画
    await _pump(tester, selected: '普通节点', entry: entry);
    expect(find.byIcon(Icons.alt_route_rounded), findsOneWidget);
  });
}
