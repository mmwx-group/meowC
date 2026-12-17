import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/meowx/state/launch_latency.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _a = Proxy(name: '香港 01', type: 'Vless');
const _b = Proxy(name: '东京 01', type: 'Hysteria2');
const _c = Proxy(name: '新加坡 01', type: 'Trojan');

const _before = [
  Group(name: '节点选择', type: GroupType.Selector, all: [Proxy(name: '自动选择', type: 'URLTest'), _a, _b]),
  Group(name: '自动选择', type: GroupType.URLTest, all: [_a, _b]),
];
const _after = [
  Group(name: '节点选择', type: GroupType.Selector, all: [_a, _c]),
];

final _groups = StateProvider<List<Group>>((ref) => _before);

class _Delays extends DelayDataSource {
  @override
  DelayMap build() => {};

  @override
  void onUpdate(DelayMap value) {}

  void clear() => state = {};
}

void main() {
  late ProviderContainer container;
  late List<List<String>> rounds;
  late int refreshed;

  ProviderContainer make({Future<void> Function(List<Proxy>)? during}) {
    rounds = [];
    refreshed = 0;
    final c = ProviderContainer(
      overrides: [
        currentGroupsStateProvider.overrideWith((ref) => GroupsState(value: ref.watch(_groups))),
        delayDataSourceProvider.overrideWith(_Delays.new),
        launchLatencyProvider.overrideWith(
          (ref) => LaunchLatencyTest(
            ref,
            test: (proxies) async {
              rounds.add([for (final p in proxies) p.name]);
              await during?.call(proxies);
            },
            refreshGroups: () async {
              refreshed++;
              container.read(_groups.notifier).state = _after;
            },
            settleWindow: const Duration(milliseconds: 50),
          ),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  _Delays delays() => container.read(delayDataSourceProvider.notifier) as _Delays;

  test('全部叶子节点去重测一轮；再调不重测', () async {
    container = make();
    await container.read(launchLatencyProvider).run();
    await container.read(launchLatencyProvider).run();
    expect(rounds, [
      ['香港 01', '东京 01'],
    ]);
    expect(refreshed, 0);
  });

  test('没有代理组（直连档 / 没有配置）不测', () async {
    container = make();
    container.read(_groups.notifier).state = const [];
    await container.read(launchLatencyProvider).run();
    expect(rounds, isEmpty);
  });

  test('测完后配置自动更新、延迟表被清空：等新配置生效按新的节点补测一轮，只补一次', () async {
    container = make();
    final run = container.read(launchLatencyProvider).run();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    delays().clear();
    await run;
    delays().clear();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(refreshed, 1);
    expect(rounds, [
      ['香港 01', '东京 01'],
      ['香港 01', '新加坡 01'],
    ]);
  });

  test('测到一半被清空、这一轮报错：照样补测', () async {
    var first = true;
    container = make(
      during: (_) async {
        if (!first) return;
        first = false;
        delays().clear();
        throw Exception('unknown node');
      },
    );
    await container.read(launchLatencyProvider).run();
    expect(rounds.length, 2);
  });

  test('节点多时分批、每批 10 个；中途延迟表被清空就不再测剩下的', () async {
    container = make(during: (proxies) async {
      if (rounds.length == 2) delays().clear();
    });
    container.read(_groups.notifier).state = [
      Group(name: '节点选择', type: GroupType.Selector, all: [for (var i = 0; i < 35; i++) Proxy(name: '节点 $i', type: 'Vless')]),
    ];
    await container.read(launchLatencyProvider).run();
    expect([for (final r in rounds) r.length], [10, 10, 2]);
    expect(rounds[1].first, '节点 10');
  });
}
