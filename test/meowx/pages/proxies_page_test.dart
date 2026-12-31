import 'package:bett_box/meowx/app/window_controls.dart';
import 'package:bett_box/meowx/state/proxy_providers.dart';
import 'dart:async';

import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/meowx/app/meow_tab.dart';
import 'package:bett_box/meowx/pages/proxies/entry_badge.dart';
import 'package:bett_box/meowx/pages/proxies/group_widgets.dart';
import 'package:bett_box/meowx/pages/proxies/node_grid.dart';
import 'package:bett_box/meowx/pages/proxies/node_info_badge.dart';
import 'package:bett_box/meowx/pages/proxies/proxies_page.dart';
import 'package:bett_box/meowx/panel/account.dart';
import 'package:bett_box/meowx/panel/realtime.dart';
import 'package:bett_box/meowx/state/meow_settings.dart';
import 'package:bett_box/meowx/state/realtime_sync.dart';
import 'package:bett_box/meowx/state/status.dart';
import 'package:bett_box/meowx/theme/badges.dart';
import 'package:bett_box/meowx/theme/m3_kit.dart' show M3Card, M3IconTile;
import 'package:bett_box/meowx/theme/target_icon.dart';
import 'package:bett_box/meowx/theme/tokens.dart';
import 'package:bett_box/meowx/theme/widgets.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/haptics.dart';

// 各 Notifier 换成不碰 globalState / 核心的替身，页面本身的布局保持真实。

class _Meow extends MeowSetting {
  _Meow(this.initial);
  final MeowSettings initial;

  @override
  MeowSettings build() => initial;

  @override
  void onUpdate(MeowSettings value) {}
}

class _Groups extends Groups {
  _Groups(this.initial);
  final List<Group> initial;

  @override
  List<Group> build() => initial;

  @override
  void onUpdate(List<Group> value) {}
}

class _Style extends ProxiesStyleSetting {
  @override
  ProxiesStyle build() => const ProxiesStyle();

  @override
  void onUpdate(ProxiesStyle value) {}
}

class _PageLabel extends CurrentPageLabel {
  @override
  PageLabel build() => PageLabel.proxies;

  @override
  void onUpdate(PageLabel value) {}
}

const _url = 'https://test.example/204';
const _longName = '🇭🇰 香港 01 · IEPL 专线（名字很长很长很长的节点）';

const _nodes = [
  Proxy(name: _longName, type: 'Vless'),
  Proxy(name: '香港 02 · BGP', type: 'Trojan'),
  Proxy(name: '东京 01 · IIJ', type: 'Hysteria2'),
  Proxy(name: '大阪 02', type: 'Shadowsocks'),
  Proxy(name: '新加坡 01', type: 'Vmess'),
  Proxy(name: '台北 01 · HiNet', type: 'AnyTLS'),
  Proxy(name: '洛杉矶 01 · 9929', type: 'Miu'),
  Proxy(name: '圣何塞 02', type: 'Trojan'),
  Proxy(name: '首尔 01', type: 'Shadowsocks'),
  Proxy(name: '法兰克福 01', type: 'Mieru'),
  Proxy(name: '伦敦 01', type: 'Trojan'),
  Proxy(name: 'Premium-Node-Without-Region-12345', type: 'Vless'),
];

final _groups = [
  Group(
    name: '节点选择',
    type: GroupType.Selector,
    now: '自动选择',
    testUrl: _url,
    all: [const Proxy(name: '自动选择', type: 'URLTest'), ..._nodes.take(3), const Proxy(name: 'DIRECT', type: 'Direct')],
  ),
  Group(name: '自动选择', type: GroupType.URLTest, now: _longName, testUrl: _url, all: _nodes),
  Group(name: 'AI 服务（名字也很长的一个代理组）', type: GroupType.Fallback, now: '洛杉矶 01 · 9929', testUrl: _url, all: _nodes.sublist(4, 9)),
  Group(name: '负载均衡', type: GroupType.LoadBalance, now: '', testUrl: _url, all: _nodes.sublist(0, 4)),
];

const _delays = <String, int?>{
  _longName: 38,
  '香港 02 · BGP': 152,
  '东京 01 · IIJ': 61,
  '大阪 02': 12345,
  '新加坡 01': 0,   // 测试中
  '台北 01 · HiNet': null,   // 没测过
  '洛杉矶 01 · 9929': 148,
  '伦敦 01': -1,   // 超时
  '自动选择': 38,
};

NodeMedal _medal(String name, String medal) => NodeMedal(
  name: name,
  medal: medal,
  routes: const [ReturnRoute(carrier: 'telecom', region: '广东', routeType: 'CN2 GIA', gold: true)],
);

NodeUnlocks _unlock(String name, String status) =>
    NodeUnlocks(name: name, entries: [UnlockEntry(service: 'netflix', status: status, region: 'HK')]);

Profile _profile({String? current = '自动选择', Map<String, String> selected = const {'节点选择': '自动选择'}}) => Profile(
  id: 'p1',
  label: '测试订阅',
  autoUpdateDuration: const Duration(days: 1),
  currentGroupName: current,
  selectedMap: selected,
);

/// 测试中途要改的当前订阅（点节点 / 换组在真实界面里就是换一个 Profile 对象）。
final _liveProfile = StateProvider<Profile?>((ref) => null);

