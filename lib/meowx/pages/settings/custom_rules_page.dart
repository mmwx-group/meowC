import 'package:bett_box/models/meow.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:bett_box/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/custom_rules.dart';
import '../../state/local_rules_sync.dart';
import '../../state/meow_settings.dart';
import '../../state/overrides.dart';
import '../../state/status.dart';
import '../../theme/morph_menu.dart';
import '../../theme/page_title.dart';
import '../../theme/tokens.dart';
import '../../theme/widgets.dart';
import '../me/me_kit.dart';
import 'local_rules_sync_page.dart';
import 'local_rules_text.dart';

/// 当前订阅的主代理组（界面上「代理（节点选择）」用；null = 没有代理组或还不知道，只显示「代理」）。
/// 优先用应用配置时按交给内核的那份记下的（[appliedMainProxyGroup]，Bettbox 的规则覆写、停用组都算进去了）；
/// 当前订阅还没应用过才按订阅原始配置推断。
final mainProxyGroupProvider = Provider<String?>((ref) {
  void changed() => ref.invalidateSelf();
  appliedMainProxyGroup.addListener(changed);
  ref.onDispose(() => appliedMainProxyGroup.removeListener(changed));
  final applied = appliedMainProxyGroup.value;
  if (applied != null && applied.$1 == ref.watch(currentProfileIdProvider)) return applied.$2;
  final raw = ref.watch(currentRawConfigProvider);
  if (raw.isEmpty) return null;
  return resolveMainProxyGroup(raw['proxy-groups'], raw['rules'] ?? raw['rule']);
});

/// 当前订阅的代理组：[selectable] 是「代理 ▾」菜单里可选的（订阅里的顺序，不含隐藏的与 GLOBAL），[all] 是全部组名
/// （判断本地规则指定的组在不在）。同 [mainProxyGroupProvider]：优先用应用配置时按交给内核的那份记下的。
final proxyGroupsProvider = Provider<({List<String> selectable, Set<String> all})>((ref) {
  void changed() => ref.invalidateSelf();
  appliedProxyGroups.addListener(changed);
  ref.onDispose(() => appliedProxyGroups.removeListener(changed));
  final applied = appliedProxyGroups.value;
  if (applied != null && applied.$1 == ref.watch(currentProfileIdProvider)) return (selectable: applied.$2, all: applied.$3);
  final groups = ref.watch(currentRawConfigProvider)['proxy-groups'];
  return (selectable: selectableProxyGroups(groups), all: proxyGroupNames(groups));
});

/// 改本地规则：写进 MeowX 设置，连着就重新套用配置（规则在 patchRawConfig 里经前置规则插进去）。
void updateCustomRules(WidgetRef ref, List<MeowCustomRule> Function(List<MeowCustomRule> rules) change) {
  ref.read(meowSettingProvider.notifier).updateState((s) => s.copyWith(customRules: change(s.customRules)));
  if (ref.read(isRunningProvider)) globalState.appController.applyProfileDebounce(silence: true);
}

/// 删掉一条本地规则，同步状态不再留。[askRemote]（本地规则页、编辑框里删）：这条已经同步到主控的话问一句要不要也从主控删，
/// 选是就立刻发一次只带 `remove` 的同步。
Future<void> removeCustomRule(BuildContext context, WidgetRef ref, MeowCustomRule rule, {bool askRemote = false}) async {
  final id = customRuleId(rule);
  final synced = ref.read(localRulesSyncProvider).state.isSynced(rule, ref.read(localRulesScopeProvider));
  final sync = ref.read(localRulesSyncProvider.notifier);
  updateCustomRules(ref, (list) => [
    for (final r in list)
      if (customRuleId(r) != id) r,
  ]);
  sync.forget(id);
  if (!askRemote || !synced || !context.mounted) return;
  final remote = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final t = LocalRulesText.of(ctx);
      return AlertDialog(
        scrollable: true,
        title: Text(t.removeRemoteTitle(rule.value)),
        content: Text(t.removeRemoteNote),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(t.removeLocalOnly)),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(t.removeRemoteConfirm)),
        ],
      );
    },
  );
  if (remote != true) return;
  final failure = await sync.removeRemote(rule);
  if (failure == null || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      final t = LocalRulesText.of(ctx);
      return AlertDialog(
        scrollable: true,
        title: Text(t.removeRemoteFailed),
        content: Text(t.failure(failure)),
        actions: [FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(t.ok))],
      );
    },
  );
}

