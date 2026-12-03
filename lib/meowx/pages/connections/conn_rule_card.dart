import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/models/meow.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/custom_rules.dart';
import '../../state/meow_settings.dart';
import '../../state/overrides.dart';
import '../../theme/m3.dart';
import '../../theme/card_surface.dart';
import '../../theme/morph_menu.dart';
import '../../theme/tokens.dart';
import '../../theme/widgets.dart';
import '../settings/custom_rules_page.dart';
import '../settings/local_rules_text.dart';

/// 连接详情里的「这个域名走：直连 / 代理 ▾ / 拒绝」：一点就加一条本地规则（同「我的 › 设置 › 本地规则」），
/// 放到列表最前，前面有更宽的规则也压得住。「代理」点开是代理组菜单：跟随主代理组，或指定一个组（已是代理时再点 = 改组），
/// 选一项立刻保存（规格 MeowX 仓库 Design/local-rules.md）。有域名时可选「仅此域名 / 含子域名」（默认含子域名）；
/// 连接只有 IP 时按这个 IP 加（IP-CIDR /32、/128）。已有规则命中这条连接时显示出来，可删除；按钮只在它就是生效的那条时高亮。
class ConnRuleCard extends ConsumerStatefulWidget {
  const ConnRuleCard({super.key, required this.host, required this.ip});

  /// 连接的域名（没有就是空）与目标 IP（没有可用的域名时按 IP 加规则）
  final String host, ip;

  @override
  ConsumerState<ConnRuleCard> createState() => _ConnRuleCardState();
}

class _ConnRuleCardState extends ConsumerState<ConnRuleCard> {
  /// 规范化后的目标：有域名用域名，否则用 IP；都不合法 = null（不显示这张卡）
  CustomRuleHost? get _target =>
      normalizeCustomRuleHost(widget.host) ?? (widget.ip.isEmpty ? null : normalizeCustomRuleHost(widget.ip));

  late var _match = _initialMatch();

  /// 满 1000 条时点了新增：说明那一行换成「最多 1000 条」
  bool _limitHit = false;

  /// 生效的规则正是本域名的「仅此域名」那条就停在那一档，否则默认含子域名
  MeowRuleMatch _initialMatch() {
    final t = _target;
    if (t == null || t.ip) return MeowRuleMatch.suffix;
    final current = customRuleFor(ref.read(meowSettingProvider).customRules, host: t.value);
    return current != null && current.value == t.value && current.match == MeowRuleMatch.domain
        ? MeowRuleMatch.domain
        : MeowRuleMatch.suffix;
  }