List<Override> _overrides({
  bool wide = false,
  bool twoPane = false,
  ProxyLayout layout = ProxyLayout.tabs,
  NodeCardSize size = NodeCardSize.standard,
  Profile? profile,
  bool live = false,
  List<Group>? groups,
}) {
  final gs = groups ?? _groups;
  return [
    isWideLayoutProvider.overrideWithValue(wide),
    isTwoPaneProvider.overrideWithValue(twoPane),
    if (live) ...[
      _liveProfile.overrideWith((ref) => profile),
      currentProfileProvider.overrideWith((ref) => ref.watch(_liveProfile)),
      // 真实实现经 appController 写进订阅；这里直接换当前订阅对象，效果相同
      rememberGroupProvider.overrideWith(
        (ref) => (name) => ref.read(_liveProfile.notifier).update((p) => p?.copyWith(currentGroupName: name)),
      ),
    ] else ...[
      currentProfileProvider.overrideWithValue(profile),
      rememberGroupProvider.overrideWithValue((_) {}),
    ],
    currentGroupsStateProvider.overrideWithValue(GroupsState(value: gs)),
    groupsProvider.overrideWith(() => _Groups(gs)),
    currentPageLabelProvider.overrideWith(_PageLabel.new),
    proxiesStyleSettingProvider.overrideWith(_Style.new),
    meowSettingProvider.overrideWith(() => _Meow(MeowSettings(proxyLayout: layout, nodeCardSize: size))),
    proxyMetaProvider.overrideWithValue(const {_longName: ProxyMeta(type: 'vless', reality: true, flow: 'xtls-rprx-vision')}),
    medalsProvider.overrideWith((ref) => {_longName: _medal(_longName, 'gold'), '东京 01 · IIJ': _medal('东京 01 · IIJ', 'silver')}),
    unlocksProvider.overrideWith((ref) => {_longName: _unlock(_longName, 'yes'), '香港 02 · BGP': _unlock('香港 02 · BGP', 'no')}),
    // 延迟按（成员, 测试地址）逐个给：真 provider 要读 globalState 里的测速表
    for (final name in {for (final g in gs) ...g.all.map((p) => p.name)})
      getDelayProvider(proxyName: name, testUrl: _url).overrideWith((ref) => _delays[name]),
  ];
}

