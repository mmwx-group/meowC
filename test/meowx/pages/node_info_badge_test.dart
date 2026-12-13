import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/pages/proxies/node_grid.dart';
import 'package:bett_box/meowx/pages/proxies/node_info_badge.dart';
import 'package:bett_box/meowx/panel/models.dart';
import 'package:bett_box/models/models.dart';

NodeMedal _medal(String medal) => NodeMedal(name: 'n', medal: medal, routes: const []);

/// netflix / disney 都是有「解锁 / 未解锁」结论的服务：yes 的个数决定档位。
NodeUnlocks _unlocks(List<String> statuses) => NodeUnlocks(
  name: 'n',
  entries: [
    for (final (i, s) in statuses.indexed) UnlockEntry(service: const ['netflix', 'disney', 'openai'][i], status: s),
  ],
);

void main() {
  group('信息按钮取色：回程与解锁两者里好的那一档', () {
    final full = _unlocks(['yes', 'yes']), partial = _unlocks(['yes', 'no']), none = _unlocks(['no', 'no']);

    test('前提：样例的解锁档位', () {
      expect(full.level, UnlockLevel.full);
      expect(partial.level, UnlockLevel.partial);
      expect(none.level, UnlockLevel.none);
    });

    test('两种数据都没有 → 不画（null）；解锁记录里一条都没有的当作没有', () {
      expect(nodeInfoTone(null, null), isNull);
      expect(nodeInfoTone(null, _unlocks([])), isNull);
      expect(nodeInfoTone(_medal('silver'), _unlocks([])), NodeInfoTone.gray);
    });

    test('金 = 金牌回程或全部解锁', () {
      expect(nodeInfoTone(_medal('gold'), null), NodeInfoTone.gold);
      expect(nodeInfoTone(_medal('gold'), none), NodeInfoTone.gold);
      expect(nodeInfoTone(_medal('gold'), partial), NodeInfoTone.gold);
      expect(nodeInfoTone(null, full), NodeInfoTone.gold);
      expect(nodeInfoTone(_medal('silver'), full), NodeInfoTone.gold);
    });

    test('绿 = 部分解锁（没有金牌回程）', () {
      expect(nodeInfoTone(null, partial), NodeInfoTone.green);
      expect(nodeInfoTone(_medal('silver'), partial), NodeInfoTone.green);
    });

    test('灰 = 只有银牌回程 / 一个都没解锁', () {
      expect(nodeInfoTone(_medal('silver'), null), NodeInfoTone.gray);
      expect(nodeInfoTone(null, none), NodeInfoTone.gray);
      expect(nodeInfoTone(_medal('silver'), none), NodeInfoTone.gray);
    });
  });

  test('手机上没有紧凑档：不列，存着紧凑的按标准显示；宽屏三档都有', () {
    expect(cardSizeChoices(phone: true), [NodeCardSize.standard, NodeCardSize.large]);
    expect(cardSizeChoices(phone: false), NodeCardSize.values);
    expect(shownCardSize(NodeCardSize.compact, phone: true), NodeCardSize.standard);
    expect(shownCardSize(NodeCardSize.large, phone: true), NodeCardSize.large);
    expect(shownCardSize(NodeCardSize.compact, phone: false), NodeCardSize.compact);
  });

  test('延迟的位置：只有手机的标准档在右下角，其余在右上角', () {
    expect(latencyBelowName(NodeCardSize.standard, phone: true), isTrue);
    expect(latencyBelowName(NodeCardSize.large, phone: true), isFalse);
    for (final size in NodeCardSize.values) {
      expect(latencyBelowName(size, phone: false), isFalse);
    }
  });

  test('节点小标三个开关：缺省全开（老配置没有这几个键也算开），关掉后落盘', () {
    final old = MeowSettings.fromJson(const {});
    expect((old.nodeBadgeUnlock, old.nodeBadgeRoute, old.nodeBadgeEntry), (true, true, true));
    final json = jsonDecode(jsonEncode(const MeowSettings(nodeBadgeRoute: false, nodeBadgeEntry: false))) as Map<String, dynamic>;
    final saved = MeowSettings.fromJson(json);
    expect((saved.nodeBadgeUnlock, saved.nodeBadgeRoute, saved.nodeBadgeEntry), (true, false, false));
  });
}
