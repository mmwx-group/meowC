import 'package:bett_box/models/meow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/custom_rules.dart';
import '../../state/local_rules_sync.dart';
import '../../theme/tokens.dart';
import '../me/me_kit.dart';
import 'local_rules_text.dart';

/// 「同步到主控」（规格 MeowX 仓库 Design/local-rules.md §3）：先向主控预览（写到哪里、每条规则落成什么、新增 / 更新几条），
/// 用户确认后才写入。只上传；写到哪里由主控按身份定。文字与 iOS / macOS 的同步页逐字一致，走 [LocalRulesText]（简体 / 繁体 / 英文）。
class LocalRulesSyncPage extends ConsumerStatefulWidget {
  const LocalRulesSyncPage({super.key, required this.rules});

  /// 打开这一页时本机的规则（同步的就是这一份）
  final List<MeowCustomRule> rules;

  @override
  ConsumerState<LocalRulesSyncPage> createState() => _LocalRulesSyncPageState();
}

class _LocalRulesSyncPageState extends ConsumerState<LocalRulesSyncPage> {
  late final LocalRulesSyncController _controller = ref.read(localRulesSyncProvider.notifier);
  int? _session;

  @override
  void initState() {
    super.initState();
    // 建页面的这一帧里不能改 provider：排到这一帧之后
    Future.microtask(() {
      if (mounted) _session = _controller.open(widget.rules);
    });
  }

