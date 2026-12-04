import 'dart:async';

import 'package:bett_box/common/common.dart';
import 'package:bett_box/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../panel/entry_pick.dart';
import '../../panel/realtime.dart';
import '../../state/entry_pick.dart';
import '../../state/realtime_sync.dart';
import '../../theme/meow_dialog.dart';
import '../../theme/popover.dart';
import '../../theme/tokens.dart';

/// 节点格上的「主控指定入口」小标（入口即时切换，规格 §6 的诊断显示）：这个节点的 server 现在被主控指定成某几个入口 IP 时
/// 画一个小图标，点开（桌面上悬停也行）看「主控指定入口 IP · 切换时间」（主控给了入口服务器名称时 IP 写成「名称（IP）」）。没有覆盖时什么都不画、不占位。
///
/// 管理员连接（记录带候选，规格 entry-pick.md §3）：点开是入口选择列表（[EntryPickPanel]）；这台设备固定了入口时
/// 小标换成图钉（同一条链上的节点都换）。普通用户与现在一样。
class EntryOverrideBadge extends ConsumerWidget {
  const EntryOverrideBadge(this.nodeName, {super.key, this.size = 14});

  final String nodeName;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(nodeEntryOverrideProvider(nodeName));
    if (entry == null) return const SizedBox.shrink();
    final mm = context.mm;
    final pinned = entry.pinned != null;
    return Builder(
      builder: (ctx) => Tooltip(
        message: pinned ? entryPinnedLabel(entry) : entryOverrideLabel(entry),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => entry.pickable
              ? showAnchoredPopover(ctx, width: 360, builder: (_) => EntryPickPanel(nodeName: nodeName))
              : showAnchoredPopover(ctx, width: 260, builder: (_) => _EntryOverrideDetail(entry: entry)),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Icon(
              pinned ? Icons.push_pin_outlined : Icons.alt_route_rounded,
              key: ValueKey(pinned ? 'entry-pinned' : 'entry-follow'),
              size: size,
              color: mm.accent,
            ),
          ),
        ),
      ),
    );
  }
}

class _EntryOverrideDetail extends StatelessWidget {
  const _EntryOverrideDetail({required this.entry});

  final EntryOverride entry;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Text(
        entryOverrideLabel(entry),
        style: TextStyle(fontSize: MeowFont.footnote, color: mm.t1, height: 1.35),
      ),
    );
  }
}

/// 入口选择列表（管理员，规格 entry-pick.md §3）：跟随主控 + 入口组每个成员；打开时测一次本机到各入口的延迟，
/// 并经主控拉取接口取最新的到出口延迟。只对这台设备的新连接生效。
class EntryPickPanel extends ConsumerStatefulWidget {
  const EntryPickPanel({super.key, required this.nodeName});

  final String nodeName;

  @override
  ConsumerState<EntryPickPanel> createState() => _EntryPickPanelState();
}

class _EntryPickPanelState extends ConsumerState<EntryPickPanel> {
  bool _measuring = false;
  Map<String, int?> _local = const {};
  Map<String, int> _exit = const {};
  int _round = 0;
  String? _busy; // 正在固定的 IP；'' = 正在恢复跟随主控
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  Future<void> _measure() async {
    if (!mounted) return;
    final e = ref.read(nodeEntryOverrideProvider(widget.nodeName));
    if (e == null || !e.pickable || _measuring) return;
    setState(() => _measuring = true);
    final round = ++_round;
    final results = await Future.wait<Object?>([
      ref.read(entryPickActionsProvider).probe(e),
      ref.read(entryExitFetcherProvider)(e.source),
    ]);
    if (!mounted || round != _round) return;
    final local = results[0] as Map<String, int?>?;
    final exit = results[1] as Map<int, Map<String, int>>;
    setState(() {
      _measuring = false;
      _local = local ?? const {};
      _exit = exit[e.chainId] ?? _exit;
    });
  }