/// 按给定窗口尺寸与文字缩放摆出来（溢出、intrinsic 断言都会作为异常让用例失败）。
Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  required List<Override> overrides,
  double textScale = 1.4,
  double bottomInset = 0,
  bool desktopWindow = false,
  TargetPlatform? platform,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // 组类型跟随设备语言：这些用例按中文系统写
  tester.platformDispatcher.localeTestValue = const Locale('zh', 'CN');
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: ThemeData(brightness: brightness, platform: platform),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            padding: EdgeInsets.only(bottom: bottomInset),
          ),
          child: desktopWindow
              ? DesktopWindowFrame(controls: const PreviewWindowControls(), child: child!)
              : child!,
        ),
        home: const Scaffold(body: ProxiesPage()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// 点一下测速 / 节点。测速与切节点本身要 appController 和核心，测试里都没有，点下去之后它们抛的错在这里接住：这几条只看震动。
Future<void> _tapAction(WidgetTester tester, Finder finder) async {
  await runZonedGuarded(() async {
    await tester.tap(finder);
    await tester.pump();
  }, (_, _) {});
}

/// 网格的列数是布局阶段按网格自己的宽度算的，从渲染对象上取。
int _gridColumns(WidgetTester tester) {
  final grid = tester.renderObject<RenderSliverGrid>(find.byType(SliverGrid).first);
  return (grid.gridDelegate.getLayout(grid.constraints) as SliverGridRegularTileLayout).crossAxisCount;
}

void main() {
  testWidgets('桌面标题栏：节点标题、视图、测速和窗口按钮同行', (tester) async {
    await _pump(
      tester,
      size: const Size(1100, 690),
      overrides: [
        ..._overrides(wide: true, twoPane: true, profile: _profile()),
        remoteProxyProvidersProvider.overrideWithValue([]),
      ],
      desktopWindow: true,
    );
    final layout = find.byTooltip('节点视图');
    final bounds = tester.getRect(find.byType(PreviewWindowControls));
    expect(tester.getCenter(layout).dy, closeTo(bounds.center.dy, 0.1));
    final title = find.text('节点');
    final testAll = find.byTooltip('全部测速');
    expect(tester.getCenter(title).dy, closeTo(bounds.center.dy, 0.1));
    expect(tester.getCenter(testAll).dy, closeTo(bounds.center.dy, 0.1));
    expect(tester.getTopRight(title).dx, lessThanOrEqualTo(tester.getTopLeft(layout).dx));
    expect(tester.getTopRight(layout).dx, lessThan(tester.getTopLeft(testAll).dx));
    expect(tester.getRect(layout).size, const Size.square(36));
    expect(tester.getRect(testAll).size, const Size.square(36));
    expect(bounds.left - tester.getTopRight(testAll).dx, closeTo(10, 0.1));
    expect(tester.getTopLeft(find.text('4 个代理组 · 13 个节点')).dy, greaterThanOrEqualTo(bounds.bottom));
    await tester.tap(layout);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('卡片尺寸'), findsOneWidget);
  });


  testWidgets('手机 · 单组布局：窄屏 1.4 倍字号不溢出；标题 / 组 chip / 摘要 / 节点清单', (tester) async {
    await _pump(
      tester,
      size: const Size(320, 1600),
      overrides: _overrides(profile: _profile()),
      bottomInset: 96,
    );

    expect(find.text('节点'), findsOneWidget);
    expect(find.text('4 个代理组 · 13 个节点'), findsOneWidget);   // 12 个节点 + DIRECT，嵌套的组不算
    // 顶部一张代理组选择卡片（2026-11-21 起代替一排组 chip，点了弹气泡选组），写的是订阅记下的组
    expect(find.byType(PageView), findsNothing);
    expect(find.byType(GroupChipBar), findsNothing);
    _expectSelectedGroup('自动选择');
    // 没有组摘要卡、没有「自动选择」开关（2026-11-17，同 iOS）；选择卡片右侧的测速钮带组延迟（没测过才是闪电）
    expect(find.byType(GroupSummary), findsNothing);
    expect(find.byType(Switch), findsNothing);
    expect(find.descendant(of: find.byType(GroupTestButton), matching: find.text('38')), findsOneWidget);
    // 节点格（一律网格，2026-11-18 起同 iOS）：国旗原样写在名字里；不画地区码标签
    expect(find.byType(RegionTag), findsNothing);
    expect(find.text(_longName), findsOneWidget);
    expect(find.text('Premium-Node-Without-Region-12345'), findsOneWidget);
    expect(find.text('vless · reality · vision'), findsOneWidget);
    expect(find.text('hy2'), findsOneWidget);
    // 延迟四态：有值 / 测试中 / 没测过 / 超时
    expect(find.text('38'), findsWidgets);   // 节点格 + 组测速钮
    expect(find.text('12345'), findsOneWidget);
    expect(find.text('…'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
    expect(find.text('超时'), findsOneWidget);
    // 回程 / 解锁合成一颗信息按钮（星芒）：有金牌 + 解锁的、只有解锁的、只有银牌的各一颗，其余节点没有、不留空壳
    expect(find.byType(NodeInfoBadge), findsNWidgets(3));
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNWidgets(3));
    expect(find.byIcon(Icons.star_rounded), findsNothing);
    expect(find.byIcon(Icons.lock_open_rounded), findsNothing);
    expect(find.byIcon(Icons.push_pin_rounded), findsNothing);
    // 网格；标题栏有「全部测速」（2026-11-18 加回来），底部留白只让悬浮底栏
    expect(find.byType(SliverGrid), findsOneWidget);
    expect(find.byTooltip('全部测速'), findsOneWidget);
    final gridPad = tester.widget<SliverPadding>(
      find.ancestor(of: find.byType(NodeSliverGrid), matching: find.byType(SliverPadding)).first,
    );
    expect(gridPad.padding, const EdgeInsets.fromLTRB(16, 0, 16, 12 + 96));
  });

  testWidgets('手机 · 单组布局：已固定的 url-test 组 / 大卡片单列 / 深色', (tester) async {
    await _pump(
      tester,
      size: const Size(360, 1600),
      overrides: _overrides(
        profile: _profile(selected: const {'节点选择': '自动选择', '自动选择': '东京 01 · IIJ'}),
        size: NodeCardSize.large,
      ),
      brightness: Brightness.dark,
    );

    expect(find.byIcon(Icons.push_pin_rounded), findsOneWidget);
    expect(_gridColumns(tester), 1);
  });

  testWidgets('紧凑档：手机上也有（三列，延迟在右下角，12-14 加回）；宽屏同样三档都有，也写协议副标题', (tester) async {
    await _pump(
      tester,
      size: const Size(360, 1600),
      overrides: [
        ..._overrides(profile: _profile(), size: NodeCardSize.compact),
        remoteProxyProvidersProvider.overrideWithValue([]),
      ],
      textScale: 1.4,
    );
    expect(_gridColumns(tester), 3);
    expect(tester.widget<NodeSliverGrid>(find.byType(NodeSliverGrid)).size, NodeCardSize.compact);
    expect(find.text('vless · reality · vision'), findsOneWidget);
    await tester.tap(find.byTooltip('节点视图'));
    await tester.pumpAndSettle();
    expect(find.text('卡片尺寸'), findsOneWidget);
    expect(find.text('紧凑'), findsOneWidget);
    expect(find.text('标准'), findsOneWidget);
    expect(find.text('大'), findsOneWidget);

    // 宽屏（有侧栏）：三档都在，紧凑照旧是紧凑；第二行也写副标题（没有小标的格子不空一行）
    await _pump(
      tester,
      size: const Size(600, 900),
      overrides: [
        ..._overrides(profile: _profile(), size: NodeCardSize.compact, wide: true),
        remoteProxyProvidersProvider.overrideWithValue([]),
      ],
      textScale: 1.4,
    );
    expect(tester.widget<NodeSliverGrid>(find.byType(NodeSliverGrid)).size, NodeCardSize.compact);
    expect(_gridColumns(tester), greaterThanOrEqualTo(3));
    expect(find.text('vless · reality · vision'), findsOneWidget);
    await tester.tap(find.byTooltip('节点视图'));
    await tester.pumpAndSettle();
    expect(find.text('紧凑'), findsOneWidget);

    // 字号不放大时格高也够：紧凑档的延迟只画数字，但点按范围有 20 高，比 12 号的节点名那一行高
    await _pump(
      tester,
      size: const Size(1100, 720),
      overrides: _overrides(profile: _profile(current: '自动选择'), size: NodeCardSize.compact, wide: true, twoPane: true),
      textScale: 1,
    );
    await tester.tap(_groupCard('自动选择'));
    await tester.pump();
    expect(find.descendant(of: find.byType(NodeSliverGrid), matching: find.text('152')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('延迟的位置：手机标准档在右下角（第一行只有节点名），大档与宽屏在右上角', (tester) async {
    // 延迟「152」是「香港 02 · BGP」的；副标题是 trojan
    Future<({Rect name, Rect sub, Rect ms})> rects() async => (
      name: tester.getRect(find.text('香港 02 · BGP')),
      sub: tester.getRect(find.text('trojan').first),
      ms: tester.getRect(find.text('152')),
    );

    await _pump(tester, size: const Size(360, 1600), overrides: _overrides(profile: _profile()), textScale: 1);
    var r = await rects();
    expect(r.ms.center.dy, greaterThan(r.name.bottom), reason: '手机标准档：延迟在第二行');
    expect((r.ms.center.dy - r.sub.center.dy).abs(), lessThan(3));
    expect(r.ms.left, greaterThan(r.sub.right));
    // 小标在延迟左边、同一行
    final info = tester.getRect(find.byType(NodeInfoBadge).at(1));   // 香港 02（只有解锁）
    expect((info.center.dy - r.ms.center.dy).abs(), lessThan(3));
    expect(info.right, lessThanOrEqualTo(r.ms.left));

    await _pump(
      tester,
      size: const Size(360, 1600),
      overrides: _overrides(profile: _profile(), size: NodeCardSize.large),
      textScale: 1,
    );
    r = await rects();
    expect((r.ms.center.dy - r.name.center.dy).abs(), lessThan(3), reason: '大档：延迟和节点名同一行');
    expect(r.ms.left, greaterThan(r.name.right - 1));
    expect(r.ms.bottom, lessThan(r.sub.center.dy));

    await _pump(
      tester,
      size: const Size(1100, 720),
      overrides: _overrides(profile: _profile(current: '自动选择'), wide: true, twoPane: true),
      textScale: 1,
    );
    await tester.tap(_groupCard('自动选择'));
    await tester.pump();
    final grid = find.byType(NodeSliverGrid);
    final name = tester.getRect(find.descendant(of: grid, matching: find.text('香港 02 · BGP')));
    final ms = tester.getRect(find.descendant(of: grid, matching: find.text('152')));
    expect((ms.center.dy - name.center.dy).abs(), lessThan(3), reason: '宽屏标准档：延迟在右上角');
  });

  testWidgets('所有格子一样高、两行的位置一样：有小标的和没有的节点名 / 副标题都对齐', (tester) async {
    await _pump(tester, size: const Size(360, 1600), overrides: _overrides(profile: _profile()), textScale: 1);
    // 同一行的两格：🇭🇰 香港 01（金牌 + 解锁）与 香港 02（解锁）；下一行 东京 01（银牌）与 大阪 02（什么都没有）
    final withBadge = tester.getRect(find.text('hy2'));       // 东京 01
    final without = tester.getRect(find.text('ss').first);    // 大阪 02
    expect(withBadge.center.dy, moreOrLessEquals(without.center.dy, epsilon: 0.5));
    expect(
      tester.getRect(find.text('东京 01 · IIJ')).center.dy,
      moreOrLessEquals(tester.getRect(find.text('大阪 02')).center.dy, epsilon: 0.5),
    );
  });

  testWidgets('信息按钮：点开同一个气泡，节点名只写一次，下面「回程」「解锁」两段；只有一种数据只有那一段', (tester) async {
    await _pump(tester, size: const Size(390, 844), overrides: _overrides(profile: _profile()), textScale: 1);
    expect(find.text(_longName), findsOneWidget);

    await tester.tap(find.byType(NodeInfoBadge).first);   // 🇭🇰 香港 01：金牌回程 + 解锁
    await tester.pumpAndSettle();
    final detail = find.byType(NodeInfoDetail);
    expect(detail, findsOneWidget);
    expect(find.descendant(of: detail, matching: find.text(_longName)), findsOneWidget);
    expect(find.descendant(of: detail, matching: find.text('回程')), findsOneWidget);
    expect(find.descendant(of: detail, matching: find.text('解锁')), findsOneWidget);
    expect(find.descendant(of: detail, matching: find.text('金牌')), findsOneWidget);
    expect(find.descendant(of: detail, matching: find.text('电信')), findsOneWidget);
    expect(find.descendant(of: detail, matching: find.textContaining('全部解锁')), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(detail, findsNothing);

    await tester.tap(find.byType(NodeInfoBadge).at(1));   // 香港 02：只有解锁
    await tester.pumpAndSettle();
    expect(find.descendant(of: detail, matching: find.text('香港 02 · BGP')), findsOneWidget);
    expect(find.descendant(of: detail, matching: find.text('回程')), findsNothing);
    expect(find.descendant(of: detail, matching: find.text('解锁')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('节点小标开关：节点视图里解锁 / 回程 / 转发链入口三个，缺省全开；关掉的不参与信息按钮，两个都关就没有按钮', (tester) async {
    await _pump(
      tester,
      size: const Size(390, 1600),
      overrides: [
        ..._overrides(profile: _profile()),
        remoteProxyProvidersProvider.overrideWithValue([]),
      ],
      textScale: 1,
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(ProxiesPage)));
    Color toneOf(int i) => tester
        .widget<Icon>(find.descendant(of: find.byType(NodeInfoBadge).at(i), matching: find.byIcon(Icons.auto_awesome_rounded)))
        .color!;
    final mm = tester.element(find.byType(NodeSliverGrid)).mm;
    expect(find.byType(NodeInfoBadge), findsNWidgets(3));
    expect(toneOf(0), mm.gold);     // 金牌回程 + 全部解锁
    expect(toneOf(1), mm.silver);   // 一个都没解锁
    expect(toneOf(2), mm.silver);   // 只有银牌回程

    await tester.tap(find.byTooltip('节点视图'));
    await tester.pumpAndSettle();
    expect(find.text('节点小标'), findsOneWidget);
    for (final label in ['解锁', '回程', '转发链入口']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.widgetList<Switch>(find.byType(Switch)).map((s) => s.value), [true, true, true]);

    // 关回程：只有银牌的那个节点没有按钮了；金牌 + 全部解锁的还是金（全部解锁）
    await tester.tap(find.text('回程'));
    await tester.pumpAndSettle();
    expect(container.read(meowSettingProvider).nodeBadgeRoute, isFalse);
    expect(find.byType(NodeInfoBadge), findsNWidgets(2));
    expect(toneOf(0), mm.gold);

    // 再关解锁：一个信息按钮都没有
    await tester.tap(find.text('解锁'));
    await tester.pumpAndSettle();
    expect(container.read(meowSettingProvider).nodeBadgeUnlock, isFalse);
    expect(find.byType(NodeInfoBadge), findsNothing);
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);

    await tester.tap(find.text('转发链入口'));
    await tester.pumpAndSettle();
    expect(container.read(meowSettingProvider).nodeBadgeEntry, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('转发链入口：节点格上单独一颗、带胶囊底，排在信息按钮左边；「节点小标」里关掉就不画', (tester) async {
    const entry = EntryOverride(server: 'hk.example', ips: ['203.0.113.1', '203.0.113.2']);
    await _pump(
      tester,
      size: const Size(390, 1600),
      overrides: [
        ..._overrides(profile: _profile()),
        nodeEntryOverrideProvider('香港 02 · BGP').overrideWith((ref) => entry),
      ],
      textScale: 1,
    );
    final grid = find.byType(NodeSliverGrid);
    final badge = find.descendant(of: grid, matching: find.byType(EntryOverrideBadge));
    expect(badge, findsOneWidget);
    expect(find.descendant(of: badge, matching: find.byIcon(Icons.alt_route_rounded)), findsOneWidget);
    // 胶囊底：底色同延迟胶囊（card2），22 高、左右各多 2
    final mm = tester.element(grid).mm;
    expect(tester.widget<EntryOverrideBadge>(badge).fill, mm.card2);
    final shell = find.descendant(of: badge, matching: find.byType(BadgeShell));
    expect(tester.getSize(shell), const Size(26, 22));
    // 和信息按钮各是一颗、同一行：香港 02 只有解锁，信息按钮是第二颗
    final info = tester.getRect(find.byType(NodeInfoBadge).at(1));
    final fork = tester.getRect(shell);
    expect(fork.center.dy, moreOrLessEquals(info.center.dy, epsilon: 0.5));
    expect(fork.right, lessThanOrEqualTo(info.left));

    ProviderScope.containerOf(tester.element(find.byType(ProxiesPage)))
        .read(meowSettingProvider.notifier)
        .updateState((s) => s.copyWith(nodeBadgeEntry: false));
    await tester.pump();
    expect(find.byType(EntryOverrideBadge), findsNothing);
    expect(find.byIcon(Icons.alt_route_rounded), findsNothing);
    expect(find.byType(NodeInfoBadge), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  test('组类型跟随设备语言：非中文系统写英文类型名', () {
    expect(groupTypeLabel('URLTest', zh: false), 'url-test');
    expect(groupTypeLabel('Selector', zh: false), 'select');
    expect(groupTypeLabel('URLTest', zh: true), '延迟最低');
    expect(groupTypeLabel('LoadBalance', zh: true), '负载均衡');
  });

  testWidgets('手机 · 单组布局：select 组没有「自动选择」开关，嵌套组 / 内置策略成员的副标题', (tester) async {
    await _pump(
      tester,
      size: const Size(412, 892),
      overrides: _overrides(profile: _profile(current: null)),
      textScale: 1,
    );

    // 没记过停在哪个组 → 第一个组
    _expectSelectedGroup('节点选择');
    expect(find.text('代理组 · 延迟最低'), findsOneWidget);   // 中文系统写中文类型名
    expect(find.text('直连'), findsOneWidget);
    expect(find.byIcon(Icons.layers_rounded), findsOneWidget);
  });

  testWidgets('手机 · 列表布局：组卡收起，点开后接「自动选择」行与节点网格', (tester) async {
    await _pump(
      tester,
      size: const Size(320, 1600),
      overrides: _overrides(profile: _profile(), layout: ProxyLayout.list),
      bottomInset: 96,
    );

    expect(find.byType(GroupCard), findsNWidgets(4));
    expect(find.byType(GroupChipBar), findsNothing);
    expect(find.byType(NodeSliverGrid), findsNothing);
    // 同 iOS：组名后面跟类型徽标（主题色），组名下面一行是当前选中的节点
    final ai = _groupCard('AI 服务（名字也很长的一个代理组）');
    final tag = find.descendant(of: ai, matching: find.byType(GroupTypeTag));
    expect(find.descendant(of: tag, matching: find.text('故障转移')), findsOneWidget);
    final cs = Theme.of(tester.element(tag)).colorScheme;
    expect(tester.widget<Text>(find.descendant(of: tag, matching: find.text('故障转移'))).style!.color, cs.primary);
    expect(find.descendant(of: ai, matching: find.textContaining('洛杉矶')), findsOneWidget);
    expect(find.text('负载均衡'), findsNWidgets(2));   // 组名 + 策略
    final urlTest = _groupCard('自动选择');

    // 展开动画从高度 0 开始（这一帧网格还不在屏上），播完才整段露出
    await tester.tap(urlTest);
    await tester.pumpAndSettle();
    expect(find.byType(NodeSliverGrid), findsOneWidget);
    expect(find.text('大阪 02'), findsOneWidget);

    // 收起：节点卡倒序淡出、容器收完之后才拆掉
    await tester.tap(urlTest);
    await tester.pump();
    expect(find.byType(NodeSliverGrid), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(NodeSliverGrid), findsNothing);
  });

  testWidgets('手机 · 列表布局：组卡头部的测速钮带组延迟（30 高、至少 44 宽），点箭头同样展开 / 收起', (tester) async {
    await _pump(
      tester,
      size: const Size(360, 1600),
      overrides: _overrides(profile: _profile(), layout: ProxyLayout.list),
    );
    final card = _groupCard('自动选择');
    final test = find.descendant(of: card, matching: find.byType(GroupTestButton));
    expect(test, findsOneWidget);
    expect(tester.getSize(test).height, 30);
    expect(tester.getSize(test).width, greaterThanOrEqualTo(44));
    // 延迟在测速钮上，组卡第二行不再重复
    expect(find.descendant(of: test, matching: find.text('38')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('38')), findsOneWidget);
    Finder chevron() => find.descendant(of: card, matching: find.byIcon(Icons.chevron_right_rounded));
    expect(chevron(), findsOneWidget);

    await tester.tap(chevron());
    await tester.pumpAndSettle();
    expect(find.byType(NodeSliverGrid), findsOneWidget);
    await tester.tap(chevron());
    await tester.pumpAndSettle();
    expect(find.byType(NodeSliverGrid), findsNothing);
  });

  testWidgets('手机 · 列表布局：展开上面的组，下面已展开的网格原样留着（不拆掉重建）', (tester) async {
    await _pump(
      tester,
      size: const Size(360, 2400),
      overrides: _overrides(profile: _profile(), layout: ProxyLayout.list),
      textScale: 1,
    );
    final lower = find.byWidgetPredicate((w) => w is NodeSliverGrid && w.group.type == GroupType.Fallback);

    await tester.tap(_groupCard('AI 服务（名字也很长的一个代理组）'));
    await tester.pumpAndSettle();
    final before = tester.element(lower);
    final cell = tester.element(find.text('洛杉矶 01 · 9929').last);

    // 在它上面插进一行「自动选择」和一份节点清单
    await tester.tap(_groupCard('自动选择'));
    await tester.pumpAndSettle();
    expect(find.byType(NodeSliverGrid), findsNWidgets(2));
    expect(identical(tester.element(lower), before), isTrue);
    expect(identical(tester.element(find.text('洛杉矶 01 · 9929').last), cell), isTrue);

    await tester.tap(_groupCard('自动选择'));
    await tester.pumpAndSettle();
    expect(find.byType(NodeSliverGrid), findsOneWidget);
    expect(identical(tester.element(lower), before), isTrue);
  });

  testWidgets('手机 · 单组布局：点选择卡片弹出气泡选组，节点换成该组并记下（窄屏 1.4 倍字号）', (tester) async {
    await _pump(
      tester,
      size: const Size(360, 800),
      overrides: _overrides(profile: _profile(), live: true),
      bottomInset: 96,
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(ProxiesPage)));
    expect(tester.widget<NodeSliverGrid>(find.byType(NodeSliverGrid)).group.name, '自动选择');

    const target = 'AI 服务（名字也很长的一个代理组）';
    await tester.tap(_groupSelector());
    await tester.pumpAndSettle();
    expect(find.text('选择代理组'), findsOneWidget);
    await tester.ensureVisible(find.text(target).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(target).last);
    await tester.pump();
    // 换组当帧旧清单就撤走，只有新的一份在淡入
    expect(find.byType(NodeSliverGrid), findsOneWidget);
    expect(tester.widget<NodeSliverGrid>(find.byType(NodeSliverGrid)).group.name, target);
    await tester.pumpAndSettle();
    expect(find.text('选择代理组'), findsNothing, reason: '选了就关气泡');
    _expectSelectedGroup(target);
    // 记在订阅上（重进节点页、重启后照它停）
    expect(container.read(currentProfileProvider)?.currentGroupName, target);
    expect(tester.takeException(), isNull);
  });

  testWidgets('换布局（单组 → 列表）两份页面交叉淡化，不是一帧硬换（以前真机上看着闪一下）', (tester) async {
    await _pump(tester, size: const Size(390, 844), textScale: 1, overrides: _overrides(profile: _profile()));
    final container = ProviderScope.containerOf(tester.element(find.byType(ProxiesPage)));
    container.read(meowSettingProvider.notifier).updateState((s) => s.copyWith(proxyLayout: ProxyLayout.list));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    // 淡化中途：新旧两份都在
    expect(find.byKey(const ValueKey(ProxyLayout.tabs)), findsOneWidget);
    expect(find.byKey(const ValueKey(ProxyLayout.list)), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey(ProxyLayout.tabs)), findsNothing);
    expect(find.byKey(const ValueKey(ProxyLayout.list)), findsOneWidget);
  });

  testWidgets('手机 · 单组布局：重进节点页停在记下的组；记下的组不在了 → 第一个组', (tester) async {
    await _pump(
      tester,
      size: const Size(360, 800),
      overrides: _overrides(profile: _profile(current: '负载均衡')),
      textScale: 1,
    );
    expect(tester.widget<NodeSliverGrid>(find.byType(NodeSliverGrid)).group.name, '负载均衡');
    _expectSelectedGroup('负载均衡');

    await _pump(
      tester,
      size: const Size(360, 800),
      overrides: _overrides(profile: _profile(current: '换订阅后没了的组')),
      textScale: 1,
    );
    expect(tester.widget<NodeSliverGrid>(find.byType(NodeSliverGrid)).group.name, '节点选择');
  });

  testWidgets('手机 · 单组布局：点节点（selectedMap 变）只更新节点，组选择卡片不重建', (tester) async {
    await _pump(
      tester,
      size: const Size(360, 1600),
      overrides: _overrides(profile: _profile(), live: true),
      textScale: 1,
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(ProxiesPage)));
    final card = tester.widget(_groupSelectorCard);
    expect(find.byIcon(Icons.push_pin_rounded), findsNothing);

    container.read(_liveProfile.notifier).state = _profile(selected: const {'节点选择': '自动选择', '自动选择': '东京 01 · IIJ'});
    await tester.pump();

    // 节点跟着变了（固定的节点画上图钉），组选择卡片还是原来那个 widget
    expect(find.byIcon(Icons.push_pin_rounded), findsOneWidget);
    expect(identical(tester.widget(_groupSelectorCard), card), isTrue);
  });

  testWidgets('节点网格的列数在布局阶段跟着宽度走：窗口变宽 / 只变高都不重建网格', (tester) async {
    await _pump(
      tester,
      size: const Size(360, 800),
      overrides: _overrides(profile: _profile()),
      textScale: 1,
    );
    final grid = tester.widget<NodeSliverGrid>(find.byType(NodeSliverGrid));
    expect(_gridColumns(tester), 2);

    tester.view.physicalSize = const Size(700, 800);
    await tester.pump();
    expect(_gridColumns(tester), 3);
    expect(identical(tester.widget<NodeSliverGrid>(find.byType(NodeSliverGrid)), grid), isTrue);

    tester.view.physicalSize = const Size(700, 500);   // 键盘弹出、拖窗口下边
    await tester.pump();
    expect(_gridColumns(tester), 3);
    expect(identical(tester.widget<NodeSliverGrid>(find.byType(NodeSliverGrid)), grid), isTrue);

    tester.view.physicalSize = const Size(360, 800);
    await tester.pump();
    expect(_gridColumns(tester), 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('宽屏两栏：左栏代理组 + 右栏当前组；默认第一个组，点左栏换组', (tester) async {
    for (final size in const [Size(1100, 720), Size(760, 600)]) {
      await _pump(
        tester,
        size: size,
        overrides: _overrides(profile: _profile(), wide: true, twoPane: true),
      );

      expect(find.byTooltip('全部测速'), findsOneWidget);
      expect(find.byType(GroupCard), findsNWidgets(4));
      expect(find.byType(GroupChipBar), findsNothing);
      expect(find.byType(GroupSummary), findsOneWidget);
      expect(find.text('手动选择 · 5'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);

      await tester.tap(_groupCard('自动选择'));
      await tester.pump();
      expect(find.text('延迟最低 · 12 · 自动'), findsOneWidget);
      expect(find.descendant(of: find.byType(GroupSummary), matching: find.text(_longName)), findsOneWidget);
      expect(find.descendant(of: find.byType(GroupSummary), matching: find.text('38 ms')), findsOneWidget);   // 在测速钮上
      expect(find.byType(Switch), findsNothing);   // 没有「自动选择」开关了
      expect(_gridColumns(tester), size.width > 1000 ? 4 : 2);
    }
  });

  testWidgets('Windows 双栏：图标不缩小，组名与类型同行，超时在第二行，摘要卡内测速靠右', (tester) async {
    final group = _groups.first.copyWith(
      icon: 'data:image/png;base64,'
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      now: '伦敦 01',
      all: _nodes,
    );
    await _pump(
      tester,
      size: const Size(1048, 720),
      overrides: _overrides(profile: _profile(selected: const {}), wide: true, twoPane: true, groups: [group]),
      platform: TargetPlatform.windows,
      desktopWindow: true,
      textScale: 1,
      brightness: Brightness.dark,
    );

    final card = _groupCard(group.name);
    final summary = find.byType(GroupSummary);
    Finder label(Finder parent, String text) => find.descendant(of: parent, matching: find.text(text));
    void checkIcons() {
      final tile = tester.getRect(find.descendant(of: card, matching: find.byType(M3IconTile)));
      expect(tile.size, const Size.square(40));
      expect(tile.center.dy, closeTo(tester.getCenter(card).dy, 1));
      final firstLine = tester.getRect(label(card, group.name));
      final secondLine = tester.getRect(label(card, '伦敦 01'));
      expect(firstLine.left, greaterThan(tile.right));
      expect(secondLine.left, closeTo(firstLine.left, 1));
      expect(tile.center.dy, greaterThan(firstLine.center.dy));
      expect(tile.center.dy, lessThan(secondLine.center.dy));
      for (final (parent, size) in [(card, 22.0), (summary, 24.0)]) {
        final icon = find.descendant(of: parent, matching: find.byType(CommonTargetIcon));
        expect(tester.getRect(icon).size, Size.square(size));
        expect(find.ancestor(of: icon, matching: find.byType(FittedBox)), findsNothing);
      }
    }

    checkIcons();
    expect(find.descendant(of: summary, matching: find.byType(M3Card)), findsOneWidget);
    final name = label(card, group.name);
    final node = label(card, '伦敦 01');
    expect(tester.renderObject<RenderParagraph>(name).didExceedMaxLines, isFalse);
    expect(tester.getCenter(label(card, '手动选择')).dy, closeTo(tester.getCenter(name).dy, 1));
    expect(tester.getCenter(label(card, '超时')).dy, closeTo(tester.getCenter(node).dy, 1));
    expect(tester.getTopLeft(node).dy, greaterThan(tester.getBottomLeft(name).dy));

    final button = find.descendant(of: summary, matching: find.byType(GroupTestButton));
    final center = tester.getCenter(button).dy;
    for (final text in ['节点选择', '手动选择 · 12', '当前', '伦敦 01', '超时']) {
      expect(tester.getCenter(label(summary, text)).dy, closeTo(center, 1));
    }
    expect(tester.getTopRight(button).dx, closeTo(tester.getTopRight(summary).dx - 12, 1));
    final firstNode = find.descendant(of: find.byType(NodeSliverGrid), matching: find.text(_longName));
    expect(tester.getBottomRight(summary).dy, lessThan(tester.getTopLeft(firstNode).dy));

    final wideWidth = tester.getSize(card).width;
    tester.view.physicalSize = const Size(760, 600);
    await tester.pump();
    checkIcons();
    expect(tester.getSize(card).width, lessThan(wideWidth));
    expect(tester.renderObject<RenderParagraph>(name).didExceedMaxLines, isFalse);
    expect(tester.getTopLeft(label(summary, '当前')).dy, greaterThan(tester.getBottomLeft(label(summary, group.name)).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Windows 双栏：滚动条单独占用栏间和页面右侧留白，滚动不遮挡卡片', (tester) async {
    final nodes = List.generate(60, (i) => Proxy(name: '节点 $i', type: 'Vless'));
    final groups = List.generate(20, (i) => _groups.first.copyWith(name: '策略组 $i', all: nodes, now: nodes.first.name));
    await _pump(
      tester,
      size: const Size(960, 600),
      overrides: _overrides(profile: _profile(selected: const {}), wide: true, twoPane: true, groups: groups),
      platform: TargetPlatform.windows,
      desktopWindow: true,
      textScale: 1,
    );
    final list = find.byType(ListView);
    final grid = find.byType(CustomScrollView);
    final card = _groupCard('策略组 2');
    final before = tester.getRect(card);
    final summary = tester.getRect(find.byType(GroupSummary));
    expect(summary.left, closeTo(tester.getTopRight(list).dx, 1));
    for (final (view, edge) in [(list, before.right), (grid, summary.right)]) {
      await tester.drag(view, const Offset(0, -100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final paint = find.descendant(
        of: view,
        matching: find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is ScrollbarPainter),
      );
      final bar = tester.widget<CustomPaint>(paint).foregroundPainter! as ScrollbarPainter;
      final bounds = tester.getRect(paint);
      final trackLeft = bounds.right - bar.thickness - 2 * bar.crossAxisMargin;
      expect(trackLeft, greaterThanOrEqualTo(edge - 0.01));
      expect(bar.hitTest(Offset(bounds.width - 7, 20)), isTrue);
    }
    final after = tester.getRect(card);
    expect(after.top, lessThan(before.top));
    expect(after.right, before.right);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Windows 双栏：窄窗放大字号，国旗和四字组名完整，五位延迟不会挤掉类型和自动状态', (tester) async {
    final group = _groups[1].copyWith(name: '🇭🇰 香港节点', now: '大阪 02');
    await _pump(
      tester,
      size: const Size(724, 600),
      overrides: _overrides(profile: _profile(selected: const {}), wide: true, twoPane: true, groups: [group]),
      platform: TargetPlatform.windows,
      desktopWindow: true,
      textScale: 1.4,
    );
    for (final parent in [_groupCard(group.name), find.byType(GroupSummary)]) {
      expect(find.descendant(of: parent, matching: find.text('🇭🇰')), findsOneWidget);
      final name = find.descendant(of: parent, matching: find.text('香港节点'));
      expect(tester.renderObject<RenderParagraph>(name).didExceedMaxLines, isFalse);
    }
    expect(find.text('延迟最低 · 12 · 自动'), findsOneWidget);
    expect(find.text('12345 ms'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Windows 双栏：放大文字时长名称可悬停查看，切组仍显示自动选择和延迟', (tester) async {
    await _pump(
      tester,
      size: const Size(760, 600),
      overrides: _overrides(profile: _profile(), wide: true, twoPane: true),
      platform: TargetPlatform.windows,
      desktopWindow: true,
    );
    final longGroup = _groups[2].name;
    final card = _groupCard(longGroup);
    expect(find.descendant(of: card, matching: find.byTooltip(longGroup)), findsOneWidget);
    final name = find.descendant(of: card, matching: find.text(longGroup));
    expect(tester.renderObject<RenderParagraph>(name).didExceedMaxLines, isTrue);
    await tester.tap(_groupCard('自动选择'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final summary = find.byType(GroupSummary);
    expect(find.descendant(of: summary, matching: find.byTooltip(_longName)), findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text('延迟最低 · 12 · 自动')), findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text('38 ms')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('平板和 Linux 双栏仍使用原组卡与两行摘要', (tester) async {
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.linux]) {
      await _pump(
        tester,
        size: const Size(1048, 720),
        overrides: _overrides(profile: _profile(), wide: true, twoPane: true),
        platform: platform,
        textScale: 1,
      );
      expect(tester.getSize(_groupCard('节点选择')).width, 250);
      final summary = find.byType(GroupSummary);
      final name = find.descendant(of: summary, matching: find.text('节点选择'));
      final current = find.descendant(of: summary, matching: find.text('当前'));
      expect(tester.getTopLeft(current).dy, greaterThan(tester.getBottomLeft(name).dy));
    }
  });

  testWidgets('有侧栏但不够两栏（平板竖屏）：用单列形态，留白走壳的约定', (tester) async {
    await _pump(
      tester,
      size: const Size(600, 900),
      overrides: _overrides(profile: _profile(), wide: true),
    );

    expect(_groupSelectorCard, findsOneWidget);
    expect(find.byTooltip('全部测速'), findsOneWidget);
    expect(_gridColumns(tester), 3);
  });

  testWidgets('空态：没有配置 → 点按去「我的」；有配置但没有代理组只给说明', (tester) async {
    await _pump(tester, size: const Size(360, 800), overrides: _overrides(groups: const []));

    expect(find.text('0 个代理组 · 0 个节点'), findsOneWidget);
    expect(find.text('还没有配置'), findsOneWidget);
    await tester.tap(find.text('去「我的」页导入订阅'));
    final container = ProviderScope.containerOf(tester.element(find.byType(ProxiesPage)));
    expect(container.read(meowTabProvider), MeowTab.me);

    await _pump(tester, size: const Size(360, 800), overrides: _overrides(profile: _profile(), groups: const []));
    expect(find.text('暂无代理组'), findsOneWidget);
  });

  group('震动', () {
    testWidgets('测速本组 / 点节点的延迟单测：点下去各轻震一下', (tester) async {
      final haptics = recordHaptics();
      await _pump(tester, size: const Size(360, 1600), overrides: _overrides(profile: _profile()), textScale: 1);
      expect(haptics, isEmpty);

      await _tapAction(tester, find.byTooltip('测速本组'));
      expect(haptics, [kLight]);
      await _tapAction(tester, find.text('152'));   // 香港 02 的延迟胶囊
      expect(haptics, [kLight, kLight]);
    });

    testWidgets('选节点：换了才震（select 组点已选中的不震）；url-test 组点了就是固定，震', (tester) async {
      final haptics = recordHaptics();
      await _pump(tester, size: const Size(360, 1600), overrides: _overrides(profile: _profile(current: '节点选择')), textScale: 1);

      Finder cell(String name) => find.descendant(of: find.byType(NodeSliverGrid), matching: find.text(name));
      await _tapAction(tester, cell('自动选择'));   // 已选中的
      expect(haptics, isEmpty);
      await _tapAction(tester, cell('香港 02 · BGP'));
      expect(haptics, [kSelection]);

      haptics.clear();
      await _pump(tester, size: const Size(360, 1600), overrides: _overrides(profile: _profile()), textScale: 1);
      await _tapAction(tester, cell('东京 01 · IIJ'));
      expect(haptics, [kSelection]);
    });
  });
}

/// 按组名找组卡（组卡第二行写当前节点，别的组选中「自动选择」时 widgetWithText 会多匹配）
Finder _groupCard(String name) => find.byWidgetPredicate((w) => w is GroupCard && w.group.name == name);

/// 单组布局顶部的代理组选择卡片（私有类，按类名找）
final _groupSelectorCard = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_GroupSelectorCard');

/// 选择卡片上可点的那张卡
Finder _groupSelector() => find.descendant(of: _groupSelectorCard, matching: find.byIcon(Icons.unfold_more_rounded));

/// 选择卡片写的是这个组
void _expectSelectedGroup(String name) {
  expect(_groupSelectorCard, findsOneWidget);
  // 组名是卡片上那行粗体大字（类型标签里可能也写着同样的字，如「负载均衡」）
  final title = find.descendant(
    of: _groupSelectorCard,
    matching: find.byWidgetPredicate((w) => w is Text && w.data == name && w.style?.fontWeight == FontWeight.w800),
  );
  expect(title, findsOneWidget);
}