/// 「我的 › 设置 › 本地规则」（原「自定义规则」）：域名（或 IP）走直连 / 代理（跟随主代理组或指定组）/ 拒绝。
/// 列表顺序即优先级，点一条编辑，× 删除；可以同步到主控（规格 MeowX 仓库 Design/local-rules.md）。
/// 文案走 [LocalRulesText]（arb：简体 / 繁体 / 英文）。
class CustomRulesPage extends ConsumerWidget {
  const CustomRulesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = LocalRulesText.of(context);
    final rules = ref.watch(meowSettingProvider.select((s) => s.customRules));
    final group = ref.watch(mainProxyGroupProvider);
    final groups = ref.watch(proxyGroupsProvider);
    final scope = ref.watch(localRulesScopeProvider);
    final syncState = ref.watch(localRulesSyncProvider.select((s) => s.state));
    return MeSubPage.list(
      title: t.title,
      actions: [
        RoundGlassButton(
          icon: Icons.add_rounded,
          filled: true,
          tooltip: t.addRule,
          onTap: rules.length >= overridesLimit ? null : () => showCustomRuleEditor(context, ref),
        ),
      ],
      children: [
        MeSection(children: [_SyncRow(rules: rules)]),
        MeCaption(t.uploadNote),
        MeSection(
          title: t.added('${rules.length}'),
          children: [
            if (rules.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                child: Text(t.empty, style: TextStyle(fontSize: MeowFont.footnote, color: context.mm.t2)),
              ),
            for (final (i, r) in rules.indexed)
              _RuleRow(
                rule: r,
                shown: t.display(r, mainGroup: group, groups: groups.all),
                synced: syncState.isSynced(r, scope),
                onTap: () => showCustomRuleEditor(context, ref, index: i),
                onDelete: () => removeCustomRule(context, ref, r, askRemote: true),
              ),
          ],
        ),
        MeCaption(t.listNote),
      ],
    );
  }
}