  @override
  Widget build(BuildContext context) {
    final t = _target;
    if (t == null) return const SizedBox.shrink();
    final mm = context.mm;
    final text = LocalRulesText.of(context);
    final rules = ref.watch(meowSettingProvider.select((s) => s.customRules));
    final group = ref.watch(mainProxyGroupProvider);
    final groups = ref.watch(proxyGroupsProvider);
    final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
    final match = t.ip ? MeowRuleMatch.ip : _match;
    final exact = rules.where((r) => r.value == t.value && r.match == match).firstOrNull;
    // 域名连接只按域名找（同 iOS）：自定义的 IP 规则是 no-resolve，域名连接匹配时多半还没有目标 IP（fake-ip、
    // 系统代理入站），详情里的目标 IP 是之后的订阅规则解析出来的，拿它比会把没命中的 IP 规则当成「当前规则」
    final current = t.ip ? customRuleFor(rules, host: '', ip: t.value) : customRuleFor(rules, host: t.value);

    // 只在这一条就是生效的规则时高亮：同值同匹配方式的规则被前面更宽的规则挡住时不算
    bool on(MeowRuleAction a) => current != null && current.value == t.value && current.match == match && current.action == a;
    // 现在生效的「代理」规则指定的组（null = 跟随主代理组，或当前规则不是这一条的「代理」）
    final chosen = on(MeowRuleAction.proxy) ? current?.group : null;

    void apply(MeowRuleAction action, [String? toGroup]) {
      if (exact == null && rules.length >= overridesLimit) {
        setState(() => _limitHit = true);
        return;
      }
      if (_limitHit) setState(() => _limitHit = false);
      updateCustomRules(
        ref,
        (list) => promoteCustomRule(list, localRule(value: t.value, match: match, action: action, group: toGroup)),
      );
    }

    return MeowCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      radius: BorderRadius.circular(MeowShape.lInc + 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t.ip ? text.routeIp : text.routeDomain,
            style: TextStyle(fontSize: MeowFont.footnote, fontWeight: FontWeight.w700, color: context.cs.primary),
          ),
          const SizedBox(height: 2),
          Text(
            t.value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: MeowFont.mono(size: MeowFont.footnote, weight: FontWeight.w600, color: mm.t1),
          ),
          if (!t.ip) ...[
            const SizedBox(height: 8),
            MeowSegment<MeowRuleMatch>(
              height: 40,
              onCard: true,
              // 顺序同 MeowX：「含子域名」在前（缺省选它）、「仅此域名」在后
              items: [for (final m in const [MeowRuleMatch.suffix, MeowRuleMatch.domain]) (m, text.match(m))],
              value: _match,
              onChanged: (v) => setState(() => _match = v),
            ),
          ],
          const SizedBox(height: 8),
          // 三个钮一样高（「代理」多一行小字）
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, a) in const [MeowRuleAction.direct, MeowRuleAction.proxy, MeowRuleAction.reject].indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: a == MeowRuleAction.proxy && groups.selectable.isNotEmpty
                        // 代理：点开选组（已是代理时再点 = 改组），选一项立刻保存
                        ? MeowMenuButton<String>(
                            onSelected: (g) => apply(a, g),
                            entries: () => proxyGroupMenuEntries(
                              text,
                              mainGroup: group,
                              groups: groups.selectable,
                              chosen: chosen,
                              checked: on(a),
                            ),
                            builder: (_, open) => _ActionButton(
                              label: text.action(a),
                              subtitle: chosen ?? group ?? text.noGroup,
                              menu: true,
                              color: actionColor(mm, a),
                              selected: on(a),
                              onTap: open,
                            ),
                          )
                        : _ActionButton(
                            label: text.action(a),
                            subtitle: a == MeowRuleAction.proxy ? (group ?? text.noGroup) : null,
                            color: actionColor(mm, a),
                            selected: on(a),
                            onTap: () => apply(a),
                          ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          if (current != null)
            _CurrentRule(
              rule: current,
              shown: text.display(current, mainGroup: group, groups: groups.all),
              onDelete: () {
                if (_limitHit) setState(() => _limitHit = false);
                removeCustomRule(context, ref, current);
              },
            )
          else
            Text(text.none, style: TextStyle(fontSize: MeowFont.caption, color: mm.t2)),
          const SizedBox(height: 6),
          Text(
            // 全局 / 直连模式下内核根本不看本地规则：直说，免得以为点了没反应
            _limitHit ? text.limit('$overridesLimit') : (text.otherModeOf(mode) ?? text.ruleModeNote),
            style: TextStyle(fontSize: MeowFont.caption, color: _limitHit || mode != Mode.rule ? mm.slow : mm.t2),
          ),
        ],
      ),
    );
  }
}

/// 「当前规则 X → 去向」一行，带删除；不生效时去向是灰的，下面一行写原因。
class _CurrentRule extends StatelessWidget {
  const _CurrentRule({required this.rule, required this.shown, required this.onDelete});
  final MeowCustomRule rule;
  final LocalRuleDisplay shown;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    final t = LocalRulesText.of(context);
    final active = shown.inactiveReason == null;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.current, style: TextStyle(fontSize: MeowFont.caption2, color: mm.t2)),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: customRuleText(rule), style: MeowFont.mono(size: MeowFont.caption, color: mm.t1)),
                    TextSpan(
                      text: ' → ${shown.text}',
                      style: TextStyle(
                        fontSize: MeowFont.caption,
                        fontWeight: FontWeight.w600,
                        color: active ? actionColor(mm, rule.action) : mm.t2,
                      ),
                    ),
                  ],
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              if (!active) Text(shown.inactiveReason!, style: TextStyle(fontSize: MeowFont.caption2, color: mm.slow)),
            ],
          ),
        ),
        IconButton(
          tooltip: t.deleteRule,
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.delete_outline_rounded, size: 18, color: mm.slow),
          onPressed: onDelete,
        ),
      ],
    );
  }
}

/// 动作按钮：一律胶囊（同 iOS；2026-11-20 以前没选是圆角 12、选中才变胶囊）。没选 = surfaceContainerHigh 底、动作色的字；选中 = 主色实心。
/// [subtitle]：「代理」下面那行小字 = 实际要走的组；[menu]：标题后面带一个向下的小箭头（点开是代理组菜单）。
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    this.subtitle,
    this.menu = false,
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final String? subtitle;
  final bool menu;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final fg = selected ? cs.onPrimary : color;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? cs.primary : cs.surfaceContainerHigh,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: fg),
                      ),
                    ),
                    if (menu) Icon(Icons.expand_more_rounded, size: 16, color: fg),
                  ],
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: MeowFont.caption2,
                      color: selected ? cs.onPrimary.withValues(alpha: 0.85) : context.mm.t2,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
