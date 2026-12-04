import 'dart:async';

import 'package:bett_box/meowx/pages/proxies/entry_badge.dart';
import 'package:bett_box/meowx/panel/account.dart';
import 'package:bett_box/meowx/panel/entry_pick.dart';
import 'package:bett_box/meowx/panel/node_match.dart';
import 'package:bett_box/meowx/panel/realtime.dart';
import 'package:bett_box/meowx/state/entry_pick.dart';
import 'package:bett_box/meowx/state/realtime_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// 入口气泡（管理员自选转发链入口，MeowX 仓库 Design/entry-pick.md §3）：没有候选时与现在一样；有候选时是选择列表，
// 选了之后小标换图钉；回退提示。内核与主控都换成替身。

const _node = '🇭🇰 香港 IEPL 01';

EntryOverride _admin({String? pinned}) => EntryOverride(
  server: 'hk-entry.example.com',
  ips: const ['203.0.113.11'],
  chainId: 7,
  source: 'https://panel.example.com',
  active: true,
  ports: const [50520],
  names: const {'203.0.113.11': '香港入口 A'},
  group: '香港入口组',
  strategy: 'lowest_latency',
  candidates: const [
    EntryCandidate(ip: '203.0.113.11', name: '香港入口 A', healthy: true, exitMs: 38),
    EntryCandidate(ip: '203.0.113.12', name: '香港入口 B', healthy: true, exitMs: 52),
    EntryCandidate(ip: '198.51.100.7', name: '深圳入口 C', healthy: true, exitMs: 31),
    EntryCandidate(ip: '198.51.100.9', name: '广州入口 D', healthy: false),
  ],
  pinned: pinned == null ? null : EntryPin(ip: pinned, pinnedAt: 1),
);

final _entry = StateProvider<EntryOverride?>((ref) => null);

class _FakeActions implements EntryPickActions {
  _FakeActions(this.container);

  final ProviderContainer container;
  final calls = <String>[];
  int probes = 0;

  @override
  Ref get ref => throw UnimplementedError();

  @override
  Future<String?> pin(EntryOverride e, String ip) async {
    calls.add('pin ${e.chainId} $ip');
    container.read(_entry.notifier).state = _admin(pinned: ip);
    return null;
  }

  @override
  Future<void> unpin(EntryOverride e) async {
    calls.add('unpin ${e.chainId}');
    container.read(_entry.notifier).state = _admin();
  }

  @override
  Future<EntryProbe?> probe(EntryOverride e) async {
    probes++;
    // 内核顺带向主控拉到的到出口延迟：深圳 C 现在 29（记录里是 31）；香港 B 这次没拿到，用记录里的 52
    return const EntryProbe(
      local: {'203.0.113.11': 14, '203.0.113.12': null, '198.51.100.7': 9},
      exit: {'203.0.113.11': 38, '198.51.100.7': 29},
    );
  }
}

({ProviderContainer container, _FakeActions actions}) _setup(EntryOverride? initial) {
  late _FakeActions actions;
  final container = ProviderContainer(
    overrides: [
      nodeEntryOverrideProvider.overrideWith((ref, name) => ref.watch(_entry)),
      entryPickActionsProvider.overrideWith((ref) => actions),
    ],
  );
  actions = _FakeActions(container);
  container.read(_entry.notifier).state = initial;
  return (container: container, actions: actions);
}

Widget _app(ProviderContainer c, Widget child) => UncontrolledProviderScope(
  container: c,
  child: MaterialApp(home: Scaffold(body: Center(child: child))),
);