/// 「同步到主控…」那一行：能同步时带未同步条数、点了进预览页；不能同步时灰着写原因。
class _SyncRow extends ConsumerWidget {
  const _SyncRow({required this.rules});
  final List<MeowCustomRule> rules;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mm = context.mm;
    final t = LocalRulesText.of(context);
    final target = ref.watch(localRulesAvailabilityProvider.select((a) => a.target));
    final reason = ref.watch(localRulesAvailabilityProvider.select((a) => a.reason));
    if (target == null) {
      return Opacity(
        opacity: 0.6,
        child: MeRow(
          leading: Icon(Icons.arrow_circle_up_rounded, color: mm.t2),
          label: t.syncTitle,
          subtitle: reason == null ? null : t.unavailable(reason),
          subtitleMaxLines: null,
        ),
      );
    }
    final pending = ref.watch(localRulesSyncProvider.select((s) => s.state.unsyncedCount(rules, target.scope)));
    return Opacity(
      opacity: rules.isEmpty ? 0.6 : 1,
      child: MeRow(
        leading: Icon(Icons.arrow_circle_up_rounded, color: mm.accent),
        label: t.syncEntry,
        subtitle: pending == 0 ? t.allSynced(target.name) : t.pending('$pending', target.name),
        subtitleMaxLines: 1,
        chevron: true,
        onTap: rules.isEmpty ? null : () => mePush(context, LocalRulesSyncPage(rules: rules)),
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.rule, required this.shown, required this.synced, required this.onTap, required this.onDelete});
  final MeowCustomRule rule;
  final LocalRuleDisplay shown;
  final bool synced;
  final VoidCallback onTap, onDelete;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    final t = LocalRulesText.of(context);
    final active = shown.inactiveReason == null;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 2, 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 窄屏上先保域名，去向放不下再截
                      Expanded(
                        child: Text(
                          rule.value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: MeowFont.mono(size: MeowFont.subheadline, color: mm.t1),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 132),
                        child: Text(
                          shown.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: MeowFont.footnote,
                            fontWeight: FontWeight.w600,
                            color: active ? actionColor(mm, rule.action) : mm.t2,
                            decoration: active ? null : TextDecoration.lineThrough,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${t.match(rule.match)} · '),
                        TextSpan(text: synced ? t.synced : t.notSynced, style: TextStyle(color: synced ? mm.good : mm.t2)),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MeowFont.footnote, color: mm.t2),
                  ),
                  if (!active) Text(shown.inactiveReason!, style: TextStyle(fontSize: MeowFont.caption, color: mm.slow)),
                ],
              ),
            ),
            IconButton(
              tooltip: t.delete,
              icon: Icon(Icons.close_rounded, size: 18, color: mm.t2),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

/// 动作的字色：直连绿、拒绝红、代理用强调色（同连接列表里出站的配色）。
Color actionColor(MeowTokens mm, MeowRuleAction action) => switch (action) {
  MeowRuleAction.direct => mm.good,
  MeowRuleAction.reject => mm.slow,
  MeowRuleAction.proxy => mm.accent,
};

/// 「代理」的组菜单：最上面「跟随主代理组（…）」（值是空串），下面「指定代理组」一组。[chosen]：现在选的组，
/// null = 跟随主代理组；[checked] 为假时哪一项都不打勾（连接详情里当前规则还不是「代理」）。
/// [chosen] 不在 [groups] 里（这条规则原来指定的组已经不在当前订阅）时照样列出来，免得一打开就被悄悄改掉。
List<MeowMenuEntry<String>> proxyGroupMenuEntries(
  LocalRulesText t, {
  required String? mainGroup,
  required List<String> groups,
  required String? chosen,
  bool checked = true,
}) => [
  MeowMenuItem('', t.followMainOf(mainGroup), checked: checked && chosen == null),
  // 订阅里没有可选的组、这条规则也没指定组：只有「跟随主代理组」一项，不画空的小标题
  if (groups.isNotEmpty || chosen != null) MeowMenuCaption(t.chooseGroup),
  for (final g in groups) MeowMenuItem(g, g, checked: checked && chosen == g),
  if (chosen != null && !groups.contains(chosen)) MeowMenuItem(chosen, t.notInSubscription(chosen), checked: checked),
];

/// 编辑框内容的宽度。AlertDialog 用固有宽度排版，而分段（[MeowSegment]）里有 LayoutBuilder、报不出固有宽度：
/// 屏宽超过 360（对话框的宽度不再被上下限钉死）时 debug 包会抛「LayoutBuilder does not support returning intrinsic
/// dimensions」。给内容定宽，固有宽度就不再往里问；窄屏上照旧被对话框的上限压到屏宽 − 80。
const customRuleEditorWidth = 400.0;

/// 新增（[index] 为空）或编辑第 [index] 条：域名（可直接粘贴网址，保存时规范化）+ 匹配方式 + 动作（「代理」再选组）。
/// 输入的是 IP 时自动按 IP 匹配。文字逐字同 MeowX 的 `CustomRuleEditor`。编辑时底部有「删除规则」
/// （已同步到主控的同样问要不要也从主控删）。[context] 是打开它的那一页：删除后的询问弹在那一页上。
Future<void> showCustomRuleEditor(BuildContext context, WidgetRef ref, {int? index}) async {
  final existing = index == null ? null : ref.read(meowSettingProvider).customRules[index];
  final mainGroup = ref.read(mainProxyGroupProvider);
  final groups = ref.read(proxyGroupsProvider).selectable;
  final input = TextEditingController(text: existing?.value ?? '');
  var match = existing?.match == MeowRuleMatch.domain ? MeowRuleMatch.domain : MeowRuleMatch.suffix;
  var action = existing?.action ?? MeowRuleAction.direct;
  // null = 跟随主代理组
  var group = existing == null ? null : customRuleGroup(existing);
  String? err;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final mm = ctx.mm;
        final t = LocalRulesText.of(ctx);
        final isIp = normalizeCustomRuleHost(input.text)?.ip ?? false;
        final header = TextStyle(fontSize: MeowFont.caption, color: mm.t2);
        final note = TextStyle(fontSize: MeowFont.caption, color: mm.t2);

        void save() {
          final h = normalizeCustomRuleHost(input.text);
          if (h == null) {
            setState(() => err = t.invalidInput);
            return;
          }
          final rule = localRule(
            value: h.value,
            match: h.ip ? MeowRuleMatch.ip : (h.suffixHint ? MeowRuleMatch.suffix : match),
            action: action,
            group: group,
          );
          updateCustomRules(ref, (list) => index == null ? upsertCustomRule(list, rule) : replaceCustomRule(list, index, rule));
          Navigator.of(ctx).pop();
        }

        return AlertDialog(
          // 横屏弹键盘时高度不够：整体可滚，别把输入框压到按钮上
          scrollable: true,
          title: Text(existing == null ? t.addRule : t.editRule),
          content: SizedBox(
            width: customRuleEditorWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: input,
                  autofocus: existing == null,
                  autocorrect: false,
                  keyboardType: TextInputType.url,
                  onChanged: (_) => setState(() => err = null),
                  onSubmitted: (_) => save(),
                  decoration: InputDecoration(hintText: t.inputHint, hintMaxLines: 2, errorText: err, errorMaxLines: 3),
                ),
                const SizedBox(height: 6),
                Text(t.inputNote, style: note),
                const SizedBox(height: 14),
                Text(t.matchType, style: header),
                const SizedBox(height: 6),
                if (isIp)
                  Text(t.inputIsIp, style: TextStyle(fontSize: MeowFont.footnote, color: mm.t1))
                else ...[
                  MeowSegment<MeowRuleMatch>(
                    height: 38,
                    fontSize: 13,
                    onCard: true,
                    // 顺序同 MeowX：「含子域名」在前（缺省选它）、「仅此域名」在后
                    items: [for (final m in const [MeowRuleMatch.suffix, MeowRuleMatch.domain]) (m, t.match(m))],
                    value: match,
                    onChanged: (v) => setState(() => match = v),
                  ),
                  const SizedBox(height: 6),
                  Text(match == MeowRuleMatch.suffix ? t.suffixNote : t.domainNote, style: note),
                ],
                const SizedBox(height: 14),
                Text(t.actionHeader, style: header),
                const SizedBox(height: 6),
                MeowSegment<MeowRuleAction>(
                  height: 38,
                  fontSize: 13,
                  onCard: true,
                  items: [for (final a in MeowRuleAction.values) (a, t.action(a))],
                  value: action,
                  onChanged: (v) => setState(() => action = v),
                ),
                if (action == MeowRuleAction.proxy) ...[
                  const SizedBox(height: 14),
                  Text(t.proxyGroup, style: header),
                  const SizedBox(height: 6),
                  MeowMenuButton<String>(
                    fromRadius: 12,
                    onSelected: (v) => setState(() => group = v.isEmpty ? null : v),
                    entries: () => proxyGroupMenuEntries(t, mainGroup: mainGroup, groups: groups, chosen: group),
                    builder: (_, open) => _GroupField(
                      label: group == null
                          ? t.followMainOf(mainGroup)
                          : (groups.contains(group) ? group! : t.notInSubscription(group!)),
                      onTap: open,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(t.groupNote, style: note),
                ],
                if (existing != null) ...[
                  const SizedBox(height: 14),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: mm.slow),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      // 这期间列表可能变了（连着时别处也能改）：按身份删，不按打开时的下标
                      removeCustomRule(context, ref, existing, askRemote: true);
                    },
                    child: Text(t.deleteRule),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(t.cancel)),
            FilledButton(onPressed: input.text.trim().isEmpty ? null : save, child: Text(t.save)),
          ],
        );
      },
    ),
  );
}

/// 编辑框里「代理组」那一栏：现在选的组 + 向下的小箭头，点开组菜单。
class _GroupField extends StatelessWidget {
  const _GroupField({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MeowFont.footnote, fontWeight: FontWeight.w600, color: cs.onSurface),
                ),
              ),
              Icon(Icons.expand_more_rounded, size: 20, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
