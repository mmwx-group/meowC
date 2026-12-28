import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/meowx/pages/dashboard/home_proxy_row.dart';
import 'package:bett_box/meowx/state/meow_settings.dart';
import 'package:bett_box/meowx/state/status.dart';
import 'package:bett_box/meowx/state/ui_prefs.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/haptics.dart';

const _members = [
  Proxy(name: '香港', type: 'ss'),
  Proxy(name: '东京', type: 'ss'),
  Proxy(name: '洛杉矶 01 · 9929', type: 'ss'),
  Proxy(name: '嵌套组', type: 'Selector'),
];
const _main = Group(type: GroupType.Selector, name: '节点选择', all: _members);
const _media = Group(type: GroupType.Selector, name: '流媒体', all: _members);
const _global = Group(type: GroupType.Selector, name: 'GLOBAL', all: _members);
const _slider = ValueKey('home-node-slider');

class _ProfileId extends CurrentProfileId {
  @override
  String? build() => 'A';
  @override
  void onUpdate(String? value) {}
}

class _Settings extends MeowSetting {
  @override
  MeowSettings build() => const MeowSettings();
  @override
  void onUpdate(MeowSettings value) {}
}

Future<void> _pump(
  WidgetTester tester,
  List<(String, String)> picks, {
  List<Group> groups = const [_main, _media],
  bool global = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentProfileIdProvider.overrideWith(_ProfileId.new),
        isWideLayoutProvider.overrideWithValue(false),
        meowSettingProvider.overrideWith(_Settings.new),
        for (final name in ['节点选择', '流媒体', 'GLOBAL', '嵌套组', '香港', '东京', '洛杉矶 01 · 9929', '首尔'])
          getSelectedProxyNameProvider(name).overrideWith(
            (ref) => switch (name) {
              '节点选择' || '流媒体' || 'GLOBAL' => '香港',
              '嵌套组' => '首尔',
              _ => null,
            },
          ),
        for (final name in ['香港', '东京', '洛杉矶 01 · 9929', '首尔'])
          getDelayProvider(proxyName: name, testUrl: null).overrideWith((ref) => name == '香港' ? 38 : 158),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 260,
            height: 350,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  HomeProxyRow(
                    groups: groups,
                    global: global,
                    color: Colors.white,
                    onSelect: (g, p) => picks.add((g.name, p.name)),
                  ),
                  const SizedBox(height: 900),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MeowUiRuntime.current = const MeowUiPrefs();
  });

  test('固定组按订阅存储，旧设置缺省跟随首组', () {
    final prefs = MeowUiPrefs.fromJson({}).pinHomeGroup('A', '流媒体').pinHomeGroup('B', '节点选择');
    final restored = MeowUiPrefs.fromJson(prefs.toJson());
    expect(restored, prefs);
    expect(restored.pinHomeGroup('A', '').homePinnedGroups, {'B': '节点选择'});
    expect(restored.didSlideHomeNode, isFalse);
  });

  testWidgets('上下滑动在滚动页里逐格反馈，松手一次提交直接成员，嵌套显示叶子', (tester) async {
    final haptics = recordHaptics();
    final picks = <(String, String)>[];
    await _pump(tester, picks);
    await tester.pump(const Duration(seconds: 3));
    expect(haptics, isEmpty);
    expect(find.text('上下滑动'), findsNothing);
    expect(find.text('1 / 4'), findsOneWidget);
    final pad = find.byKey(_slider);
    final center = tester.getCenter(pad) + const Offset(28, 0);
    final finger = await tester.startGesture(center);
    await finger.moveBy(const Offset(0, -31));
    await tester.pump();
    expect(find.text('东京'), findsOneWidget);
    expect(find.text('2 / 4'), findsOneWidget);
    expect(picks, isEmpty);
    expect(haptics, [kSelection]);
    await finger.moveBy(const Offset(0, -60));
    await tester.pump();
    expect(picks, isEmpty);
    expect(haptics, [kSelection, kSelection, kSelection]);
    expect(find.text('首尔'), findsOneWidget);
    expect(find.text('4 / 4'), findsOneWidget);
    await finger.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(haptics.length, 3);
    await finger.up();
    await tester.pumpAndSettle();
    expect(picks, [('节点选择', '嵌套组')]);
    expect(haptics.last, kLight);
    expect(find.text('上下滑动'), findsNothing);
    expect(tester.getCenter(pad) + const Offset(28, 0), center);
  });

  testWidgets('延迟区也能起滑，取消和拖回原位都不提交，点箭头只前进一步', (tester) async {
    recordHaptics();
    final picks = <(String, String)>[];
    await _pump(tester, picks);
    final pad = tester.getCenter(find.byKey(_slider)) - const Offset(24, 0);
    final first = await tester.startGesture(pad);
    await first.moveBy(const Offset(0, -62));
    await tester.pump();
    expect(find.text('洛杉矶 01 · 9929'), findsOneWidget);
    await first.cancel();
    await tester.pumpAndSettle();
    expect(picks, isEmpty);
    final second = await tester.startGesture(pad);
    await second.moveBy(const Offset(0, -61));
    await second.moveBy(const Offset(0, 61));
    await second.up();
    await tester.pumpAndSettle();
    expect(picks, isEmpty);
    await tester.tapAt(pad + const Offset(54, 16));
    await tester.pumpAndSettle();
    expect(picks, [('节点选择', '东京')]);
    expect(find.text('上下滑动'), findsNothing);
    expect(find.text('1 / 4'), findsOneWidget);
  });

  testWidgets('刷新改变成员顺序时放弃拖动，只有一个成员时隐藏手柄', (tester) async {
    recordHaptics();
    final picks = <(String, String)>[];
    await _pump(tester, picks);
    final finger = await tester.startGesture(tester.getCenter(find.byKey(_slider)));
    await finger.moveBy(const Offset(0, -31));
    await tester.pump();
    expect(find.text('东京'), findsOneWidget);
    await _pump(
      tester,
      picks,
      groups: [
        _main.copyWith(all: _members.reversed.toList()),
        _media,
      ],
    );
    await finger.up();
    await tester.pumpAndSettle();
    expect(picks, isEmpty);
    expect(find.text('香港'), findsOneWidget);
    await _pump(
      tester,
      picks,
      groups: [
        _main.copyWith(all: [_members.first]),
        _media,
      ],
    );
    expect(find.byKey(_slider), findsNothing);
    expect(find.text('1 / 1'), findsNothing);
    expect(find.text('香港'), findsOneWidget);
  });

  testWidgets('点组名只固定显示，重建后记住，组缺失时回退，全局不覆盖规则偏好', (tester) async {
    recordHaptics();
    final picks = <(String, String)>[];
    await _pump(tester, picks);
    await tester.tap(find.text('节点选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, '流媒体'));
    await tester.pumpAndSettle();
    expect(picks, isEmpty);
    expect(find.text('流媒体'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    MeowUiRuntime.current = const MeowUiPrefs();
    await _pump(tester, picks);
    expect(find.text('流媒体'), findsOneWidget);
    await _pump(tester, picks, groups: const [_main]);
    expect(find.text('节点选择'), findsOneWidget);
    await _pump(tester, picks, groups: const [_main, _global, _media], global: true);
    expect(find.text('GLOBAL'), findsOneWidget);
    await _pump(tester, picks);
    expect(find.text('流媒体'), findsOneWidget);
    await tester.drag(find.byKey(_slider), const Offset(0, -31));
    await tester.pumpAndSettle();
    expect(picks, [('流媒体', '东京')]);
  });
}