  @override
  void dispose() {
    // 离开这一页：回到初始状态（在飞的请求回来后作废）。销毁时不能同步改 provider，排到之后
    final controller = _controller;
    final session = _session;
    if (session != null) {
      Future.microtask(() {
        try {
          controller.close(session);
        } catch (_) {
          // 整个 App 一起收掉时 provider 已经销毁
        }
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LocalRulesText.of(context);
    final view = ref.watch(localRulesSyncProvider);
    final reply = view.reply;
    final failure = view.failure;
    return MeSubPage.list(
      title: t.syncTitle,
      children: switch (view.phase) {
        LocalRulesPhase.idle || LocalRulesPhase.loading => [const _Loading()],
        LocalRulesPhase.failed => [
          _Failed(message: failure == null ? '' : t.failure(failure), onRetry: () => _controller.preview(widget.rules)),
        ],
        LocalRulesPhase.ready || LocalRulesPhase.syncing when reply != null => _preview(
          context,
          reply,
          syncing: view.phase == LocalRulesPhase.syncing,
          onMissing: view.onMissing,
        ),
        LocalRulesPhase.done when reply != null => [_Done(reply: reply)],
        _ => [const _Loading()],
      },
    );
  }

  List<Widget> _preview(
    BuildContext context,
    LocalRulesReply reply, {
    required bool syncing,
    required LocalRulesOnMissing onMissing,
  }) {
    final mm = context.mm;
    final t = LocalRulesText.of(context);
    final localName = ref.watch(localRulesAvailabilityProvider.select((a) => a.target?.name ?? ''));
    final byId = {for (final r in widget.rules) customRuleId(r): r};
    return [
      MeSection(
        title: t.destination,
        children: [
          _Destination(
            ok: reply.subscriptionOk,
            muted: reply.canWrite,
            title: t.currentSubscription(reply.subscriptionName.isEmpty ? localName : reply.subscriptionName),
            reason: reply.subscriptionReason,
          ),
          if (reply.templateWrite)
            _Destination(ok: true, title: t.templateNamed(reply.templateFilename), reason: t.templateNote(reply))
          else if (reply.templateReason.isNotEmpty)
            _Destination(ok: false, title: t.template, reason: reply.templateReason),
          if (t.alsoAffects(reply) case final title?) _Destination(ok: true, title: title, reason: t.alsoAffectsNote),
        ],
      ),
      // 几个数用紧凑行，免得一屏只看得到计数
      MeDense(
        child: MeSection(
          title: t.thisSync,
          children: [
            MeRow(label: t.countAdd, value: '${reply.counts.add}'),
            MeRow(label: t.countUpdate, value: '${reply.counts.update}'),
            MeRow(label: t.countUnchanged, value: '${reply.counts.unchanged}'),
            if (reply.counts.skip > 0) MeRow(label: t.countSkip, value: '${reply.counts.skip}'),
          ],
        ),
      ),
      MeCaption(t.remoteTotal('${reply.counts.remoteTotal}')),
      if (reply.missingGroupCount > 0 || onMissing == LocalRulesOnMissing.main) ...[
        MeSection(
          title: t.missingTitle,
          children: [
            for (final (value, label) in [
              (LocalRulesOnMissing.skip, t.missingSkip),
              (LocalRulesOnMissing.main, t.missingMain(reply.mainGroup ?? '—')),
            ])
              MeRow(
                label: label,
                trailing: Icon(
                  onMissing == value ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                  color: onMissing == value ? mm.accent : mm.t2,
                ),
                onTap: syncing ? null : () => _controller.setOnMissing(value, widget.rules),
              ),
          ],
        ),
        MeCaption(t.missingNote),
      ],
      MeSection(
        title: t.rulesCount('${reply.rules.length}'),
        children: [
          for (final item in reply.rules) _ResultRow(item: item, rule: byId[item.id]),
        ],
      ),
      FilledButton(
        onPressed: syncing || !localRulesCanSync(reply) ? null : () => _controller.sync(widget.rules),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (syncing) ...[
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                t.confirmTitle(reply),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: MeowFont.body, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
      MeCaption(t.writeNote),
    ];
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => MeSection(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Row(
          children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                LocalRulesText.of(context).previewing,
                style: TextStyle(fontSize: MeowFont.subheadline, color: context.mm.t2),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _Failed extends StatelessWidget {
  const _Failed({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => MeSection(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Text(message, style: TextStyle(fontSize: MeowFont.subheadline, color: context.mm.slow)),
      ),
      MeRow(label: LocalRulesText.of(context).retry, onTap: onRetry),
    ],
  );
}

class _Done extends StatelessWidget {
  const _Done({required this.reply});
  final LocalRulesReply reply;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    final t = LocalRulesText.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeSection(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, size: 28, color: mm.good),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.syncedTitle,
                          style: TextStyle(fontSize: MeowFont.body, fontWeight: FontWeight.w700, color: mm.t1),
                        ),
                        Text(t.doneSummary(reply), style: TextStyle(fontSize: MeowFont.caption, color: mm.t2)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        MeCaption(t.syncedNote),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).maybePop(),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(t.done, style: const TextStyle(fontSize: MeowFont.body, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

/// 「写到哪里」的一行。[muted]：这一处不写，但不是出错（只写模板时的订阅那一行）——灰色减号，不用红叉。
class _Destination extends StatelessWidget {
  const _Destination({required this.ok, this.muted = false, required this.title, required this.reason});
  final bool ok, muted;
  final String title, reason;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : (muted ? Icons.remove_circle_rounded : Icons.cancel_rounded),
            size: 20,
            color: ok ? mm.good : (muted ? mm.t2 : mm.slow),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: MeowFont.subheadline, fontWeight: FontWeight.w600, color: mm.t1),
                ),
                if (reason.isNotEmpty)
                  Text(reason, style: TextStyle(fontSize: MeowFont.caption, color: ok || muted ? mm.t2 : mm.slow)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 一条规则在主控那边的结果：规则行，或者为什么跳过。
class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.item, required this.rule});
  final LocalRulesItem item;
  final MeowCustomRule? rule;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    final result = LocalRulesText.of(context).outcome(item);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rule?.value ?? item.id,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MeowFont.mono(size: MeowFont.subheadline, color: mm.t1),
          ),
          Text(
            result.text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: result.ok
                ? MeowFont.mono(size: MeowFont.caption, color: mm.t2)
                : TextStyle(fontSize: MeowFont.caption, color: mm.slow),
          ),
        ],
      ),
    );
  }
}