  Future<void> _pick(EntryOverride e, String? ip) async {
    if (_busy != null) return;
    if (ip == null && e.pinned == null) return;
    if (ip != null && e.pinned?.ip == ip) return;
    setState(() {
      _busy = ip ?? '';
      _error = null;
    });
    String? err;
    if (ip == null) {
      await ref.read(entryPickActionsProvider).unpin(e);
    } else {
      err = await ref.read(entryPickActionsProvider).pin(e, ip);
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(nodeEntryOverrideProvider(widget.nodeName));
    final mm = context.mm;
    if (e == null || !e.pickable) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text('这个节点现在没有主控指定的入口', style: TextStyle(fontSize: MeowFont.footnote, color: mm.t2)),
      );
    }
    final pinnedIp = e.pinned?.ip;
    final pinnedName = pinnedIp == null ? null : (e.nameOf(pinnedIp) ?? pinnedIp);
    final rows = <Widget>[
      _PickRow(
        key: const ValueKey('entry-row-follow'),
        selected: pinnedIp == null,
        enabled: _busy == null,
        title: '跟随主控',
        subtitle: entryFollowSubtitle(e),
        busy: _busy == '',
        onTap: () => _pick(e, null),
      ),
    ];
    for (final c in e.candidates!) {
      final latency = entryLatencyView(
        healthy: c.healthy,
        measuring: _measuring && !_local.containsKey(c.ip),
        localMs: _local[c.ip],
        exitMs: _exit[c.ip] ?? c.exitMs,
      );
      rows.add(Divider(height: 1, thickness: 1, indent: 44, color: mm.line.withValues(alpha: 0.6)));
      rows.add(
        _PickRow(
          key: ValueKey('entry-row-${c.ip}'),
          selected: pinnedIp == c.ip,
          enabled: c.healthy && _busy == null,
          dimmed: !c.healthy,
          title: c.label,
          inUse: e.ips.contains(c.ip),
          ip: c.ip,
          latency: latency,
          busy: _busy == c.ip,
          onTap: () => _pick(e, c.ip),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(pinnedIp != null ? Icons.push_pin_outlined : Icons.alt_route_rounded, size: 18, color: mm.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.nodeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MeowFont.headline, fontWeight: FontWeight.w700, color: mm.t1),
                ),
              ),
              const SizedBox(width: 6),
              _Tag('管理员', fg: mm.t2, bg: mm.card2),
            ],
          ),
          const SizedBox(height: 4),
          Text(entryPickSubtitle(e), style: TextStyle(fontSize: MeowFont.caption, color: mm.t2)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Material(
              color: mm.card2,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(fontSize: MeowFont.caption, color: mm.slow)),
          ],
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.info_outline_rounded, size: 14, color: mm.t2),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  entryPickFootnote(pinnedName),
                  style: TextStyle(fontSize: MeowFont.caption, color: mm.t2, height: 1.45),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  onPressed: _measuring ? null : _measure,
                  child: const Text('重测本机延迟', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              if (pinnedIp != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: _busy == null ? () => _pick(e, null) : null,
                    style: FilledButton.styleFrom(foregroundColor: mm.accent, backgroundColor: mm.soft),
                    child: const Text('恢复跟随主控', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    super.key,
    required this.selected,
    required this.enabled,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.ip,
    this.inUse = false,
    this.dimmed = false,
    this.latency,
    this.busy = false,
  });

  final bool selected;
  final bool enabled;
  final bool dimmed;
  final String title;
  final String? subtitle;
  final String? ip;
  final bool inUse;
  final EntryLatencyView? latency;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    final lat = latency;
    final latColor = switch (lat?.tier) {
      EntryLatencyTier.good => mm.good,
      EntryLatencyTier.mid => mm.mid,
      EntryLatencyTier.bad || EntryLatencyTier.unhealthy => mm.slow,
      _ => mm.t2,
    };
    final row = Container(
      color: selected ? mm.soft : Colors.transparent,
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: busy
                ? CircularProgressIndicator(strokeWidth: 2, color: mm.accent)
                : _Radio(selected: selected, ring: selected ? mm.accent : mm.t2.withValues(alpha: 0.6), dot: mm.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MeowFont.callout, fontWeight: FontWeight.w600, color: mm.t1),
                      ),
                    ),
                    if (inUse) ...[const SizedBox(width: 6), _Tag('主控在用', fg: mm.accent, bg: mm.soft)],
                  ],
                ),
                const SizedBox(height: 2),
                if (subtitle != null)
                  Text(subtitle!, style: TextStyle(fontSize: MeowFont.caption, color: mm.t2, height: 1.35))
                else if (ip != null)
                  Text(ip!, maxLines: 1, overflow: TextOverflow.ellipsis, style: MeowFont.mono(size: 11.5, color: mm.t2)),
              ],
            ),
          ),
          if (lat != null) ...[
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(lat.total, style: TextStyle(fontSize: MeowFont.footnote, fontWeight: FontWeight.w700, color: latColor)),
                const SizedBox(height: 2),
                Text(lat.split, style: TextStyle(fontSize: 10.5, color: mm.t2)),
              ],
            ),
          ],
        ],
      ),
    );
    return Opacity(
      opacity: dimmed ? 0.55 : 1,
      child: InkWell(onTap: enabled ? onTap : null, child: row),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected, required this.ring, required this.dot});

  final bool selected;
  final Color ring;
  final Color dot;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ring, width: 2)),
    child: Center(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: selected ? 10 : 0,
        height: selected ? 10 : 0,
        decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
      ),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {required this.fg, required this.bg});

  final String text;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
    child: Text(text, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: fg)),
  );
}

