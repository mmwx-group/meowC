import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/state/rule_sets.dart';

void main() {
  final now = DateTime(2026, 12, 18, 12);

  group('ruleSetsOf', () {
    final raw = <String, dynamic>{
      'rule-providers': {
        'reject': {'type': 'http', 'behavior': 'domain', 'format': 'mrs', 'url': 'https://x/reject.mrs', 'interval': 3600},
        'Apple': {'type': 'http', 'behavior': 'classical', 'url': 'https://x/apple.yaml'},
        'cn-ip': {'type': 'http', 'behavior': 'ipcidr', 'path': './rules/cn.txt', 'url': 'https://x/cn.txt'},
        'mine': {'type': 'file', 'behavior': 'domain', 'path': './mine.yaml'},
        'inline': {
          'type': 'inline',
          'behavior': 'domain',
          'payload': ['+.a.com', 'b.com'],
        },
      },
    };

    test('按名字排序，类型 / 格式 / 间隔取配置，条数与时间取内核', () {
      final items = ruleSetsOf(raw, {
        'reject': (152000, DateTime(2026, 12, 18, 11)),
        'Apple': (0, DateTime.utc(1, 1, 1)), // Go 内核：还没下载是零值
        'cn-ip': (8000, DateTime(2026, 12, 16)),
      });
      expect(items.map((i) => i.name), ['Apple', 'cn-ip', 'inline', 'mine', 'reject']);
      final reject = items.last;
      expect(reject.kind, RuleSetKind.domain);
      expect(reject.format, 'mrs');
      expect(reject.interval, 3600);
      expect(reject.count, 152000);
      expect(items[0].kind, RuleSetKind.classical);
      expect(items[0].format, 'yaml');
      expect(items[0].count, isNull);
      expect(items[0].updated, isNull);
      expect(items[1].kind, RuleSetKind.ip);
      expect(items[1].format, 'text');
      // 内核没报的内置规则集按 payload 算条数
      expect(items[2].count, 2);
      expect(items[2].updated, isNull);
      expect(items[3].count, isNull);
    });

    test('没有 rule-providers 是空', () {
      expect(ruleSetsOf(const {}, const {}), isEmpty);
    });
  });

  group('ruleSetState', () {
    RuleSetInfo item({String vehicle = 'http', DateTime? updated, int? interval}) =>
        RuleSetInfo(name: 'x', kind: RuleSetKind.domain, format: 'mrs', vehicle: vehicle, interval: interval, updated: updated);

    test('过期 = 距修改时间 ≥ max(60, interval ?? 86400)', () {
      expect(ruleSetState(item(updated: now.subtract(const Duration(hours: 23))), updating: false, now: now), RuleSetState.fresh);
      expect(ruleSetState(item(updated: now.subtract(const Duration(hours: 24))), updating: false, now: now), RuleSetState.stale);
      expect(
        ruleSetState(item(updated: now.subtract(const Duration(seconds: 59)), interval: 10), updating: false, now: now),
        RuleSetState.fresh,
      );
      expect(
        ruleSetState(item(updated: now.subtract(const Duration(seconds: 60)), interval: 10), updating: false, now: now),
        RuleSetState.stale,
      );
    });

    test('还没下载 / 更新中 / 内置 / 本地文件', () {
      expect(ruleSetState(item(), updating: false, now: now), RuleSetState.missing);
      expect(ruleSetState(item(), updating: true, now: now), RuleSetState.updating);
      expect(ruleSetState(item(vehicle: 'inline'), updating: true, now: now), RuleSetState.inline);
      expect(
        ruleSetState(
          item(vehicle: 'file', updated: now),
          updating: false,
          now: now,
        ),
        RuleSetState.local,
      );
    });

    test('失败之后文件又更新过就不再算失败', () {
      final failedAt = now.subtract(const Duration(minutes: 5));
      expect(ruleSetState(item(), updating: false, failedAt: failedAt, now: now), RuleSetState.failed);
      expect(
        ruleSetState(
          item(updated: now.subtract(const Duration(hours: 1))),
          updating: false,
          failedAt: failedAt,
          now: now,
        ),
        RuleSetState.failed,
      );
      expect(
        ruleSetState(
          item(updated: now),
          updating: false,
          failedAt: failedAt,
          now: now,
        ),
        RuleSetState.fresh,
      );
    });
  });

  test('compactCount', () {
    expect(compactCount(999), '999');
    expect(compactCount(1680), '1.68K');
    expect(compactCount(12345), '12.3K');
    expect(compactCount(152000), '152K');
    expect(compactCount(1200000), '1.20M');
  });

  test('ruleSetBar 按对数', () {
    expect(ruleSetBar(null, 100), 0);
    expect(ruleSetBar(100, 100), 1);
    expect(ruleSetBar(9, 99999), closeTo(0.2, 0.01));
  });
}
