import 'realtime.dart';

// 管理员自选转发链入口（规格 MeowX 仓库 Design/entry-pick.md §2 / §3）的纯值部分：气泡里的文字、延迟显示、
// 回退提醒的文字、主控拉取接口的解析。界面在 pages/proxies/entry_badge.dart，状态在 state/entry_pick.dart。
// 文字与 MeowX iOS / Mac、meowX-android 逐字一致。

/// 入口组策略原文 → 中文；不认识的原样。
String entryStrategyLabel(String strategy) => switch (strategy.trim()) {
  'round_robin' => '轮询',
  'lowest_latency' => '最低延迟优先',
  'priority' => '主备',
  'least_conn' => '最少连接',
  'weighted' => '加权',
  'percentage' => '按剩余流量',
  'cycle' => '按周期',
  final s => s,
};

/// 标题下一行小字：「转发链入口 · 香港入口组 · 最低延迟优先」（没有组名 / 策略就省掉那一段）。
String entryPickSubtitle(EntryOverride e) => [
  '转发链入口',
  if (e.group != null && e.group!.isNotEmpty) e.group!,
  if (e.strategy != null && e.strategy!.isNotEmpty) entryStrategyLabel(e.strategy!),
].join(' · ');

/// 主控在用的入口（发布集合）：名字，没名字用 IP，多个用顿号。
String entryInUseText(EntryOverride e) => e.ips.map((ip) => e.nameOf(ip) ?? ip).join('、');

/// 「跟随主控」那一行的副标题。
String entryFollowSubtitle(EntryOverride e) => '主控现在用：${entryInUseText(e)}，换入口时自动跟上';

/// 底部说明：没固定 / 固定了 [pinnedName]。
String entryPickFootnote(String? pinnedName) => pinnedName == null
    ? '入口上线、卸载或故障时主控会切换，这台设备跟着换。选一个入口可以只让这台设备固定走它，方便测线路。'
    : '只改这台设备：新连接马上走「$pinnedName」，主控再换入口这里不跟。它被主控判定不可用时，自动回到跟随主控并提醒你。';

/// 节点上图钉小标的提示 / 副文字：「固定 深圳入口 C」。
String entryPinnedLabel(EntryOverride e) {
  final ip = e.pinned?.ip;
  if (ip == null) return '';
  return '固定 ${e.nameOf(ip) ?? ip}';
}

/// 延迟的颜色档：< 80 好、80–200 中、超过 200 / 超时 差；还没测完为 [pending]。
enum EntryLatencyTier { good, mid, bad, pending, unhealthy }

/// 一个候选行右边的两行：总延迟 + 「本机 X + 到出口 Y」。
class EntryLatencyView {
  const EntryLatencyView({required this.total, required this.split, required this.tier});

  final String total;
  final String split;
  final EntryLatencyTier tier;
}

/// 本机测量的状态：还在测（[measuring]）、测完了（[localMs] 为 null = 超时 / 连不上）。
EntryLatencyView entryLatencyView({
  required bool healthy,
  required bool measuring,
  int? localMs,
  int? exitMs,
}) {
  if (!healthy) return const EntryLatencyView(total: '异常', split: '主控判定不可用', tier: EntryLatencyTier.unhealthy);
  final exitText = exitMs == null ? '到出口未知' : '到出口 $exitMs';
  if (measuring) return EntryLatencyView(total: '…', split: '本机测量中 · $exitText', tier: EntryLatencyTier.pending);
  if (localMs == null) {
    return EntryLatencyView(
      total: '超时',
      split: exitMs == null ? '本机超时 · 到出口未知' : '本机超时 + 到出口 $exitMs',
      tier: EntryLatencyTier.bad,
    );
  }
  if (exitMs == null) {
    return EntryLatencyView(total: '$localMs ms', split: '本机 $localMs · 到出口未知', tier: _tier(localMs));
  }
  final total = localMs + exitMs;
  return EntryLatencyView(total: '$total ms', split: '本机 $localMs + 到出口 $exitMs', tier: _tier(total));
}

EntryLatencyTier _tier(int ms) => ms < 80
    ? EntryLatencyTier.good
    : ms <= 200
    ? EntryLatencyTier.mid
    : EntryLatencyTier.bad;

/// 主控拉取接口 `GET /user/forward/entry-state` 的应答里各链候选的最新 exitMs：chainId → (IP → 毫秒)。
/// 只有管理员连接的条目带 candidates；没有的链不在表里。
Map<int, Map<String, int>> parseEntryStateExitMs(Object? body) {
  final out = <int, Map<String, int>>{};
  final entries = body is Map ? body['entries'] : null;
  if (entries is! List) return out;
  for (final e in entries) {
    if (e is! Map) continue;
    final chain = e['chainId'];
    final id = chain is num ? chain.toInt() : int.tryParse('${chain ?? ''}');
    final cands = e['candidates'];
    if (id == null || id == 0 || cands is! List) continue;
    final m = out.putIfAbsent(id, () => {});
    for (final c in cands) {
      final cand = EntryCandidate.tryParse(c);
      if (cand?.exitMs != null) m[cand!.ip] = cand.exitMs!;
    }
  }
  return out;
}

/// 内核交来的「入口固定已解除」事件（meowPanelEvent，kind = entry_pin_released）。
class EntryPinReleased {
  const EntryPinReleased({
    required this.source,
    required this.chainId,
    required this.ip,
    this.name,
    this.group,
    this.cause = '',
    this.following = const [],
    this.at = 0,
  });

  final String source;
  final int chainId;
  final String ip;
  final String? name;
  final String? group;

  /// unhealthy 主控判定异常 / removed 已移出入口组 / deleted 链已删除
  final String cause;

  /// 回退之后跟着的入口（名字或 IP）
  final List<String> following;

  /// 毫秒
  final int at;

  String get label => (name == null || name!.isEmpty) ? ip : name!;

  static EntryPinReleased? fromCoreEvent(Object? data) {
    if (data is! Map || data['kind'] != 'entry_pin_released') return null;
    final ip = data['ip'];
    final chain = data['chainId'];
    if (ip is! String || ip.isEmpty || chain is! num) return null;
    String? str(String k) => data[k] is String && (data[k] as String).trim().isNotEmpty ? (data[k] as String).trim() : null;
    final following = data['following'];
    return EntryPinReleased(
      source: str('base') ?? '',
      chainId: chain.toInt(),
      ip: ip,
      name: str('name'),
      group: str('group'),
      cause: str('cause') ?? '',
      following: [
        if (following is List)
          for (final f in following)
            if (f is String && f.isNotEmpty) f,
      ],
      at: (data['at'] as num?)?.toInt() ?? 0,
    );
  }

  /// 提醒的标题：「深圳入口 C 不可用」
  String get title => '$label 不可用';

  /// 提醒的正文（时间按本机时区 HH:mm）。
  String body({DateTime? when}) {
    final t = when ?? (at > 0 ? DateTime.fromMillisecondsSinceEpoch(at) : DateTime.now());
    final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final now = following.isEmpty ? '主控的入口' : following.join('、');
    return '主控 $hm 判定它不通。这台设备已回到跟随主控，现在走$now。它恢复后不会自动再固定回去。';
  }
}
