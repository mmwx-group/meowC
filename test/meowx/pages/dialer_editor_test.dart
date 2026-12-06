import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/app/window_controls.dart';
import 'package:bett_box/meowx/config/dialer_chains.dart';
import 'package:bett_box/meowx/pages/proxies/dialer_editor.dart';
import '../config/dialer_chains_test.dart' show node, selector, target;

void main() {
  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.windows,
    TargetPlatform.linux,
  ]) {
    testWidgets('$platform 跨订阅选择节点和代理组、保存返回、取消链路', (tester) async {
      final desktop = platform != TargetPlatform.android;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = desktop
          ? const Size(1100, 820)
          : const Size(390, 805);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      bool editing = false, fromBadge = false;
      final overrides = <String, String>{}, selections = <String, String>{};
      final exit = target('local', '出口');
      final candidate = target('other', '香港前置'),
          remoteGroup = target('other', '自动入口', group: true);
      DialerCatalog catalog() => DialerCatalog([
        DialerProfile(
          'local',
          '日用订阅',
          {
            'proxies': [node('出口'), node('香港前置')],
          },
          overrides: {...overrides},
          selected: {...selections},
        ),
        DialerProfile('other', '备用订阅', {
          'proxies': [node('香港前置'), node('台湾前置')],
          'proxy-groups': [
            selector('自动入口', ['香港前置', '台湾前置']),
          ],
        }),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          builder: (context, child) => platform == TargetPlatform.windows
              ? DesktopWindowFrame(
                  controls: const PreviewWindowControls(),
                  child: child!,
                )
              : child!,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (ctx, update) {
                void edit(bool badge) => update(() {
                  editing = true;
                  fromBadge = badge;
                });
                return editing
                    ? DialerEditor(
                        profileId: 'local',
                        initialExit: fromBadge ? '出口' : null,
                        desktop: dialerDesktop(Theme.of(ctx).platform),
                        load: () async => catalog(),
                        close: () => update(() => editing = false),
                        save: (e, previous, value, changed) async {
                          expect(e, exit);
                          expect(overrides[e.key], previous);
                          if (value == null) {
                            overrides.remove(e.key);
                          } else {
                            overrides[e.key] = value;
                          }
                          selections.addAll(changed);
                        },
                      )
                    : Column(
                        children: [
                          TextButton(
                            onPressed: () => edit(false),
                            child: const Text('节点列表'),
                          ),
                          if (overrides.isNotEmpty)
                            TextButton(
                              onPressed: () => edit(true),
                              child: Text(
                                parseDialer(overrides.values.single)!.name,
                              ),
                            ),
                        ],
                      );
              },
            ),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f.last);
        await tester.tap(f.last);
        await tester.pumpAndSettle();
      }

      await tap(find.text('节点列表'));
      if (platform == TargetPlatform.windows) {
        final controls = tester.getRect(find.byType(PreviewWindowControls));
        for (final item in [find.text('链式代理'), find.byTooltip('返回节点列表')]) {
          expect(tester.getCenter(item).dy, closeTo(controls.center.dy, 0.1));
          expect(tester.getTopRight(item).dx, lessThan(controls.left));
        }
      }
      await tap(find.byKey(ValueKey('exit:${exit.key}')));
      await tap(find.byKey(const ValueKey('change-upstream')));
      expect(
        find.byKey(ValueKey('exit:${exit.key}')),
        desktop ? findsOneWidget : findsNothing,
      );
      if (desktop) {
        tester.view.physicalSize = const Size(455, 820);
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('exit:${exit.key}')), findsNothing);
        expect(find.byKey(ValueKey('front:${candidate.key}')), findsOneWidget);
        await tap(find.byTooltip('返回上一步'));
        expect(find.byKey(const ValueKey('change-upstream')), findsOneWidget);
        await tap(find.byKey(const ValueKey('change-upstream')));
        tester.view.physicalSize = const Size(1100, 820);
        await tester.pumpAndSettle();
      }
      await tap(find.byKey(ValueKey('front:${candidate.key}')));
      await tap(find.text('合并并保存'));
      expect(find.text('节点列表'), findsOneWidget);
      expect(overrides[exit.key], candidate.key);
      await tap(find.text('香港前置'));
      await tap(find.byKey(const ValueKey('change-upstream')));
      await tap(find.text('代理组').first);
      await tap(find.byKey(ValueKey('front:${remoteGroup.key}')));
      await tap(find.text('当前组成员'));
      await tap(find.text('台湾前置'));
      await tap(find.text('合并并保存'));
      expect(find.text('节点列表'), findsOneWidget);
      expect(overrides[exit.key], remoteGroup.key);
      expect(
        selections[remoteGroup.alias('local')],
        target('other', '台湾前置').alias('local'),
      );
      await tap(find.text('自动入口'));
      await tap(find.text('取消链式代理'));
      await tap(find.text('保存'));
      expect(find.text('节点列表'), findsOneWidget);
      expect(overrides, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
