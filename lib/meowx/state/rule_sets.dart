// 配置总览里的规则集（rule-providers）：配置声明（类型 / 格式 / 来源 / 更新间隔）+ 内核报的条数与更新时间，
// 算出每条的显示状态（同 iOS 配置总览，MeowX 仓库 docs/claude/subscription-and-rules.md「配置总览」）。纯函数，可单测。

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 规则集的类型（behavior）
enum RuleSetKind { domain, ip, classical }

/// 一行规则集的显示状态
enum RuleSetState { fresh, stale, updating, missing, inline, local, failed }

class RuleSetInfo {
  const RuleSetInfo({
    required this.name,
    required this.kind,
    required this.format,
    required this.vehicle,
    this.url,
    this.interval,
    this.count,
    this.updated,
  });

  final String name;
  final RuleSetKind kind;

  /// yaml / text / mrs
  final String format;

  /// http / file / inline
  final String vehicle;
  final String? url;

  /// 配置里写的 interval（秒）；没写是 null
  final int? interval;

  /// 内核载入的条数；还没载入（没下载）是 null
  final int? count;

  /// 缓存文件的修改时间（内核报的 update-at）；还没下载、内置的是 null
  final DateTime? updated;

  bool get remote => vehicle == 'http';
}

/// 过期：距修改时间 ≥ max(60, interval ?? 86400)（与内核自动更新的判断一致）。
bool ruleSetStale(DateTime updated, int? interval, DateTime now) => now.difference(updated).inSeconds >= math.max(60, interval ?? 86400);

/// 内核报的更新时间：没下载 / 内置的给的是零值（Go 0001-01-01、Rust 1970-01-01），当没有。
DateTime? _realTime(DateTime? t) => t == null || t.year < 2000 ? null : t;

RuleSetKind _kindOf(Object? behavior) => switch (behavior?.toString().toLowerCase()) {
  'domain' => RuleSetKind.domain,
  'ipcidr' => RuleSetKind.ip,
  _ => RuleSetKind.classical,
};

/// 配置里的 rule-providers（按名字排序）合上内核报的状态。
/// [core]：内核 getExternalProviders 里 type 为 Rule 的那些，名字 → (条数, 更新时间)；内核没报的（没载入）条数为空，
/// 内置（inline）的内核没报时按配置里 payload 的条数算。
List<RuleSetInfo> ruleSetsOf(Map<String, dynamic> raw, Map<String, (int, DateTime)> core) {
  final providers = raw['rule-providers'];
  if (providers is! Map) return const [];
  final names = providers.keys.map((k) => k.toString()).toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [
    for (final name in names)
      if (providers[name] case final Map cfg) _info(name, cfg, core[name]),
  ];
}

RuleSetInfo _info(String name, Map cfg, (int, DateTime)? core) {
  final vehicle = (cfg['type']?.toString() ?? 'http').toLowerCase();
  final url = cfg['url']?.toString();
  final path = cfg['path']?.toString() ?? '';
  final format =
      (cfg['format']?.toString() ??
              (path.endsWith('.mrs')
                  ? 'mrs'
                  : path.endsWith('.txt') || path.endsWith('.list')
                  ? 'text'
                  : 'yaml'))
          .toLowerCase();
  final updated = _realTime(core?.$2);
  int? count;
  if (core != null && (core.$1 > 0 || updated != null)) count = core.$1;
  if (count == null && vehicle == 'inline' && cfg['payload'] is List) count = (cfg['payload'] as List).length;
  return RuleSetInfo(
    name: name,
    kind: _kindOf(cfg['behavior']),
    format: format,
    vehicle: vehicle,
    url: url == null || url.isEmpty ? null : url,
    interval: switch (cfg['interval']) {
      int v => v,
      String s => int.tryParse(s),
      _ => null,
    },
    count: count,
    updated: vehicle == 'inline' ? null : updated,
  );
}

/// [failedAt]：这条上次在本页更新失败的时间（只记在内存里）；文件之后更新过就不再算失败。
RuleSetState ruleSetState(RuleSetInfo item, {required bool updating, DateTime? failedAt, required DateTime now}) {
  if (item.vehicle == 'inline') return RuleSetState.inline;
  if (!item.remote) return RuleSetState.local;
  if (updating) return RuleSetState.updating;
  final updated = item.updated;
  if (failedAt != null && (updated == null || !updated.isAfter(failedAt))) return RuleSetState.failed;
  if (updated == null) return RuleSetState.missing;
  return ruleSetStale(updated, item.interval, now) ? RuleSetState.stale : RuleSetState.fresh;
}

/// 规则条数：1000 以下原样，以上写成 1.68K / 12.3K / 152K / 1.20M（同 iOS）。
String compactCount(int n) {
  if (n < 1000) return '$n';
  final k = n / 1000;
  if (k >= 1000) return '${(k / 1000).toStringAsFixed(2)}M';
  return '${k.toStringAsFixed(k < 10
      ? 2
      : k < 100
      ? 1
      : 0)}K';
}

/// 体量条的长度（0–1）：按条数取对数，几条与十几万条都看得出差别。
double ruleSetBar(int? count, int maxCount) {
  if (count == null || count <= 0) return 0;
  return (math.log(count + 1) / math.log(math.max(1, maxCount) + 1)).clamp(0.0, 1.0);
}

/// 正在更新的规则集（名字）
final ruleSetUpdatingProvider = StateProvider<Set<String>>((ref) => {});

/// 本页更新失败的规则集：名字 → (原因, 时间)。只在 App 进程内存里，重启后只剩「还没下载 / 已过期」（同 iOS）。
final ruleSetFailuresProvider = StateProvider<Map<String, (String, DateTime)>>((ref) => {});