void main() {
  testWidgets('选择列表：跟随主控选中、候选行、主控在用、异常行、本机 + 到出口的延迟', (tester) async {
    final s = _setup(_admin());
    addTearDown(s.container.dispose);
    await tester.pumpWidget(_app(s.container, const SizedBox(width: 380, child: EntryPickPanel(nodeName: _node))));
    await tester.pumpAndSettle();
    expect(find.text(_node), findsOneWidget);
    expect(find.text('管理员'), findsOneWidget);
    expect(find.text('转发链入口 · 香港入口组 · 最低延迟优先'), findsOneWidget);
    expect(find.text('跟随主控'), findsOneWidget);
    expect(find.text('主控现在用：香港入口 A，换入口时自动跟上'), findsOneWidget);
    expect(find.text('主控在用'), findsOneWidget);
    expect(find.text('198.51.100.7'), findsOneWidget);
    // A：本机 14 + 到出口 38；B：本机超时；C：本机 9 + 主控刚拉到的 29；D：异常
    expect(find.text('52 ms'), findsOneWidget);
    expect(find.text('本机 14 + 到出口 38'), findsOneWidget);
    expect(find.text('本机超时 + 到出口 52'), findsOneWidget);
    expect(find.text('38 ms'), findsOneWidget);
    expect(find.text('本机 9 + 到出口 29'), findsOneWidget);
    expect(find.text('异常'), findsOneWidget);
    expect(find.text('主控判定不可用'), findsOneWidget);
    expect(find.text(entryPickFootnote(null)), findsOneWidget);
    expect(find.text('恢复跟随主控'), findsNothing);
    expect(s.actions.probes, 1);

    // 异常的那台点了没反应
    await tester.tap(find.text('广州入口 D'));
    await tester.pumpAndSettle();
    expect(s.actions.calls, isEmpty);

    // 选深圳 C：固定，说明换成固定时的文字，多一个「恢复跟随主控」
    await tester.tap(find.text('深圳入口 C'));
    await tester.pumpAndSettle();
    expect(s.actions.calls, ['pin 7 198.51.100.7']);
    expect(find.text(entryPickFootnote('深圳入口 C')), findsOneWidget);
    expect(find.text('恢复跟随主控'), findsOneWidget);
    expect(find.byIcon(Icons.push_pin_outlined), findsOneWidget);

    // 重测本机延迟
    await tester.tap(find.text('重测本机延迟'));
    await tester.pumpAndSettle();
    expect(s.actions.probes, 2);

    // 恢复跟随主控
    await tester.tap(find.text('恢复跟随主控'));
    await tester.pumpAndSettle();
    expect(s.actions.calls.last, 'unpin 7');
    expect(find.text('恢复跟随主控'), findsNothing);
    expect(find.text(entryPickFootnote(null)), findsOneWidget);
  });

  testWidgets('节点小标：普通用户是分叉图标、点开是原来的一行；固定之后换图钉；有候选时点开是选择列表', (tester) async {
    final plain = EntryOverride(server: 'hk', ips: const ['203.0.113.11', '203.0.113.12'], chainId: 7, active: true);
    final s = _setup(plain);
    addTearDown(s.container.dispose);
    await tester.pumpWidget(_app(s.container, const EntryOverrideBadge(_node)));
    expect(find.byIcon(Icons.alt_route_rounded), findsOneWidget);
    await tester.tap(find.byType(EntryOverrideBadge));
    await tester.pumpAndSettle();
    expect(find.text('主控指定入口 203.0.113.11, 203.0.113.12'), findsOneWidget);
    expect(find.text('跟随主控'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    s.container.read(_entry.notifier).state = _admin(pinned: '198.51.100.7');
    await tester.pump();
    expect(find.byIcon(Icons.push_pin_outlined), findsOneWidget);
    expect(find.byIcon(Icons.alt_route_rounded), findsNothing);
    expect(find.byTooltip('固定 深圳入口 C'), findsOneWidget);
    await tester.tap(find.byType(EntryOverrideBadge));
    await tester.pumpAndSettle();
    expect(find.text('跟随主控'), findsOneWidget);
    expect(find.text('恢复跟随主控'), findsOneWidget);

    s.container.read(_entry.notifier).state = null;
    await tester.pumpAndSettle();
    expect(find.byType(Icon).evaluate().where((e) => e.widget is Icon && (e.widget as Icon).icon == Icons.alt_route_rounded), isEmpty);
  });

  test('节点小标的显示条件：一个 IP 的普通链不显示；管理员（有候选）或固定了一个 IP 也显示', () {
    final keys = {_node: NodeMatchKey.of(type: 'vless', server: 'hk-entry.example.com', port: 50520)};
    EntryOverride? shown(List<EntryOverride> list) {
      final c = ProviderContainer(
        overrides: [
          localNodeKeysProvider.overrideWithValue(keys),
          entryOverridesProvider.overrideWith(() => _Entries(list)),
        ],
      );
      addTearDown(c.dispose);
      return c.read(nodeEntryOverrideProvider(_node));
    }

    final single = EntryOverride(server: 'hk-entry.example.com', ips: const ['203.0.113.11'], chainId: 7, active: true, ports: const [50520]);
    expect(shown([single]), isNull);
    expect(shown([_admin()]), isNotNull);
    expect(shown([_admin(pinned: '198.51.100.7')])?.pinned?.ip, '198.51.100.7');
  });

  testWidgets('回退提醒：内核事件 → 重取覆盖表、在前台时交给提示，带上这条链的节点名；正文与按钮', (tester) async {
    final messages = StreamController<Map<String, Object?>>();
    addTearDown(messages.close);
    final entries = _Entries([_admin()]);
    var foreground = true;
    final c = ProviderContainer(
      overrides: [
        localNodeKeysProvider.overrideWithValue({
          'other': NodeMatchKey.of(type: 'ss', server: 'other.example.com', port: 443),
          _node: NodeMatchKey.of(type: 'vless', server: 'hk-entry.example.com', port: 50520),
        }),
        entryOverridesProvider.overrideWith(() => entries),
      ],
    );
    addTearDown(c.dispose);
    final alertsProvider = Provider((ref) => EntryPinAlerts(ref, messages: messages.stream, foreground: () => foreground)..start());
    final shown = <(String, String?)>[];
    c.read(alertsProvider).presenter = (ev, node) => shown.add((ev.title, node));
    final data = {
      'kind': 'entry_pin_released',
      'base': 'https://panel.example.com',
      'chainId': 7,
      'ip': '198.51.100.7',
      'name': '深圳入口 C',
      'cause': 'unhealthy',
      'following': ['香港入口 A'],
      'at': DateTime(2026, 12, 4, 1, 42).millisecondsSinceEpoch,
    };
    messages.add({'type': 'meowPanelEvent', 'data': {'kind': 'entry', 'server': 'x'}}); // 入口切换的通知素材不归这里
    messages.add({'type': 'meowPanelEvent', 'data': data});
    await tester.pump(const Duration(milliseconds: 10));
    expect(shown, [('深圳入口 C 不可用', _node)]);
    expect(entries.refreshed, 1);
    foreground = false;
    messages.add({'type': 'meowPanelEvent', 'data': data});
    await tester.pump(const Duration(milliseconds: 10));
    expect(shown.length, 1, reason: '不在前台只记日志');

    // 提示的正文与按钮
    final ev = EntryPinReleased.fromCoreEvent(data)!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Column(
              children: [
                EntryPinReleasedBody(ev: ev),
                ...entryPinReleasedActions(ctx, _node),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('主控 01:42 判定它不通。这台设备已回到跟随主控，现在走香港入口 A。它恢复后不会自动再固定回去。'), findsOneWidget);
    expect(find.text('知道了'), findsOneWidget);
    expect(find.text('换一个入口'), findsOneWidget);
  });
}

class _Entries extends EntryOverridesController {
  _Entries(this.initial);

  final List<EntryOverride> initial;
  int refreshed = 0;

  @override
  List<EntryOverride> build() => initial;

  @override
  Future<void> refresh({bool force = false}) async {
    if (force) refreshed++;
  }
}
