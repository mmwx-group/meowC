import 'package:bett_box/common/common.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/meowx/pages/me/account_card.dart';
import 'package:bett_box/meowx/pages/me/me_kit.dart';
import 'package:bett_box/meowx/pages/me/me_page.dart';
import 'package:bett_box/meowx/pages/me/platform_rows.dart';
import 'package:bett_box/meowx/pages/me/settings_rows.dart';
import 'package:bett_box/meowx/pages/me/subscriptions_card.dart';
import 'package:bett_box/meowx/pages/settings/akile_nodes_page.dart';
import 'package:bett_box/meowx/pages/settings/assist_page.dart';
import 'package:bett_box/meowx/pages/settings/overrides_pages.dart';
import 'package:bett_box/meowx/pages/settings/ggy_tokens_page.dart';
import 'package:bett_box/meowx/pages/settings/po0_servers_page.dart';
import 'package:bett_box/meowx/panel/akile.dart';
import 'package:bett_box/meowx/panel/avatar_cache.dart';
import 'package:bett_box/meowx/panel/ggy.dart';
import 'package:bett_box/meowx/panel/po0.dart';
import 'package:bett_box/meowx/pages/settings/sys_proxy_bypass_page.dart';
import 'package:bett_box/meowx/panel/account.dart';
import 'package:bett_box/meowx/state/connection.dart';
import 'package:bett_box/meowx/state/akile_reporter.dart';
import 'package:bett_box/meowx/state/ggy_reporter.dart';
import 'package:bett_box/meowx/state/po0_reporter.dart';
import 'package:bett_box/meowx/pages/settings/whitelist_widgets.dart';
import 'package:bett_box/meowx/state/meow_settings.dart';
import 'package:bett_box/meowx/state/status.dart';
import 'package:bett_box/meowx/theme/motion.dart';
import 'package:bett_box/meowx/theme/tokens.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:bett_box/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../support/haptics.dart';

// 各 Notifier 换成不碰 globalState 落盘 / 核心 / 网络的替身，页面本身的布局与交互保持真实。

class _Meow extends MeowSetting {
  _Meow(this.initial);
  final MeowSettings initial;

  @override
  MeowSettings build() => initial;

  @override
  void onUpdate(MeowSettings value) {}
}

class _App extends AppSetting {
  @override
  AppSettingProps build() => const AppSettingProps(autoRun: true);

  @override
  void onUpdate(AppSettingProps value) {}
}

class _Vpn extends VpnSetting {
  @override
  VpnProps build() => const VpnProps(networkSpeedNotification: true);

  @override
  void onUpdate(VpnProps value) {}
}

// 界面测试只需要接管状态，避免在 Windows 的测试进程中调用真实的服务和目录插件。
class _Takeover extends TakeoverController {
  @override
  TakeoverState build() => const TakeoverState();
}

class _Network extends NetworkSetting {
  @override
  NetworkProps build() => const NetworkProps();

  @override
  void onUpdate(NetworkProps value) {}
}

class _Theme extends ThemeSetting {
  @override
  ThemeProps build() => const ThemeProps();

  @override
  void onUpdate(ThemeProps value) {}
}

class _Patch extends PatchClashConfig {
  @override
  ClashConfig build() => const ClashConfig();

  @override
  void onUpdate(ClashConfig value) {}
}

class _HotKeys extends HotKeyActions {
  @override
  List<HotKeyAction> build() => const [
    HotKeyAction(action: HotAction.start, key: 0x00070016, modifiers: {KeyboardModifier.control, KeyboardModifier.alt}),
  ];

  @override
  void onUpdate(List<HotKeyAction> value) {}
}

class _LocalIp extends LocalIp {
  @override
  String? build() => '192.168.31.120';

  @override
  void onUpdate(String? value) {}
}

class _Profiles extends Profiles {
  _Profiles(this.initial);
  final List<Profile> initial;

  @override
  List<Profile> build() => initial;

  @override
  void onUpdate(List<Profile> value) {}
}

class _ProfileId extends CurrentProfileId {
  _ProfileId(this.initial);
  final String? initial;

  @override
  String? build() => initial;

  @override
  void onUpdate(String? value) {}
}

const _gb = 1024 * 1024 * 1024;

final _main = Profile(
  id: 'p1',
  label: '妙妙屋 · 主力订阅（名字特别长的那种套餐，用来挤一挤右边的徽标和菜单）',
  url: 'https://panel.example.com/sub/a',
  lastUpdateDate: DateTime.now().subtract(const Duration(hours: 3)),
  autoUpdateDuration: const Duration(days: 1),
  subscriptionInfo: const SubscriptionInfo(upload: _gb * 2, download: _gb * 126, total: _gb * 500, expire: 1798718400),
);

final _backup = Profile(
  id: 'p2',
  label: '备用订阅',
  url: 'https://other.example.com/sub/b',
  lastUpdateDate: DateTime.now(),
  autoUpdateDuration: const Duration(days: 1),
  subscriptionInfo: const SubscriptionInfo(upload: 0, download: _gb * 12, total: _gb * 100, expire: 1798718400),
);

final _direct = Profile(
  id: '00000000-0000-0000-0000-0000D1EC7000',
  label: '直连（不走代理）',
  lastUpdateDate: DateTime.now(),
  autoUpdateDuration: const Duration(days: 1),
);

const _account = MeowAccount(host: 'https://panel.example.com', token: 't', nickname: '一个昵称特别特别特别长的用户');

const _remote = [
  // 短链路径与本机的 p1 相同 → 已下载，不再重复列（名字不同也一样：按地址认，不看档名）
  RemoteSubscription(name: '主力订阅（主控上的名字）', filename: 'a.yaml', subscriptionPath: '/sub/a'),
  RemoteSubscription(name: '还没导入的订阅', filename: 'c.yaml', subscriptionPath: '/c', trafficUsed: _gb, trafficTotal: _gb * 50),
];

List<Override> _overrides({
  bool wide = false,
  bool twoPane = false,
  MeowSettings meow = const MeowSettings(),
  List<Profile> profiles = const [],
  String? current,
  List<RemoteSubscription> remote = const [],
}) => [
  isRunningProvider.overrideWithValue(false),
  isWideLayoutProvider.overrideWithValue(wide),
  isTwoPaneProvider.overrideWithValue(twoPane),
  declaredDnsModeProvider.overrideWithValue('fake-ip'),
  takeoverProvider.overrideWith(_Takeover.new),
  tunEnabledProvider.overrideWithValue(true),
  systemProxyEnabledProvider.overrideWithValue(false),
  tunHintProvider.overrideWithValue(('未安装 MeowX 服务 · 开启时安装', true)),
  meowSettingProvider.overrideWith(() => _Meow(meow)),
  appSettingProvider.overrideWith(_App.new),
  vpnSettingProvider.overrideWith(_Vpn.new),
  networkSettingProvider.overrideWith(_Network.new),
  themeSettingProvider.overrideWith(_Theme.new),
  patchClashConfigProvider.overrideWith(_Patch.new),
  hotKeyActionsProvider.overrideWith(_HotKeys.new),
  localIpProvider.overrideWith(_LocalIp.new),
  profilesProvider.overrideWith(() => _Profiles(profiles)),
  currentProfileIdProvider.overrideWith(() => _ProfileId(current)),
  remoteSubsProvider.overrideWith((ref) => AsyncValue.data(remote)),
];

/// 按给定窗口尺寸与文字缩放摆出来（溢出会作为异常让用例失败）。
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required Size size,
  required List<Override> overrides,
  double textScale = 1.4,
  double bottomInset = 0,
  bool disableAnimations = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // BaseNavigator.push 按视口宽度选转场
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
      overrides: overrides,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            padding: EdgeInsets.only(bottom: bottomInset),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pump();
}

