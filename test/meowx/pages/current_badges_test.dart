import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/panel/account.dart';
import 'package:bett_box/meowx/pages/proxies/node_parts.dart';
import 'package:bett_box/meowx/state/mesh.dart';
import 'package:bett_box/providers/providers.dart';

/// 组卡「当前选中」后面的小标：当前节点（沿选中链解析到叶子）是经喵窝拨号的白名单节点时画喵窝小标（同 MeowX iOS 的组卡）。
Future<void> _pump(WidgetTester tester, {required String selected, String? nested}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        getSelectedProxyNameProvider('节点选择').overrideWith((ref) => selected),
        getSelectedProxyNameProvider(selected).overrideWith((ref) => nested),
        // 叶子不是组：没有选中项
        if (nested != null) getSelectedProxyNameProvider(nested).overrideWith((ref) => null),
        nodeMedalsProvider.overrideWithValue(const {}),
        nodeUnlocksProvider.overrideWithValue(const {}),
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
}
