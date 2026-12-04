import 'dart:convert';

import 'package:bett_box/meowx/panel/entry_pick.dart';
import 'package:bett_box/meowx/panel/realtime.dart';
import 'package:flutter_test/flutter_test.dart';

// 管理员自选转发链入口（MeowX 仓库 Design/entry-pick.md）的纯值部分：内核回包解析、桥接调用、气泡文字、延迟显示、回退提醒。

/// 内核 GET /meowx/entries 里管理员连接的一条（线上格式同主控 entry_failover 的 candidates）
Map<String, Object?> adminEntryJson({Map<String, Object?>? pinned}) => {
  'server': 'hk-entry.example.com',
  'ips': ['203.0.113.11'],
  'ports': [50520],
  'rev': 1794000123456,
  'chainId': 7,
  'source': 'https://panel.example.com',
  'active': true,
  'names': {'203.0.113.11': '香港入口 A'},
  'group': '香港入口组',
  'strategy': 'lowest_latency',
  'candidates': [
    {'ip': '203.0.113.11', 'name': '香港入口 A', 'healthy': true, 'exitMs': 38},
    {'ip': '203.0.113.12', 'name': '香港入口 B', 'healthy': true, 'exitMs': 52},
    {'ip': '198.51.100.7', 'name': '深圳入口 C', 'healthy': true, 'exitMs': 31},
    {'ip': '198.51.100.9', 'name': '广州入口 D', 'healthy': false},
  ],
  'pinned': ?pinned,
};