const _phone = Size(412, 892);

/// 滚到入口行、点开它的设置页（整页推入），等转场播完。
Future<void> _openSheet(WidgetTester tester, String entry) async {
  final row = find.widgetWithText(MeRow, entry).first;
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(find.byType(MeSubPage), findsOneWidget);
}

ProviderContainer _container(WidgetTester tester, Type type) => ProviderScope.containerOf(tester.element(find.byType(type).first));

void main() {
  setUpAll(() {
    globalState.packageInfo = PackageInfo(appName: 'MeowX', packageName: 'com.miaomiaowux.app', version: '0.2.0', buildNumber: '1');
  });

  testWidgets('手机 · 未登录、没有订阅：窄屏 1.4 倍字号不溢出；账户 / 订阅 / 全部设置入口都在', (tester) async {
    await _pump(tester, const MePage(), size: const Size(320, 1700), overrides: _overrides(), bottomInset: 96);
    expect(find.text('未登录'), findsOneWidget);
    expect(find.text('账号登录'), findsOneWidget);
    expect(find.text('导入'), findsOneWidget);
    expect(find.textContaining('还没有订阅'), findsOneWidget);
    for (final label in ['代理与测速', '流量控制', '本地代理', '辅助功能', '记录日志', '外观', '高级', '关于']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // 同步间隔 / 主控通知挪进了「代理与测速」（同 iOS），没有单独的「订阅同步」入口
    expect(find.text('订阅同步'), findsNothing);
    expect(find.text('跟随订阅 · HTTPS 延迟'), findsOneWidget);
    expect(find.text('0.2.0 · 检查更新'), findsOneWidget);
    // 入口行末尾一个箭头；开关行没有
    expect(find.descendant(of: find.widgetWithText(MeRow, '流量控制'), matching: find.byIcon(Icons.chevron_right_rounded)), findsOneWidget);
    expect(find.descendant(of: find.byType(LogSwitchRow), matching: find.byIcon(Icons.chevron_right_rounded)), findsNothing);
  });

  testWidgets('手机 · 已登录：当前档展开显示用量；账户下的订阅单独一组、全部列出（同 iOS）', (tester) async {
    await _pump(
      tester,
      const MePage(),
      size: const Size(320, 1900),
      overrides: _overrides(
        meow: const MeowSettings(account: _account, po0Enabled: true),
        profiles: [_main, _backup, _direct],
        current: 'p1',
        remote: _remote,
      ),
      bottomInset: 96,
    );
    expect(find.text('一个昵称特别特别特别长的用户'), findsOneWidget);
    expect(find.text('实时同步已启用'), findsOneWidget);   // 不带主控域名（同 iOS）
    expect(find.text('退出登录'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == '当前订阅'), findsOneWidget);
    expect(find.textContaining('128.0 / 500 GB · 到期 2026-12-31'), findsOneWidget);
    expect(find.text('12.0 / 100 GB'), findsOneWidget);
    expect(find.text('内置 · 流量全部直连'), findsOneWidget);
    expect(find.text(_main.label!), findsOneWidget);
    expect(find.text('账户下的订阅'), findsOneWidget);
    expect(find.text('主力订阅（主控上的名字）'), findsOneWidget);   // 已下载的也列（点了直接切过去）
    expect(find.text('还没导入的订阅'), findsOneWidget);
    // 同步间隔挪进「代理与测速」，「我的」页上不再写；加白挪进「辅助功能」，入口行写开着哪几项
    expect(find.text('每天'), findsNothing);
    expect(find.text('po0 加白'), findsOneWidget);

    // 点别的档 = 设为当前
    await tester.tap(find.text('备用订阅'));
    await tester.pump();
    expect(_container(tester, MePage).read(currentProfileIdProvider), 'p2');
  });

  testWidgets('账户订阅认「已下载」按地址：开了订阅域名（主机名不同、短链路径相同）也认得出，点了直接切到那一档', (tester) async {
    final viaSubDomain = _main.copyWith(id: 'p3', label: '本机改过名的那份', url: 'https://sub.example.net/x/aaa?t=meowx');
    final sameName = _main.copyWith(id: 'p4', label: '同名套餐', url: 'https://panel.example.com/x/old');
    await _pump(
      tester,
      const MePage(),
      size: const Size(412, 1900),
      overrides: _overrides(
        meow: const MeowSettings(account: _account),
        profiles: [viaSubDomain, sameName, _direct],
        current: 'p4',
        remote: const [
          RemoteSubscription(name: '主力（订阅域名）', filename: 'a.yaml', subscriptionPath: 'x/aaa'),
          RemoteSubscription(name: '同名套餐', filename: 'n.yaml', subscriptionPath: '/x/new'),
        ],
      ),
      textScale: 1,
    );
    expect(find.text('主力（订阅域名）'), findsOneWidget);
    expect(find.text('同名套餐'), findsNWidgets(2));   // 本机一份 + 账户下一份（地址不同，是两份）
    // 主机名不同、短链路径相同：认出是本机的 p3，点了切过去（不重复下载）
    await tester.tap(find.text('主力（订阅域名）'));
    await tester.pump();
    expect(_container(tester, MePage).read(currentProfileIdProvider), 'p3');
  });

  testWidgets('订阅菜单「重命名」：只改本机档名（留空不动、不切档）；内置直连档没有这一项', (tester) async {
    await _pump(
      tester,
      const MePage(),
      size: const Size(412, 1900),
      overrides: _overrides(profiles: [_main, _backup, _direct], current: 'p1'),
      textScale: 1,
    );
    final container = _container(tester, MePage);
    String? label(String id) => container.read(profilesProvider).getProfile(id)?.label;
    final input = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    // 点了菜单项先亮选中块，menuAutoClose 之后才关菜单、回传
    Future<void> pick(String item) async {
      await tester.tap(find.text(item));
      await tester.pump(MeowMotion.menuAutoClose);
      await tester.pumpAndSettle();
    }
    Future<void> submit(String text) async {
      await tester.enterText(input, text);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
    }

    // 当前档：「⋯」→「重命名」，输入框带着原名；前后空格去掉
    await tester.tap(find.byTooltip('订阅管理'));
    await tester.pumpAndSettle();
    await pick('重命名');
    expect(tester.widget<TextField>(input).controller!.text, _main.label);
    await submit('  家里那份  ');
    expect(label('p1'), '家里那份');
    expect(find.text('家里那份'), findsOneWidget);

    // 留空 = 不改
    await tester.tap(find.byTooltip('订阅管理'));
    await tester.pumpAndSettle();
    await pick('重命名');
    await submit('   ');
    expect(label('p1'), '家里那份');

    // 其它档长按弹同一份菜单；改名不切档
    await tester.longPress(find.text('备用订阅'));
    await tester.pumpAndSettle();
    await pick('重命名');
    await submit('备用 · 公司');
    expect(label('p2'), '备用 · 公司');
    expect(container.read(currentProfileIdProvider), 'p1');

    // 内置直连档：菜单里没有「重命名」
    await tester.longPress(find.text(_direct.label!));
    await tester.pumpAndSettle();
    expect(find.text('查看配置'), findsOneWidget);
    expect(find.text('重命名'), findsNothing);
  });

  testWidgets('订阅菜单「刷新」：轻震一下；只打开菜单、选别的项不震', (tester) async {
    final haptics = recordHaptics();
    await _pump(
      tester,
      const MePage(),
      size: const Size(412, 1900),
      overrides: _overrides(profiles: [_main, _backup, _direct], current: 'p1'),
      textScale: 1,
    );
    Future<void> pick(String item) async {
      await tester.tap(find.byTooltip('订阅管理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pump(MeowMotion.menuAutoClose);
      await tester.pumpAndSettle();
    }

    await pick('重命名');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(haptics, isEmpty);
    // 刷新本身经 appController 拉订阅（测试里没有，报错显示在页面上），这里只看震动
    await pick('刷新');
    expect(haptics, [kLight]);
  });

  testWidgets('账户卡头像：主控上传的站内路径接上主控地址再去加载', (tester) async {
    // 先放进快取：没放的话会去碰 appPath，Linux 测试环境（CI）下 Bettbox 的 AppPath 取下载目录会抛错
    AvatarCache.shared.seed('https://panel.example.com/api/user/avatar/ab?v=2', Uint8List.fromList(List.filled(8, 0)));
    await _pump(
      tester,
      const MePage(),
      size: const Size(412, 1500),
      overrides: _overrides(meow: MeowSettings(account: _account.copyWith(avatarUrl: '/api/user/avatar/ab?v=2'))),
      textScale: 1,
    );
    // 头像经本地缓存加载（_CachedAvatar → AvatarCache），这里只看交给它的地址
    final urls = tester
        .widgetList(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_CachedAvatar'))
        .map((w) => (w as dynamic).url as String)
        .toList();
    expect(urls, ['https://panel.example.com/api/user/avatar/ab?v=2']);
  });

  testWidgets('手机 · 入口行整页推入设置页（M3 大标题）：页里的开关直接生效；返回回到「我的」', (tester) async {
    await _pump(tester, const MePage(), size: _phone, overrides: _overrides(), textScale: 1);
    await _openSheet(tester, '流量控制');
    expect(find.text('阻止 QUIC'), findsOneWidget);
    expect(find.text('代理推送服务'), findsOneWidget);
    expect(find.text('DNS 劫持'), findsOneWidget);
    expect(find.text('绕过代理'), findsOneWidget);
    expect(find.text('流量控制'), findsOneWidget);   // 页面大标题（「我的」页在后面、不在屏上）

    await tester.tap(find.text('阻止 QUIC'));
    await tester.pump();
    expect(_container(tester, MeSubPage).read(vpnSettingProvider).disableQuic, isTrue);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(MeSubPage), findsNothing);
    expect(find.text('代理推送服务'), findsNothing);
    expect(find.text('阻止 QUIC'), findsOneWidget);   // 回到「我的」：入口行的摘要跟着变
  });

  testWidgets('手机 ·「代理与测速」一页三张卡（同 iOS）：DNS / 测速一张、同步间隔一张、主控通知一张', (tester) async {
    await _pump(tester, const MePage(), size: _phone, overrides: _overrides(), textScale: 1);
    await _openSheet(tester, '代理与测速');
    final page = find.byType(MeSubPage);
    final cards = find.descendant(of: page, matching: find.byType(MeSection));
    expect(cards, findsNWidgets(3));
    Finder inCard(int i, String text) => find.descendant(of: cards.at(i), matching: find.text(text));
    expect(inCard(0, 'DNS 模式'), findsOneWidget);
    expect(inCard(0, '测速地址'), findsOneWidget);
    expect(inCard(1, '同步间隔'), findsOneWidget);   // 手机上不带「订阅」两字（宽屏没有页标题，才写全）
    expect(inCard(1, '每天'), findsOneWidget);
    expect(inCard(2, '主控通知'), findsOneWidget);

    await tester.tap(find.text('主控通知'));
    await tester.pump();
    expect(_container(tester, MeSubPage).read(meowSettingProvider).panelNotices, isFalse);
  });

  testWidgets('设置页里拨开关带出下一级（局域网地址）', (tester) async {
    await _pump(tester, const MePage(), size: const Size(320, 760), overrides: _overrides());
    await _openSheet(tester, '本地代理');
    expect(find.textContaining('192.168.31.120:7890'), findsNothing);
    await tester.tap(find.text('允许局域网'));
    await tester.pumpAndSettle();
    expect(find.textContaining('192.168.31.120:7890'), findsOneWidget);
  });

  testWidgets('设置页里进下一层（DNS 劫持）也整页推入；返回 / 系统返回键逐层退回', (tester) async {
    const meow = MeowSettings(dnsHijack: {'hijack.example.com': '1.2.3.4'});
    await _pump(tester, const MePage(), size: _phone, overrides: _overrides(meow: meow), textScale: 1);
    await _openSheet(tester, '流量控制');

    await tester.tap(find.text('DNS 劫持'));
    await tester.pumpAndSettle();
    expect(find.byType(DnsHijackPage), findsOneWidget);
    expect(find.text('hijack.example.com'), findsOneWidget);
    expect(find.byTooltip('添加'), findsOneWidget);   // 操作钮在顶栏右边

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(DnsHijackPage), findsNothing);
    expect(find.text('阻止 QUIC'), findsOneWidget);

    // 系统返回键：先退一层，再回到「我的」
    await tester.tap(find.text('DNS 劫持'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(DnsHijackPage), findsNothing);
    expect(find.byType(MeSubPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MeSubPage), findsNothing);
  });

  testWidgets('手机 · 「记录日志」直接是列表里的开关行：点了当场切换，不进二级页', (tester) async {
    await _pump(tester, const MePage(), size: const Size(412, 1500), overrides: _overrides(), textScale: 1);
    expect(find.text('开启后额外记录每条连接的分流与 DNS 详情'), findsOneWidget);
    // 开关只调内核日志等级（开 = debug、关 = warning），内核日志一直订阅着（openLogs 打开）
    bool shown() => tester.widget<Switch>(find.descendant(of: find.byType(LogSwitchRow), matching: find.byType(Switch))).value;
    final before = shown();
    await tester.tap(find.text('记录日志'));
    await tester.pumpAndSettle();
    expect(find.byType(MeSubPage), findsNothing);
    expect(shown(), !before);
    expect(_container(tester, MePage).read(patchClashConfigProvider).logLevel, before ? LogLevel.warning : LogLevel.debug);
    expect(_container(tester, MePage).read(appSettingProvider).openLogs, isTrue);
    await tester.tap(find.text('记录日志'));
    await tester.pumpAndSettle();
    expect(shown(), before);
  });

  testWidgets('宽屏三列：最小窗口 1.4 倍字号不溢出；设置分组直接铺开，「高级设置」在标题行', (tester) async {
    for (final size in const [Size(900 - 100, 600), Size(1100 - 236, 680), Size(1700, 900)]) {
      await _pump(
        tester,
        const MePage(),
        size: size,
        overrides: _overrides(
          wide: true,
          twoPane: true,
          meow: const MeowSettings(account: _account),
          profiles: [_main, _backup, _direct],
          current: 'p1',
          remote: _remote,
        ),
      );
      for (final label in ['高级设置', '代理与测速', '流量控制', '本地代理', '辅助功能 · 加白', '外观', '日志 · 关于']) {
        expect(find.text(label), findsOneWidget, reason: '$label @ $size');
      }
      for (final label in ['DNS 模式', '测速方式', '测速地址', '阻止 QUIC', '代理推送服务', 'DNS 劫持', '绕过代理', '端口', '允许局域网', '用户名', '密码', '订阅同步间隔', '主控通知', 'po0 加白', 'GGY 加白', 'AkileCDN 白名单', 'AkileCDN 节点', '主题', '记录日志', '版本', '检查更新', '开源许可']) {
        expect(find.text(label), findsOneWidget, reason: '$label @ $size');
      }
    }
  });

  testWidgets('宽屏三列高度均衡（#1772）：分组按原顺序接在账户 + 订阅下面 / 第 2 列 / 第 3 列，三列底边相差不到一个分组', (tester) async {
    await _pump(
      tester,
      const MePage(),
      size: const Size(1500, 1000),
      textScale: 1,
      overrides: _overrides(
        wide: true,
        twoPane: true,
        meow: const MeowSettings(account: _account),
        profiles: [_main, _backup, _direct],
        current: 'p1',
        remote: _remote,
      ),
    );
    final sections = find.byType(MeSection);
    final titles = [for (final e in sections.evaluate()) (e.widget as MeSection).title];
    expect(titles, containsAllInOrder(['代理与测速', '流量控制', '本地代理', '辅助功能 · 加白', '外观', '日志 · 关于']));

    // 各列底边：第 1 列从账户卡算起
    final lead = tester.getRect(find.byType(AccountCard));
    final bottoms = <double, double>{lead.left: tester.getRect(find.byType(SubscriptionsCard)).bottom};
    final rects = [for (var i = 0; i < titles.length; i++) tester.getRect(sections.at(i))];
    for (final r in rects) {
      bottoms[r.left] = bottoms[r.left] == null || r.bottom > bottoms[r.left]! ? r.bottom : bottoms[r.left]!;
    }
    expect(bottoms.length, 3, reason: '三列都有内容：$bottoms');
    final tallest = bottoms.values.reduce((a, b) => a > b ? a : b);
    final shortest = bottoms.values.reduce((a, b) => a < b ? a : b);
    // 分组按原顺序连续切三段：三列底边相差不到最高的那个分组（2026-11-21 起「外观」有主题预设，比别的分组高出很多，
    // 怎么切都差不到「最矮的分组」那么少；以前的 #1772 是第 3 列比另外两列高出一千多像素）
    final largestSection = rects.map((r) => r.height).reduce((a, b) => a > b ? a : b);
    expect(tallest - shortest, lessThan(largestSection), reason: '$bottoms');

    // 读的顺序不变：同一列里从上往下、换列往右
    for (var i = 1; i < rects.length; i++) {
      final (a, b) = (rects[i - 1], rects[i]);
      expect(b.left > a.left || (b.left == a.left && b.top > a.top), isTrue, reason: '${titles[i - 1]} → ${titles[i]}');
    }
  });

  testWidgets('Windows 直连绕过开关保留 Steam 偏好和手动系统例外', (tester) async {
    await _pump(
      tester,
      const SingleChildScrollView(child: TakeoverRows()),
      size: const Size(320, 1500),
      overrides: _overrides(),
    );
    final master = find.text('直连流量绕过内核');
    final steam = find.text('Steam 下载直连');
    expect(steam, findsNothing);
    if (!system.isWindows) {
      expect(master, findsNothing);
      return;
    }
    final c = _container(tester, TakeoverRows);
    final manual = c.read(networkSettingProvider).bypassDomain;
    await tester.tap(master);
    await tester.pump();
    expect(c.read(meowSettingProvider).directBypassKernel, isTrue);
    expect(steam, findsOneWidget);
    await tester.tap(steam);
    await tester.pump();
    expect(c.read(meowSettingProvider).steamDownloadBypass, isTrue);
    await tester.tap(master);
    await tester.pump();
    expect(steam, findsNothing);
    expect(c.read(meowSettingProvider).directBypassKernel, isFalse);
    expect(c.read(meowSettingProvider).steamDownloadBypass, isTrue);
    expect(c.read(networkSettingProvider).bypassDomain, manual);
    expect(tester.takeException(), isNull);
  });

  testWidgets('平台专属分组：窄列 1.4 倍字号不溢出；快捷键显示组合键 / 未设置', (tester) async {
    await _pump(
      tester,
      const SingleChildScrollView(
        child: MeDense(
          child: Column(
            children: [
              MeSection(title: '启动与窗口', note: '关闭按钮 = 收到托盘', accent: true, children: [StartupRows()]),
              MeSection(title: '接管方式', accent: true, children: [TakeoverRows()]),
              MeSection(title: '全局快捷键', accent: true, children: [HotkeyRows()]),
              MeSection(title: 'VPN 与系统', accent: true, children: [VpnSystemRows()]),
            ],
          ),
        ),
      ),
      size: const Size(230, 1400),
      overrides: _overrides(),
    );
    expect(find.text('未安装 MeowX 服务 · 开启时安装'), findsOneWidget);
    expect(find.text('CTRL + ALT + S'), findsOneWidget);
    expect(find.text('未设置'), findsNWidgets(HotAction.values.length - 1));

    await tester.tap(find.text('开机启动'));
    await tester.pump();
    expect(_container(tester, StartupRows).read(appSettingProvider).autoLaunch, isTrue);
    await tester.tap(find.text('网速通知'));
    await tester.pump();
    expect(_container(tester, StartupRows).read(vpnSettingProvider).networkSpeedNotification, isFalse);
  });

  testWidgets('通用分组的二级页排版（标准行）：窄屏 1.4 倍字号不溢出', (tester) async {
    await _pump(
      tester,
      MeSubPage.list(
        title: '全部设置项放一页',
        children: const [
          MeSection(children: [ProxyRows()]),
          MeSection(children: [TrafficRows(showProxyApps: true)]),
          MeSection(children: [LocalProxyRows()]),
          MeSection(children: [SyncIntervalRows()]),
          MeSection(children: [PanelNoticeRows()]),
          MeSection(children: [LogSwitchRow()]),
          MeSection(children: [AppearanceRows()]),
          MeSection(children: [AboutRows()]),
        ],
      ),
      size: const Size(320, 2400),
      overrides: _overrides(),
    );
    expect(find.textContaining('192.168.31.120:7890'), findsNothing);   // 没开局域网时只列本机地址
    expect(find.textContaining('127.0.0.1:7890'), findsOneWidget);
    expect(find.text('代理应用'), findsOneWidget);
    // 主控通知：缺省开，说明文字五端一致
    expect(find.text('主控更新了订阅、切换了节点入口时发一条系统通知。同一件事 5 分钟内只提醒一次。'), findsOneWidget);
    expect(_container(tester, PanelNoticeRows).read(meowSettingProvider).panelNotices, isTrue);
    await tester.tap(find.text('主控通知'));
    await tester.pump();
    expect(_container(tester, PanelNoticeRows).read(meowSettingProvider).panelNotices, isFalse);
  });

  testWidgets('绕过代理 / DNS 劫持 / 排除域名：列出条目，点 × 删除', (tester) async {
    const meow = MeowSettings(
      bypassDomains: ['a-very-long-subdomain.of.some.really-long-host-name.example.com', '+.example.org'],
      bypassCidrs: ['10.0.0.0/8'],
      dnsHijack: {'hijack.example.com': '1.2.3.4'},
    );
    await _pump(tester, const BypassPage(), size: const Size(320, 900), overrides: _overrides(meow: meow));
    expect(find.text('3 / 1000 · 命中的域名 / IP 直连，不经代理'), findsOneWidget);
    await tester.tap(find.byTooltip('删除').first);
    await tester.pump();
    final settings = _container(tester, BypassPage).read(meowSettingProvider);
    expect(settings.bypassDomains, ['+.example.org']);
    expect(settings.bypassCidrs, ['10.0.0.0/8']);

    await _pump(tester, const DnsHijackPage(), size: const Size(320, 900), overrides: _overrides(meow: meow));
    expect(find.text('hijack.example.com'), findsOneWidget);
    expect(find.text('1.2.3.4'), findsOneWidget);
    await tester.tap(find.byTooltip('删除'));
    await tester.pump();
    expect(_container(tester, DnsHijackPage).read(meowSettingProvider).dnsHijack, isEmpty);

    await _pump(tester, const SysProxyBypassPage(), size: const Size(320, 1600), overrides: _overrides());
    final before = _container(tester, SysProxyBypassPage).read(networkSettingProvider).bypassDomain;
    await tester.tap(find.byTooltip('删除').first);
    await tester.pump();
    expect(_container(tester, SysProxyBypassPage).read(networkSettingProvider).bypassDomain, before.sublist(1));
  });

  testWidgets('自定义 po0 服务器：入口行显示条数；列表只出现脱敏 token；添加时校验、去重；点 × 删除', (tester) async {
    const meow = MeowSettings(
      po0Enabled: true,
      po0Custom: [Po0CustomServer(address: 'fw.example.com:8443', token: 'pgnfw_abcd1234wxyz@2')],
    );
    await _pump(tester, const SingleChildScrollView(child: AssistRows()), size: const Size(320, 900), overrides: _overrides(meow: meow));
    expect(find.text('自定义 po0 服务器'), findsOneWidget);
    expect(find.text('1 条'), findsOneWidget);
    await tester.tap(find.text('自定义 po0 服务器'));
    await tester.pumpAndSettle();

    expect(find.byType(Po0ServersPage), findsOneWidget);
    expect(find.text('fw.example.com:8443'), findsOneWidget);
    expect(find.text('pgnfw_••••wxyz@2'), findsOneWidget);
    expect(find.textContaining('abcd1234wxyz'), findsNothing);

    // 添加：地址 / token 不合法 → 各自的提示，不保存
    await tester.tap(find.byTooltip('添加'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    expect(tester.widget<TextField>(fields.at(1)).obscureText, isTrue);
    await tester.enterText(fields.at(0), '1.2.3.4/api');
    await tester.enterText(fields.at(1), 'abc');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pump();
    expect(find.text(po0AddressPathMessage), findsOneWidget);
    expect(find.text(po0TokenInvalidMessage), findsOneWidget);

    // 与已有条目同一个上报地址 → 提示已添加
    await tester.enterText(fields.at(0), 'https://FW.example.com:08443/');
    await tester.enterText(fields.at(1), ' pgnfw_abcd1234wxyz@2 ');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pump();
    expect(find.text('这个地址与 token 已经添加过'), findsOneWidget);

    // 合法：存规范形式，列表里脱敏
    await tester.enterText(fields.at(0), '2001:DB8::1');
    await tester.enterText(fields.at(1), 'pgnfw_efgh5678ijkl');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(_container(tester, Po0ServersPage).read(meowSettingProvider).po0Custom.last,
        const Po0CustomServer(address: '[2001:db8::1]', token: 'pgnfw_efgh5678ijkl'));
    expect(find.text('[2001:db8::1]'), findsOneWidget);
    expect(find.text('pgnfw_••••ijkl'), findsOneWidget);
    expect(find.textContaining('efgh5678ijkl'), findsNothing);

    await tester.tap(find.byTooltip('删除').first);
    await tester.pump();
    expect(_container(tester, Po0ServersPage).read(meowSettingProvider).po0Custom.map((c) => c.address), ['[2001:db8::1]']);
  });

  testWidgets('po0 服务器页：主控登记的与自己添加的各带上次结果；备注当标题、可改；盾牌钮弹出槽位气泡', (tester) async {
    // 只用假 token
    const panelUrl = 'https://203.0.113.9/api/firewall/pgnfw_FAKEpanel0001111/add?slot=2';
    const custom = Po0CustomServer(address: '198.51.100.7:8443', token: 'pgnfw_FAKEcustom002222', note: '洛杉矶 po0');
    final customUrl = po0CustomTarget(custom)!.url;
    final now = DateTime.now();
    await _pump(
      tester,
      const Po0ServersPage(),
      size: const Size(360, 1400),
      overrides: [
        ..._overrides(meow: const MeowSettings(po0Enabled: true, po0Custom: [custom])),
        po0PanelServersProvider.overrideWith(
          (ref) => const [Po0Server(serverId: 1, name: 'AgentB-Exit', ip: '203.0.113.9', token: '', url: panelUrl, slot: 2)],
        ),
        po0ResultsProvider.overrideWith(
          (ref) => {
            panelUrl: Po0Result(
              kind: Po0ResultKind.success,
              date: now,
              enabled: true,
              limit: 5,
              currentIp: '1.2.3.4',
              entries: const [Po0WhitelistEntry(ip: '5.6.7.8'), Po0WhitelistEntry(ip: '1.2.3.0/24', slot: 2)],
              slot: 2,
            ),
            customUrl: Po0Result(kind: Po0ResultKind.slotConflict, message: po0SlotConflictMessage, date: now, slot: null),
          },
        ),
      ],
    );
    expect(find.text('主控登记的服务器'), findsOneWidget);
    expect(find.text('AgentB-Exit'), findsOneWidget);
    expect(find.text('203.0.113.9 · pgnfw_••••1111@2'), findsOneWidget);
    expect(find.text('已加白 · 2/5 · 刚刚'), findsOneWidget);
    expect(find.text('洛杉矶 po0'), findsOneWidget);
    expect(find.text('198.51.100.7:8443 · pgnfw_••••2222'), findsOneWidget);
    expect(find.textContaining('槽位冲突：本机 IP 已在这台 po0 的其它槽位'), findsWidgets);
    expect(find.textContaining('FAKEpanel'), findsNothing);
    expect(find.textContaining('FAKEcustom'), findsNothing);

    // 气泡：概况、名单、本机、槽位、空位、底部三行
    await tester.tap(find.byTooltip('查看槽位').first);
    await tester.pumpAndSettle();
    expect(find.byType(Po0SlotSheet), findsOneWidget);
    expect(find.text('防火墙已开启 · 名单 2/5'), findsOneWidget);
    expect(find.text('1.2.3.0/24'), findsOneWidget);
    expect(find.text('本机'), findsOneWidget);
    expect(find.text('槽位 2'), findsOneWidget);
    expect(find.text('空位'), findsNWidgets(3));
    expect(find.text('本机出口 1.2.3.4'), findsOneWidget);
    expect(find.text('本机使用槽位 2'), findsOneWidget);
    expect(find.text('上次上报 刚刚'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(Po0SlotSheet), findsNothing);

    // 没有 200 结果：气泡里只写那句结果与时间
    await tester.tap(find.byTooltip('查看槽位').last);
    await tester.pumpAndSettle();
    expect(find.text('洛杉矶 po0'), findsWidgets);
    expect(find.text('空位'), findsNothing);
    expect(find.text('上次上报 刚刚'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    // 点自己添加的那一行改备注（清空 = 回到地址当标题）
    await tester.tap(find.text('洛杉矶 po0'));
    await tester.pumpAndSettle();
    expect(find.text('修改 po0 服务器'), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)).last, '   ');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(
      _container(tester, Po0ServersPage).read(meowSettingProvider).po0Custom.single,
      const Po0CustomServer(address: '198.51.100.7:8443', token: 'pgnfw_FAKEcustom002222'),
    );
    expect(find.text('198.51.100.7:8443'), findsOneWidget);
    expect(find.text('pgnfw_••••2222'), findsOneWidget);
  });

  testWidgets('po0 服务器页：主控登记的一台可在本机修改（地址 / token / 槽位 / 启用），标「已修改」「已关闭」，可恢复主控配置', (tester) async {
    // 只用假 token
    const panelUrl = 'https://203.0.113.9/api/firewall/pgnfw_FAKEpanel0001111/add?slot=2';
    const server = Po0Server(
      serverId: 1,
      name: 'AgentB-Exit',
      ip: '203.0.113.9',
      token: 'pgnfw_FAKEpanel0001111',
      url: panelUrl,
      slot: 2,
      panelHost: 'panel.example.com',
    );
    await _pump(
      tester,
      const Po0ServersPage(),
      size: const Size(360, 1400),
      overrides: [
        ..._overrides(meow: const MeowSettings(po0Enabled: true)),
        po0PanelServersProvider.overrideWith((ref) => const [server]),
      ],
    );
    Map<String, Po0PanelOverride> saved() => _container(tester, Po0ServersPage).read(meowSettingProvider).po0PanelOverrides;
    final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    expect(find.text('已修改'), findsNothing);

    // 打开：各栏是当前值，下面写主控原值（token 脱敏），token 是密码框；没有覆盖时不给「恢复主控配置」
    await tester.tap(find.text('AgentB-Exit'));
    await tester.pumpAndSettle();
    expect(find.text('主控：203.0.113.9'), findsOneWidget);
    expect(find.text('主控：pgnfw_••••1111'), findsOneWidget);
    expect(find.text('主控：槽位 2'), findsOneWidget);
    expect(tester.widget<TextField>(fields.at(1)).obscureText, isTrue);
    expect(tester.widget<TextField>(fields.at(1)).controller!.text, 'pgnfw_FAKEpanel0001111');
    expect(tester.widget<TextField>(fields.at(2)).controller!.text, '2');
    expect(find.text('恢复主控配置'), findsNothing);

    // 校验不过：就地提示、不保存
    await tester.enterText(fields.at(0), '1.2.3.4/api');
    await tester.enterText(fields.at(1), 'pgnfw_abcd1234@1');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pump();
    expect(find.text(po0AddressPathMessage), findsOneWidget);
    expect(find.text(po0PanelTokenSlotMessage), findsOneWidget);
    expect(saved(), isEmpty);

    // 改地址、去掉槽位，token 与主控相同 → 只记地址与 slot:-1
    await tester.enterText(fields.at(0), 'https://198.51.100.9:08443/');
    await tester.enterText(fields.at(1), 'pgnfw_FAKEpanel0001111');
    await tester.enterText(fields.at(2), '');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(saved(), {'panel.example.com#1': const Po0PanelOverride(address: '198.51.100.9:8443', slot: -1)});
    expect(find.text('已修改'), findsOneWidget);
    expect(find.text('198.51.100.9:8443 · pgnfw_••••1111'), findsOneWidget);
    expect(find.textContaining('FAKEpanel'), findsNothing);

    // 关掉这一台：整行标「已关闭」、不显示结论与槽位按钮
    await tester.tap(find.text('AgentB-Exit'));
    await tester.pumpAndSettle();
    expect(find.text('恢复主控配置'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(saved()['panel.example.com#1'], const Po0PanelOverride(address: '198.51.100.9:8443', slot: -1, enabled: false));
    expect(find.text('已关闭'), findsOneWidget);
    expect(find.text('已关闭，不上报'), findsOneWidget);
    expect(find.byTooltip('查看槽位'), findsNothing);

    // 恢复主控配置：删掉这条覆盖
    await tester.tap(find.text('AgentB-Exit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复主控配置'));
    await tester.pumpAndSettle();
    expect(saved(), isEmpty);
    expect(find.text('已修改'), findsNothing);
    expect(find.text('已关闭'), findsNothing);
    expect(find.text('203.0.113.9 · pgnfw_••••1111@2'), findsOneWidget);
  });

  testWidgets('po0 服务器页：主控登记的一台在本机切到 v2，另一种的值留着；缺 serviceId / 缺地址的写出来；恢复主控配置', (tester) async {
    // 只用假 token
    const v1Url = 'https://203.0.113.9/api/firewall/pgnfw_FAKEpanel0001111/add';
    const a = Po0Server(
      serverId: 1,
      name: '华东',
      ip: '203.0.113.9',
      token: 'pgnfw_FAKEpanel0001111',
      url: v1Url,
      panelHost: 'panel.example.com',
    );
    // 主控选了 v2 却没有 serviceId 时不该下发，这里只验界面写得出来
    const b = Po0Server(
      serverId: 2,
      name: '华南',
      ip: '203.0.113.10',
      token: 'pgnfw_FAKEpanel0002222',
      url: v1Url,
      panelHost: 'panel.example.com',
      version: Po0Version.v2,
    );
    await _pump(
      tester,
      const Po0ServersPage(),
      size: const Size(360, 1400),
      overrides: [
        ..._overrides(meow: const MeowSettings(po0Enabled: true)),
        po0PanelServersProvider.overrideWith((ref) => const [a, b]),
      ],
    );
    Map<String, Po0PanelOverride> saved() => _container(tester, Po0ServersPage).read(meowSettingProvider).po0PanelOverrides;
    expect(find.text('缺 serviceId，不上报'), findsOneWidget);
    expect(find.byTooltip('查看槽位'), findsOneWidget);

    await tester.tap(find.text('华东'));
    await tester.pumpAndSettle();
    expect(find.text('接口版本（主控：v1）'), findsOneWidget);
    expect(find.textContaining('v2 经 Cloudflare 加白'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('po0-address')), '198.51.100.9');
    await tester.tap(find.text('v2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('v2 经 Cloudflare 加白'), findsOneWidget);
    expect(find.byKey(const ValueKey('po0-address')), findsNothing);
    expect(find.text('主控：没有'), findsOneWidget);

    // serviceId 必填
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pump();
    expect(find.text(po0ServiceIdEmptyMessage), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('po0-service-id')), '4321');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(saved(), {
      'panel.example.com#1': const Po0PanelOverride(address: '198.51.100.9', version: Po0Version.v2, serviceId: 4321),
    });
    expect(find.text('v2 · serviceId 4321 · pgnfw_••••1111'), findsOneWidget);
    expect(find.text('已修改'), findsOneWidget);

    // 再打开切回 v1：改过的地址还在
    await tester.tap(find.text('华东'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('v1'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const ValueKey('po0-address'))).controller!.text, '198.51.100.9');
    await tester.tap(find.text('恢复主控配置'));
    await tester.pumpAndSettle();
    expect(saved(), isEmpty);
    expect(find.text('203.0.113.9 · pgnfw_••••1111'), findsOneWidget);
  });

  for (final size in const [Size(320, 700), Size(412, 892), Size(1280, 800)]) {
    testWidgets('po0 编辑框：${size.width.toInt()} 宽下主控的与自己添加的都放得下，切到 v2 也不抛例外', (tester) async {
      await _pump(
        tester,
        const Po0ServersPage(),
        size: size,
        overrides: [
          ..._overrides(meow: const MeowSettings(po0Enabled: true, po0Custom: [Po0CustomServer(address: '1.2.3.4', token: 'pgnfw_FAKEcustom002222')])),
          po0PanelServersProvider.overrideWith(
            (ref) => const [
              Po0Server(serverId: 1, name: '华东', ip: '203.0.113.9', token: 'pgnfw_FAKEpanel0001111', url: 'https://203.0.113.9/api/firewall/pgnfw_FAKEpanel0001111/add'),
            ],
          ),
        ],
      );
      for (final row in ['华东', '1.2.3.4']) {
        await tester.tap(find.text(row));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(find.text('v2'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('po0-service-id')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.widgetWithText(TextButton, '取消'));
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('自定义 po0 服务器：粘整条 v2 链接自动填好并切到 v2；链接有问题就地提示；保存后可切回 v1；去重按上报地址', (tester) async {
    // 只用假 token
    const link = 'https://console.po0.io/modules/servers/penguin/api/firewall.php?slot=2&token=pgnfw_FAKElink00003333&serviceId=4321&action=add';
    await _pump(
      tester,
      const Po0ServersPage(),
      size: const Size(360, 1400),
      overrides: _overrides(meow: const MeowSettings(po0Enabled: true)),
    );
    List<Po0CustomServer> saved() => _container(tester, Po0ServersPage).read(meowSettingProvider).po0Custom;
    String text(String key) => tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

    await tester.tap(find.byTooltip('添加'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('po0-address')), link.replaceAll('serviceId=4321&', ''));
    await tester.pump();
    expect(find.text(po0LinkServiceIdMessage), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('po0-address')), '');
    await tester.enterText(find.byKey(const ValueKey('po0-address')), link);
    await tester.pumpAndSettle();
    expect(text('po0-service-id'), '4321');
    expect(text('po0-token'), 'pgnfw_FAKElink00003333@2');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();
    expect(saved(), [
      const Po0CustomServer(token: 'pgnfw_FAKElink00003333@2', version: Po0Version.v2, serviceId: 4321),
    ]);
    expect(find.text('v2 · serviceId 4321'), findsOneWidget);
    expect(find.text('pgnfw_••••3333@2'), findsOneWidget);
    expect(find.textContaining('FAKElink'), findsNothing);

    // 同一条再加一次：提示重复；同 token 不同 serviceId 可以
    await tester.tap(find.byTooltip('添加'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('po0-token')), link);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pump();
    expect(find.text('这个 serviceId 与 token 已经添加过'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('po0-service-id')), '5');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();
    expect(saved().length, 2);

    // 改第一条：切到 v1 填地址，serviceId 留着
    await tester.tap(find.text('v2 · serviceId 4321'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('v1'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('po0-address')), '1.2.3.4');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(saved().first, const Po0CustomServer(address: '1.2.3.4', token: 'pgnfw_FAKElink00003333@2', serviceId: 4321));
    expect(find.text('1.2.3.4'), findsOneWidget);
  });

  testWidgets('GGY 加白：开关在 po0 后面、说明收在 ⓘ 里；token 页只出现脱敏写法与上次结果；添加时解析整条链接、校验、去重；点 × 删除', (tester) async {
    // 只用假 token
    const a = 'ctecsfw_TESTtoken0000000000AAAA';
    const b = 'ctecsfw_TESTtoken0000000000BBBB';
    const meow = MeowSettings(ggyTokens: [a]);
    await _pump(
      tester,
      const SingleChildScrollView(child: AssistRows()),
      size: const Size(320, 1400),
      overrides: [
        ..._overrides(meow: meow),
        ggyResultsProvider.overrideWith(
          (ref) => {a: GgyResult(kind: GgyResultKind.tokenInvalid, reason: '白名单分享链接无效或已失效', at: DateTime(2026))},
        ),
      ],
    );
    // 行里只留开关与入口：说明不再写在开关下面（收在「辅助功能」组标题的 ⓘ 里）
    expect(find.text(ggyDescription), findsNothing);
    expect(tester.getTopLeft(find.text('GGY 加白')).dy, greaterThan(tester.getTopLeft(find.text('自定义 po0 服务器')).dy));
    expect(find.text('1 个'), findsOneWidget);
    await tester.tap(find.text('GGY 加白'));
    await tester.pump();
    expect(_container(tester, AssistRows).read(meowSettingProvider).ggyEnabled, isTrue);

    await tester.tap(find.text('GGY token'));
    await tester.pumpAndSettle();
    expect(find.byType(GgyTokensPage), findsOneWidget);
    expect(find.text('ctecsfw_••••AAAA'), findsOneWidget);
    expect(find.textContaining('token 无效或已失效 · '), findsOneWidget);
    expect(find.textContaining('重新生成分享链接'), findsOneWidget);
    expect(find.textContaining('TESTtoken'), findsNothing);

    // 添加：不合法 → 提示「token 格式不对」，不保存；输入框是密码样式
    await tester.tap(find.byTooltip('添加'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    final field = fields.first;
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    // 第二个是「备注（可选）」
    expect(tester.widget<TextField>(fields.at(1)).decoration!.labelText, '备注（可选）');
    await tester.enterText(field, 'abc');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pump();
    expect(find.text(ggyTokenInvalidMessage), findsOneWidget);

    // 同一个 token 的整条链接 → 已添加过
    await tester.enterText(field, ' ${ggyReportUrl(a)} ');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pump();
    expect(find.text(ggyTokenDuplicateMessage), findsOneWidget);

    // 合法的整条链接 + 备注：存取出来的 token，列表标题是备注、副标题脱敏、还没上报
    await tester.enterText(field, ggyReportUrl(b));
    await tester.enterText(fields.at(1), '  东京 ECS  ');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(_container(tester, GgyTokensPage).read(meowSettingProvider).ggyTokens, [a, b]);
    expect(_container(tester, GgyTokensPage).read(meowSettingProvider).ggyTokenNotes, {b: '东京 ECS'});
    expect(find.text('东京 ECS'), findsOneWidget);
    expect(find.text('ctecsfw_••••BBBB'), findsOneWidget);
    expect(find.text('还没上报'), findsOneWidget);
    expect(find.textContaining('TESTtoken'), findsNothing);

    // 点一行改备注：只改备注，token 列表不动
    await tester.tap(find.text('ctecsfw_••••AAAA'));
    await tester.pumpAndSettle();
    expect(find.text('编辑备注'), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '香港');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(_container(tester, GgyTokensPage).read(meowSettingProvider).ggyTokens, [a, b]);
    expect(_container(tester, GgyTokensPage).read(meowSettingProvider).ggyTokenNotes, {a: '香港', b: '东京 ECS'});
    expect(find.text('香港'), findsOneWidget);

    // 删 token 时备注一起删
    await tester.tap(find.byTooltip('删除').first);
    await tester.pump();
    expect(_container(tester, GgyTokensPage).read(meowSettingProvider).ggyTokens, [b]);
    expect(_container(tester, GgyTokensPage).read(meowSettingProvider).ggyTokenNotes, {b: '东京 ECS'});
  });

  testWidgets('辅助功能：手机入口点开设置卡片，「加白」组标题旁 ⓘ 弹出三项说明；行里只有开关与入口', (tester) async {
    await _pump(
      tester,
      const MePage(),
      size: _phone,
      overrides: _overrides(meow: const MeowSettings(ggyEnabled: true, akileEnabled: true, akileNodes: [MeowAkileNode(ruleId: 1)])),
      textScale: 1,
    );
    expect(find.text('GGY · AkileCDN 加白'), findsOneWidget);
    await _openSheet(tester, '辅助功能');
    expect(find.byType(AssistPage), findsOneWidget);
    final labels = ['po0 加白', '自定义 po0 服务器', 'GGY 加白', 'GGY token', akileTitle, akileNodesTitle];
    for (final (i, l) in labels.indexed) {
      expect(find.text(l), findsOneWidget, reason: l);
      if (i > 0) expect(tester.getTopLeft(find.text(l)).dy, greaterThan(tester.getTopLeft(find.text(labels[i - 1])).dy), reason: l);
    }
    expect(find.text('1 个'), findsOneWidget);
    expect(find.text(akileDescription), findsNothing);
    await tester.tap(find.byTooltip('说明'));
    await tester.pumpAndSettle();
    expect(find.text(whitelistInfo), findsOneWidget);
    expect(whitelistInfo, allOf(contains(po0Description), contains(ggyDescription), contains(akileDescription)));
    await tester.tap(find.text('好'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(akileTitle));
    await tester.pump();
    expect(_container(tester, AssistRows).read(meowSettingProvider).akileEnabled, isFalse);
  });

  testWidgets('AkileCDN 节点：没有 Key 时是密码框 + 保存（不合法提示、带前缀的也认）；有了只显示脱敏写法，可更换 / 删除', (tester) async {
    // 只用假 Key
    const key = 'ak_TESTkey0000000000AAAA';
    const key2 = 'ak_TESTkey0000000000BBBB';
    await _pump(tester, const AkileNodesPage(), size: const Size(320, 1200), overrides: _overrides());
    expect(find.text(akileKeyHint), findsOneWidget);
    expect(find.text(akileNeedKeyMessage), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, akileAddButton)).onPressed, isNull);
    expect(find.text(akileDisabledHint), findsOneWidget);
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await tester.enterText(field, 'sk_nope');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pump();
    expect(find.text(akileKeyInvalidMessage), findsOneWidget);
    await tester.enterText(field, '  X-API-Key: $key ');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(_container(tester, AkileNodesPage).read(meowSettingProvider).akileKey, key);
    expect(find.text('ak_••••AAAA'), findsOneWidget);
    expect(find.textContaining('TESTkey'), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, akileAddButton)).onPressed, isNotNull);

    await tester.tap(find.text('更换'));
    await tester.pumpAndSettle();
    final dialogField = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    expect(tester.widget<TextField>(dialogField).obscureText, isTrue);
    await tester.enterText(dialogField, 'Bearer $key2');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(_container(tester, AkileNodesPage).read(meowSettingProvider).akileKey, key2);
    expect(find.text('ak_••••BBBB'), findsOneWidget);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(_container(tester, AkileNodesPage).read(meowSettingProvider).akileKey, '');
    expect(find.text(akileKeyHint), findsOneWidget);
  });

  testWidgets('AkileCDN 节点：列表写规则 / 端口与上一次结果（成功绿、失败红、没报过灰）；点 × 删除', (tester) async {
    const key = 'ak_TESTkey0000000000AAAA';
    const meow = MeowSettings(
      akileEnabled: true,
      akileKey: key,
      akileNodes: [
        MeowAkileNode(name: '香港 01', port: 443, ruleId: 7, label: '香港入口'),
        MeowAkileNode(name: '日本 02', port: 8443, ruleId: 8),
        MeowAkileNode(name: '新加坡', port: 2053, ruleId: 9),
      ],
    );
    final at = DateTime(2026, 11, 8, 9, 5);
    await _pump(
      tester,
      const AkileNodesPage(),
      size: const Size(320, 1400),
      overrides: [
        ..._overrides(meow: meow),
        akileResultsProvider.overrideWith(
          (ref) => {
            7: AkileResult(kind: AkileResultKind.updated, ip: '203.0.113.10', previous: '198.51.100.1', at: at),
            8: AkileResult(kind: AkileResultKind.invalidKey, error: 'API Key 无效或已删除', at: at),
          },
        ),
      ],
    );
    expect(find.text('规则 #7 · 香港入口 · 端口 443'), findsOneWidget);
    expect(find.text('规则 #8 · 端口 8443'), findsOneWidget);
    final mm = tester.element(find.byType(AkileNodesPage)).mm;
    expect(tester.widget<Text>(find.text('已更新为 203.0.113.10 · 09:05')).style!.color, mm.good);
    expect(tester.widget<Text>(find.text('API Key 无效或已删除 · 09:05')).style!.color, mm.slow);
    expect(tester.widget<Text>(find.text(akileNeverReported)).style!.color, mm.t2);
    expect(find.text(akileDescription), findsOneWidget);
    await tester.tap(find.byTooltip('删除').at(1));
    await tester.pump();
    expect(_container(tester, AkileNodesPage).read(meowSettingProvider).akileNodes.map((n) => n.ruleId), [7, 9]);
  });

  testWidgets('从订阅添加节点：列出节点（名字 + 地址，可搜索）；一条规则直接加、多条弹选择、没有 / 出错 / 重复弹提示', (tester) async {
    const key = 'ak_TESTkey0000000000AAAA';
    const meow = MeowSettings(akileEnabled: true, akileKey: key, akileNodes: [MeowAkileNode(name: '旧的', port: 1, ruleId: 5)]);
    final queried = <(String, int)>[];
    final rulesByPort = <int, AkileRulesLookup>{
      443: const AkileRulesLookup(rules: [AkileRule(id: 7, summary: '香港入口', entryWhitelist: '198.51.100.1/32')]),
      8443: const AkileRulesLookup(
        rules: [AkileRule(id: 8, summary: '日本 A', nodeId: '3'), AkileRule(id: 10, summary: '日本 B', entryWhitelist: '1.2.3.4/32')],
      ),
      2053: const AkileRulesLookup(),
      2083: const AkileRulesLookup(error: 'API Key 无效或已删除'),
      2096: const AkileRulesLookup(rules: [AkileRule(id: 5)]),
    };
    await _pump(
      tester,
      const AkileNodesPage(),
      size: const Size(360, 1400),
      overrides: [
        ..._overrides(meow: meow),
        akileCandidatesProvider.overrideWithValue(const [
          AkileCandidate(name: '香港 01', type: 'vless', server: 'hk.example.com', port: 443),
          AkileCandidate(name: '日本 02', type: 'trojan', server: 'jp.example.com', port: 8443),
          AkileCandidate(name: '新加坡', type: 'ss', server: '2001:db8::1', port: 2053),
          AkileCandidate(name: '美国', type: 'ss', server: 'us.example.com', port: 2083),
          AkileCandidate(name: '重复', type: 'ss', server: 'dup.example.com', port: 2096),
        ]),
        akileRulesLookupProvider.overrideWithValue((k, port) async {
          queried.add((k, port));
          return rulesByPort[port]!;
        }),
      ],
    );
    Future<void> openPicker() async {
      await tester.tap(find.widgetWithText(FilledButton, akileAddButton));
      await tester.pumpAndSettle();
      expect(find.byType(AkileNodePickerPage), findsOneWidget);
    }

    await openPicker();
    expect(find.text('hk.example.com:443'), findsOneWidget);
    expect(find.text('[2001:db8::1]:2053'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'jp');
    await tester.pump();
    expect(find.text('香港 01'), findsNothing);
    expect(find.text('日本 02'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();

    // 0 条 / 出错 / 重复：弹提示，不加
    for (final (name, message) in [('新加坡', akileNoRulesMessage(2053)), ('美国', 'API Key 无效或已删除'), ('重复', akileDuplicateMessage)]) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget, reason: name);
      await tester.tap(find.text('好'));
      await tester.pumpAndSettle();
    }
    expect(_container(tester, AkileNodePickerPage).read(meowSettingProvider).akileNodes, hasLength(1));

    // 一条：直接加入，回到节点页
    await tester.tap(find.text('香港 01'));
    await tester.pumpAndSettle();
    expect(find.byType(AkileNodePickerPage), findsNothing);
    expect(
      _container(tester, AkileNodesPage).read(meowSettingProvider).akileNodes.last,
      const MeowAkileNode(name: '香港 01', port: 443, ruleId: 7, label: '香港入口'),
    );
    expect(find.text('规则 #7 · 香港入口 · 端口 443'), findsOneWidget);

    // 多条：弹选择，点一条
    await openPicker();
    await tester.tap(find.text('日本 02'));
    await tester.pumpAndSettle();
    expect(find.text(akilePickRuleTitle), findsOneWidget);
    expect(find.text('规则 #8 · 日本 A · 节点 3 · 当前白名单 未设置'), findsOneWidget);
    await tester.tap(find.text('规则 #10 · 日本 B · 当前白名单 1.2.3.4/32'));
    await tester.pumpAndSettle();
    expect(find.byType(AkileNodePickerPage), findsNothing);
    expect(_container(tester, AkileNodesPage).read(meowSettingProvider).akileNodes.map((n) => n.ruleId), [5, 7, 10]);
    expect(queried.every((q) => q.$1 == key), isTrue);
    expect(queried.map((q) => q.$2), [2053, 2083, 2096, 443, 8443]);
  });

  testWidgets('从订阅添加节点：当前订阅里没有可选的节点', (tester) async {
    await _pump(
      tester,
      const AkileNodePickerPage(),
      size: _phone,
      overrides: [
        ..._overrides(meow: const MeowSettings(akileKey: 'ak_TESTkey0000000000AAAA')),
        akileCandidatesProvider.overrideWithValue(const []),
      ],
    );
    expect(find.text(akileNoCandidatesMessage), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });
}