/// 入口选择列表的对话框版（回退提醒里点「换一个入口」时，没有可锚定的小标）。
Future<void> showEntryPickDialog(BuildContext context, String nodeName) => showDialog<void>(
  context: context,
  builder: (ctx) => Dialog(
    // 与锚定气泡同一个底色：对话框缺省的 surfaceContainerHigh 与列表底（card2）分不出来
    backgroundColor: ctx.mm.elevSolid,
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: EntryPickPanel(nodeName: nodeName),
    ),
  ),
);

/// 「入口固定已解除」的 App 内提示（规格 entry-pick.md §3）：标题「X 不可用」、正文、「知道了」「换一个入口」。
/// 不发系统通知。由 MeowRoot 设给 [EntryPinAlerts.presenter]。
void showEntryPinReleased(EntryPinReleased ev, String? nodeName) {
  final context = globalState.navigatorKey.currentContext;
  if (context == null || !context.mounted) {
    commonPrint.log('MeowX: 入口固定已解除（${ev.title}），没有界面能提示');
    return;
  }
  unawaited(
    showMeowDialog<void>(
      context,
      title: ev.title,
      builder: (ctx) => EntryPinReleasedBody(ev: ev),
      actions: (ctx) => entryPinReleasedActions(ctx, nodeName),
    ),
  );
}

/// 回退提示的两个按钮：「知道了」；有这条链的节点时「换一个入口」（打开那条链的选择列表）。
List<Widget> entryPinReleasedActions(BuildContext ctx, String? nodeName) => [
  TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('知道了')),
  if (nodeName != null)
    FilledButton.tonal(
      onPressed: () {
        final nav = Navigator.of(ctx);
        final root = nav.context;
        nav.pop();
        if (root.mounted) unawaited(showEntryPickDialog(root, nodeName));
      },
      child: const Text('换一个入口'),
    ),
];

/// 回退提示的正文（图标 + 文字）。
class EntryPinReleasedBody extends StatelessWidget {
  const EntryPinReleasedBody({super.key, required this.ev});

  final EntryPinReleased ev;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: mm.slow.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.warning_amber_rounded, size: 20, color: mm.slow),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(ev.body(), style: TextStyle(fontSize: MeowFont.footnote, color: mm.t2, height: 1.5)),
          ),
        ],
      ),
    );
  }
}