void main() {
  group('内核回包', () {
    test('管理员连接的记录：候选、组名、策略、本机固定', () {
      final e = EntryOverride.fromJson(adminEntryJson(pinned: {'ip': '198.51.100.7', 'pinnedAt': 5}));
      expect(e.pickable, isTrue);
      expect(e.candidates!.length, 4);
      expect(e.candidates![2], const EntryCandidate(ip: '198.51.100.7', name: '深圳入口 C', healthy: true, exitMs: 31));
      expect(e.candidates![3].exitMs, isNull);
      expect(e.candidates![3].healthy, isFalse);
      expect(e.group, '香港入口组');
      expect(e.strategy, 'lowest_latency');
      expect(e.pinned, const EntryPin(ip: '198.51.100.7', pinnedAt: 5));
      expect(e.nameOf('198.51.100.7'), '深圳入口 C');
    });

    test('普通用户（没有候选）：不可选，与现在一样', () {
      final e = EntryOverride.fromJson({'server': 'a', 'ips': ['1.1.1.1'], 'chainId': 3});
      expect(e.pickable, isFalse);
      expect(e.candidates, isNull);
      expect(e.pinned, isNull);
      expect(EntryOverride.fromJson({'server': 'a', 'ips': ['1.1.1.1'], 'chainId': 3, 'candidates': []}).pickable, isFalse);
      expect(EntryOverride.fromJson({'server': 'a', 'ips': ['1.1.1.1'], 'chainId': 3, 'candidates': 'x'}).candidates, isNull);
    });

    test('同 rev 只换了候选 / 固定也算变了（界面要跟着换）', () {
      final a = EntryOverride.fromJson(adminEntryJson());
      final b = EntryOverride.fromJson(adminEntryJson(pinned: {'ip': '198.51.100.7', 'pinnedAt': 5}));
      final c = EntryOverride.fromJson(adminEntryJson()..['candidates'] = [
        {'ip': '203.0.113.11', 'healthy': false},
      ]);
      expect(a == EntryOverride.fromJson(adminEntryJson()), isTrue);
      expect(a == b, isFalse);
      expect(a == c, isFalse);
    });
  });

  group('CoreRealtime：pin / unpin / probe', () {
    late List<Map<String, Object?>> sent;
    late String reply;
    late CoreRealtime core;

    setUp(() {
      sent = [];
      reply = '{}';
      core = CoreRealtime((p) async {
        sent.add(json.decode(json.encode(p)) as Map<String, Object?>);
        return reply;
      });
    });

    test('pin 成功回 null，内核报错原样回', () async {
      reply = '{"pinned":{"ip":"198.51.100.7","pinnedAt":1}}';
      expect(await core.pin(source: 'https://panel.example.com', chainId: 7, ip: '198.51.100.7'), isNull);
      expect(sent.single, {'op': 'pin', 'source': 'https://panel.example.com', 'chainId': 7, 'ip': '198.51.100.7'});
      reply = '{"error":"这个入口现在被主控判定不可用"}';
      expect(await core.pin(source: 's', chainId: 7, ip: 'x'), '这个入口现在被主控判定不可用');
    });

    test('unpin 回有没有删掉', () async {
      reply = '{"cleared":true}';
      expect(await core.unpin(source: 's', chainId: 7), isTrue);
      expect(sent.single, {'op': 'unpin', 'source': 's', 'chainId': 7});
      reply = '{"cleared":false}';
      expect(await core.unpin(source: 's', chainId: 7), isFalse);
    });

    test('probe：ms 缺 = 超时；报错回 null', () async {
      reply = '{"results":[{"ip":"203.0.113.11","ms":14},{"ip":"198.51.100.7"}]}';
      expect(await core.probe(source: 's', chainId: 7), {'203.0.113.11': 14, '198.51.100.7': null});
      expect(sent.single, {'op': 'probe', 'source': 's', 'chainId': 7});
      reply = '{"error":"没有这条转发链的入口记录"}';
      expect(await core.probe(source: 's', chainId: 7), isNull);
    });
  });

  group('气泡文字（规格 §3）', () {
    final e = EntryOverride.fromJson(adminEntryJson());

    test('策略中文', () {
      expect(entryStrategyLabel('round_robin'), '轮询');
      expect(entryStrategyLabel('lowest_latency'), '最低延迟优先');
      expect(entryStrategyLabel('priority'), '主备');
      expect(entryStrategyLabel('least_conn'), '最少连接');
      expect(entryStrategyLabel('weighted'), '加权');
      expect(entryStrategyLabel('percentage'), '按剩余流量');
      expect(entryStrategyLabel('cycle'), '按周期');
      expect(entryStrategyLabel('geo_hash'), 'geo_hash');
    });

    test('副标题：没有组名 / 策略就省掉那一段', () {
      expect(entryPickSubtitle(e), '转发链入口 · 香港入口组 · 最低延迟优先');
      expect(entryPickSubtitle(EntryOverride.fromJson(adminEntryJson()..remove('group'))), '转发链入口 · 最低延迟优先');
      expect(entryPickSubtitle(EntryOverride.fromJson(adminEntryJson()..remove('group')..remove('strategy'))), '转发链入口');
    });

    test('跟随主控那一行：在用入口名，多个用顿号，没名字用 IP', () {
      expect(entryFollowSubtitle(e), '主控现在用：香港入口 A，换入口时自动跟上');
      final two = EntryOverride.fromJson(adminEntryJson()..['ips'] = ['203.0.113.11', '192.0.2.5']);
      expect(entryInUseText(two), '香港入口 A、192.0.2.5');
    });

    test('底部说明与图钉提示', () {
      expect(entryPickFootnote(null), '入口上线、卸载或故障时主控会切换，这台设备跟着换。选一个入口可以只让这台设备固定走它，方便测线路。');
      expect(entryPickFootnote('深圳入口 C'), '只改这台设备：新连接马上走「深圳入口 C」，主控再换入口这里不跟。它被主控判定不可用时，自动回到跟随主控并提醒你。');
      expect(entryPinnedLabel(EntryOverride.fromJson(adminEntryJson(pinned: {'ip': '198.51.100.7'}))), '固定 深圳入口 C');
      expect(entryPinnedLabel(e), '');
    });

    test('延迟：总数 = 本机 + 到出口，< 80 绿、80–200 橙、超过 200 / 超时红；到出口未知只显示本机', () {
      var v = entryLatencyView(healthy: true, measuring: false, localMs: 9, exitMs: 31);
      expect((v.total, v.split, v.tier), ('40 ms', '本机 9 + 到出口 31', EntryLatencyTier.good));
      v = entryLatencyView(healthy: true, measuring: false, localMs: 50, exitMs: 30);
      expect(v.tier, EntryLatencyTier.mid);
      v = entryLatencyView(healthy: true, measuring: false, localMs: 150, exitMs: 50);
      expect(v.tier, EntryLatencyTier.mid);
      v = entryLatencyView(healthy: true, measuring: false, localMs: 150, exitMs: 51);
      expect(v.tier, EntryLatencyTier.bad);
      v = entryLatencyView(healthy: true, measuring: false, localMs: 14);
      expect((v.total, v.split, v.tier), ('14 ms', '本机 14 · 到出口未知', EntryLatencyTier.good));
      v = entryLatencyView(healthy: true, measuring: false, exitMs: 38);
      expect((v.total, v.split, v.tier), ('超时', '本机超时 + 到出口 38', EntryLatencyTier.bad));
      v = entryLatencyView(healthy: true, measuring: true, exitMs: 38);
      expect(v.tier, EntryLatencyTier.pending);
      v = entryLatencyView(healthy: false, measuring: false, localMs: 5, exitMs: 5);
      expect((v.total, v.split, v.tier), ('异常', '主控判定不可用', EntryLatencyTier.unhealthy));
    });
  });

  test('拉取接口：各链候选的最新 exitMs', () {
    final m = parseEntryStateExitMs({
      'ready': true,
      'entries': [
        {
          'server': 'hk',
          'chainId': 7,
          'ips': ['203.0.113.11'],
          'candidates': [
            {'ip': '203.0.113.11', 'healthy': true, 'exitMs': 40},
            {'ip': '198.51.100.9', 'healthy': false},
          ],
        },
        {'server': 'plain', 'chainId': 9, 'ips': ['192.0.2.1']},
      ],
    });
    expect(m, {7: {'203.0.113.11': 40}});
    expect(parseEntryStateExitMs(null), isEmpty);
    expect(parseEntryStateExitMs({'entries': 'x'}), isEmpty);
  });

  group('入口固定已解除（内核事件 entry_pin_released）', () {
    test('解析与提醒文字', () {
      final at = DateTime(2026, 12, 4, 1, 42);
      final ev = EntryPinReleased.fromCoreEvent({
        'kind': 'entry_pin_released',
        'base': 'https://panel.example.com',
        'chainId': 7,
        'ip': '198.51.100.7',
        'name': '深圳入口 C',
        'group': '香港入口组',
        'cause': 'unhealthy',
        'following': ['香港入口 A'],
        'ips': ['203.0.113.11'],
        'at': at.millisecondsSinceEpoch,
      })!;
      expect(ev.chainId, 7);
      expect(ev.source, 'https://panel.example.com');
      expect(ev.title, '深圳入口 C 不可用');
      expect(ev.body(), '主控 01:42 判定它不通。这台设备已回到跟随主控，现在走香港入口 A。它恢复后不会自动再固定回去。');
    });

    test('没有名字用 IP；链没了时「现在走主控的入口」；别的 kind 不认', () {
      final ev = EntryPinReleased.fromCoreEvent({'kind': 'entry_pin_released', 'chainId': 7, 'ip': '198.51.100.7', 'cause': 'deleted'})!;
      expect(ev.title, '198.51.100.7 不可用');
      expect(ev.body(when: DateTime(2026, 1, 1, 9, 5)), '主控 09:05 判定它不通。这台设备已回到跟随主控，现在走主控的入口。它恢复后不会自动再固定回去。');
      expect(EntryPinReleased.fromCoreEvent({'kind': 'entry', 'chainId': 7, 'ip': 'x'}), isNull);
      expect(EntryPinReleased.fromCoreEvent({'kind': 'entry_pin_released', 'ip': 'x'}), isNull);
      expect(EntryPinReleased.fromCoreEvent('x'), isNull);
    });
  });
}
