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

/// 删掉一条本地规则，同步状态不再留。[askRemote]（本地规则页里删）：这条已经同步到主控的话问一句要不要也从主控删，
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
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text('「${rule.value}」已经同步到主控，也从主控删掉吗？'),
      content: const Text('不删的话，订阅里仍会带着这条规则。'),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('只删本机')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('从主控删掉')),
      ],
    ),
  );
  if (remote != true) return;
  final error = await sync.removeRemote(rule);
  if (error == null || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('没能从主控删掉'),
      content: Text(error),
      actions: [FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('好'))],
    ),
  );
}

/// 「我的 › 设置 › 本地规则」（原「自定义规则」）：域名（或 IP）走直连 / 代理（跟随主代理组或指定组）/ 拒绝。
/// 列表顺序即优先级，点一条编辑，× 删除；可以同步到主控（规格 MeowX 仓库 Design/local-rules.md）。
class CustomRulesPage extends ConsumerWidget {
  const CustomRulesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(meowSettingProvider.select((s) => s.customRules));
    final group = ref.watch(mainProxyGroupProvider);
    final groups = ref.watch(proxyGroupsProvider);
    final scope = ref.watch(localRulesScopeProvider);
    final syncState = ref.watch(localRulesSyncProvider.select((s) => s.state));
    return MeSubPage.list(
      title: '本地规则',
      actions: [
        RoundGlassButton(
          icon: Icons.add_rounded,
          filled: true,
          tooltip: '添加',
          onTap: rules.length >= overridesLimit ? null : () => showCustomRuleEditor(context, ref),
        ),
      ],
      children: [
        MeSection(children: [_SyncRow(rules: rules)]),
        const MeCaption('只上传：把本机的规则写进当前订阅（管理员在订阅关联了模板时同时写进模板），按域名合并，别的设备传的保留。先预览、确认后才写入。'),
        MeSection(
          title: '已添加（${rules.length}）',
          children: [
            if (rules.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                child: Text('尚未添加', style: TextStyle(fontSize: MeowFont.footnote, color: context.mm.t2)),
              ),
            for (final (i, r) in rules.indexed)
              _RuleRow(
                rule: r,
                shown: customRuleDisplay(r, mainGroup: group, groups: groups.all),
                synced: syncState.isSynced(r, scope),
                onTap: () => showCustomRuleEditor(context, ref, index: i),
                onDelete: () => removeCustomRule(context, ref, r, askRemote: true),
              ),
          ],
        ),
        const MeCaption(
          '只在规则模式下生效，排在订阅规则之前；从上往下匹配，新加的在最前。「代理」可以跟随订阅的主代理组，也可以指定一个代理组；'
          '指定的组不在当前订阅里时这条暂不生效。连接中即时生效，已建立的连接不受影响。也可以在「动态」里点开一条连接直接设置。',
        ),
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
    final target = ref.watch(localRulesAvailabilityProvider.select((a) => a.target));
    final reason = ref.watch(localRulesAvailabilityProvider.select((a) => a.reason));
    if (target == null) {
      return Opacity(
        opacity: 0.6,
        child: MeRow(
          leading: Icon(Icons.arrow_circle_up_rounded, color: mm.t2),
          label: '同步到主控',
          subtitle: reason,
          subtitleMaxLines: null,
        ),
      );
    }
    final pending = ref.watch(localRulesSyncProvider.select((s) => s.state.unsyncedCount(rules, target.scope)));
    return Opacity(
      opacity: rules.isEmpty ? 0.6 : 1,
      child: MeRow(
        leading: Icon(Icons.arrow_circle_up_rounded, color: mm.accent),
        label: '同步到主控…',
        subtitle: pending == 0 ? '都已同步到「${target.name}」' : '$pending 条未同步 · 写进「${target.name}」',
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
                        TextSpan(text: '${rule.match.label} · '),
                        TextSpan(text: synced ? '已同步' : '未同步', style: TextStyle(color: synced ? mm.good : mm.t2)),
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
              tooltip: '删除',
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

/// 「跟随主代理组（节点选择）」；没有主代理组时括号里是「—」。
String followMainGroupLabel(String? mainGroup) => '跟随主代理组（${mainGroup ?? '—'}）';

/// 「代理」的组菜单：最上面「跟随主代理组（…）」（值是空串），下面「指定代理组」一组。[chosen]：现在选的组，
/// null = 跟随主代理组；[checked] 为假时哪一项都不打勾（连接详情里当前规则还不是「代理」）。
/// [chosen] 不在 [groups] 里（这条规则原来指定的组已经不在当前订阅）时照样列出来，免得一打开就被悄悄改掉。
List<MeowMenuEntry<String>> proxyGroupMenuEntries({
  required String? mainGroup,
  required List<String> groups,
  required String? chosen,
  bool checked = true,
}) => [
  MeowMenuItem('', followMainGroupLabel(mainGroup), checked: checked && chosen == null),
  const MeowMenuCaption('指定代理组'),
  for (final g in groups) MeowMenuItem(g, g, checked: checked && chosen == g),
  if (chosen != null && !groups.contains(chosen)) MeowMenuItem(chosen, '$chosen（不在当前订阅）', checked: checked),
];

/// 新增（[index] 为空）或编辑第 [index] 条。域名输入可以是整条链接，保存时规范化；输入的是 IP 时匹配方式固定为 IP。
/// 动作选「代理」时多一行「代理组」：跟随主代理组，或指定一个组。
Future<void> showCustomRuleEditor(BuildContext context, WidgetRef ref, {int? index}) async {
  final existing = index == null ? null : ref.read(meowSettingProvider).customRules[index];
  final mainGroup = ref.read(mainProxyGroupProvider);
  final groups = ref.read(proxyGroupsProvider).selectable;
  final input = TextEditingController(text: existing?.value ?? '');
  var match = existing?.match == MeowRuleMatch.domain ? MeowRuleMatch.domain : MeowRuleMatch.suffix;
  var action = existing?.action ?? MeowRuleAction.direct;
  // null = 跟随主代理组
  var group = existing?.action == MeowRuleAction.proxy ? existing?.group : null;
  String? err;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final mm = ctx.mm;
        final isIp = normalizeCustomRuleHost(input.text)?.ip ?? false;
        final pickGroup = action == MeowRuleAction.proxy && (groups.isNotEmpty || group != null);
        return AlertDialog(
          // 横屏弹键盘时高度不够：整体可滚，别把输入框压到按钮上
          scrollable: true,
          title: Text(existing == null ? '添加规则' : '编辑规则'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: input,
                autofocus: existing == null,
                autocorrect: false,
                keyboardType: TextInputType.url,
                onChanged: (_) => setState(() => err = null),
                decoration: InputDecoration(
                  labelText: '域名或 IP',
                  hintText: 'example.com、https://www.example.com/a',
                  hintMaxLines: 2,
                  errorText: err,
                  errorMaxLines: 3,
                ),
              ),
              const SizedBox(height: 14),
              Text('匹配', style: TextStyle(fontSize: MeowFont.caption, color: mm.t2)),
              const SizedBox(height: 6),
              if (isIp)
                Text('IP（只匹配这一个地址）', style: TextStyle(fontSize: MeowFont.footnote, color: mm.t1))
              else
                MeowSegment<MeowRuleMatch>(
                  height: 38,
                  fontSize: 13,
                  onCard: true,
                  items: [for (final m in const [MeowRuleMatch.domain, MeowRuleMatch.suffix]) (m, m.label)],
                  value: match,
                  onChanged: (v) => setState(() => match = v),
                ),
              const SizedBox(height: 14),
              Text('动作', style: TextStyle(fontSize: MeowFont.caption, color: mm.t2)),
              const SizedBox(height: 6),
              MeowSegment<MeowRuleAction>(
                height: 38,
                fontSize: 13,
                onCard: true,
                items: [for (final a in MeowRuleAction.values) (a, a.label)],
                value: action,
                onChanged: (v) => setState(() => action = v),
              ),
              if (pickGroup) ...[
                const SizedBox(height: 14),
                Text('代理组', style: TextStyle(fontSize: MeowFont.caption, color: mm.t2)),
                const SizedBox(height: 6),
                MeowMenuButton<String>(
                  fromRadius: 12,
                  onSelected: (v) => setState(() => group = v.isEmpty ? null : v),
                  entries: () => proxyGroupMenuEntries(mainGroup: mainGroup, groups: groups, chosen: group),
                  builder: (_, open) => _GroupField(
                    label: group == null
                        ? followMainGroupLabel(mainGroup)
                        : (groups.contains(group) ? group! : '$group（不在当前订阅）'),
                    onTap: open,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '跟随主代理组：订阅里兜底规则指向的那个组，换订阅后自动跟着变。指定的组不在当前订阅里时这条规则暂不生效。',
                  style: TextStyle(fontSize: MeowFont.caption, color: mm.t2),
                ),
              ] else if (mainGroup == null) ...[
                const SizedBox(height: 6),
                Text('订阅里没有代理组：「代理」规则不生效，按订阅规则走', style: TextStyle(fontSize: MeowFont.caption, color: mm.t2)),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
            FilledButton(
              onPressed: () {
                final h = normalizeCustomRuleHost(input.text);
                if (h == null) {
                  setState(() => err = customRuleHostInvalidMessage);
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
              },
              child: Text(existing == null ? '添加' : '保存'),
            ),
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
