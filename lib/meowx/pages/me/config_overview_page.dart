import 'dart:async';

import 'package:bett_box/clash/clash.dart';
import 'package:bett_box/common/common.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/meowx/pages/editor/editor_page.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:bett_box/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/direct_profile.dart';
import '../../config/meow_patch.dart';
import '../../state/connection.dart';
import '../../state/format.dart';
import '../../state/meow_settings.dart';
import '../../state/rule_sets.dart';
import '../../state/status.dart';
import '../../theme/m3.dart';
import '../../theme/m3_kit.dart';
import '../../theme/morph_menu.dart';
import '../../theme/tokens.dart';
import '../settings/custom_rules_page.dart';
import 'me_kit.dart';

/// 只读查看一份配置文件的原文（配置总览右上角；非当前档的「查看配置」直接进这里）。
Future<void> showProfileText(BuildContext context, Profile p) async {
  final content = await (await p.getFile()).readAsString();
  await ensureEditorRuntime(); // 编辑器的 Rust 库按需加载，进页面前等它就绪
  if (!context.mounted) return;
  await BaseNavigator.push<String>(context, EditorPage(title: p.label ?? p.id, content: content, readOnly: true), maintainState: false);
}

/// 内核里规则集的键：Go 内核按名字找
String _providerKey(String name) => name;

/// 配置总览（「我的 › 订阅 › 查看配置」，当前档）：配置文件卡（名称、上次更新、到期、用量、更新）→ 策略组 / 节点 / 规则 / 规则集
/// 四个数 → 出站模式、DNS 模式、本地规则 → 规则集（汇总、按类型筛、逐个或全部更新、拷贝链接）。原文在右上角。
/// 内容同 iOS 的配置总览（MeowX 仓库 ConfigOverviewSheet.swift），版式按 M3：窄屏一列；宽屏（≥ 900）左栏概况、右栏规则集带搜索。
/// 规则集的条数与更新时间取内核 getExternalProviders（更新时间 = 缓存文件修改时间），类型 / 格式 / 间隔取配置。
class ConfigOverviewPage extends ConsumerStatefulWidget {
  const ConfigOverviewPage({super.key});

  @override
  ConsumerState<ConfigOverviewPage> createState() => _ConfigOverviewPageState();
}

class _ConfigOverviewPageState extends ConsumerState<ConfigOverviewPage> {
  RuleSetKind? _kind;
  String _search = '';

  /// 更新完的一句结果，几秒后收起
  String? _notice;
  Timer? _noticeTimer;

  /// 「N 分钟前」与「已过期」随时间变：开着页面时每 30 秒重画一次
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // 进页面读一次内核的规则集状态（底层只在载入配置时读过）
    Future.microtask(() => globalState.appController.updateProviders());
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  void _show(String text) {
    if (!mounted) return;
    setState(() => _notice = text);
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  /// 更新一批规则集（单个 / 全部远程的）；失败原因只记在内存里。返回失败了几个。
  Future<int> _update(List<String> names) async {
    final updating = ref.read(ruleSetUpdatingProvider.notifier);
    final failures = ref.read(ruleSetFailuresProvider.notifier);
    updating.update((s) => {...s, ...names});
    var failed = 0;
    try {
      await Future.wait(
        names.map((name) async {
          String message;
          try {
            message = await clashCore.updateExternalProvider(providerName: _providerKey(name));
          } catch (e) {
            message = '$e';
          }
          if (message.isEmpty) {
            failures.update((m) => Map.of(m)..remove(name));
          } else {
            failed++;
            failures.update((m) => {...m, name: (message, DateTime.now())});
          }
          updating.update((s) => Set.of(s)..remove(name));
        }),
      );
    } finally {
      updating.update((s) => Set.of(s)..removeAll(names));
      await globalState.appController.updateProviders();
    }
    return failed;
  }

  Future<void> _updateAll(List<RuleSetInfo> items) async {
    final names = [
      for (final i in items)
        if (i.remote) i.name,
    ];
    if (names.isEmpty) return;
    final failed = await _update(names);
    _show(failed == 0 ? '${names.length} 个规则集已更新' : '$failed 个更新失败，其余已更新');
  }

  Future<void> _rowTap(RuleSetInfo item, RuleSetState state, Rect anchor) async {
    if (!item.remote) {
      globalState.showNotifier(item.vehicle == 'inline' ? '「${item.name}」写在配置文件里，随配置文件更新' : '「${item.name}」是本地文件，不能在这里更新');
      return;
    }
    final action = await showMeowMenu<String>(
      context,
      anchor: anchor,
      width: 200,
      alignEnd: true,
      entries: [
        if (state != RuleSetState.updating) MeowMenuItem('update', '更新 ${item.name}'),
        if (item.url != null) const MeowMenuItem('copy', '拷贝链接'),
      ],
    );
    switch (action) {
      case 'update':
        final failed = await _update([item.name]);
        _show(failed == 0 ? '「${item.name}」已更新' : '「${item.name}」更新失败');
      case 'copy':
        await Clipboard.setData(ClipboardData(text: item.url!));
        globalState.showNotifier('已拷贝「${item.name}」的链接');
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider);
    final rawAsync = profile == null ? null : ref.watch(profileRawConfigProvider(profile.id));
    final raw = rawAsync?.value ?? const <String, dynamic>{};
    final loading = rawAsync?.isLoading ?? false;
    final providers = ref.watch(providersProvider);
    final core = <String, (int, DateTime)>{
      for (final p in providers)
        if (p.type == 'Rule') p.name: (p.count, p.updateAt),
    };
    final ruleSets = ruleSetsOf(raw, core);
    final updating = ref.watch(ruleSetUpdatingProvider);
    final failures = ref.watch(ruleSetFailuresProvider);
    final now = DateTime.now();
    final states = {
      for (final r in ruleSets) r.name: ruleSetState(r, updating: updating.contains(r.name), failedAt: failures[r.name]?.$2, now: now),
    };
    final providerNodes = providers.where((p) => p.type == 'Proxy').fold(0, (s, p) => s + p.count);
    // Go 内核给的原始配置里规则的键是 rule（mihomo RawConfig 的 json 标签），Rust 内核是 rules
    int? len(Object? v) => loading ? null : (v is List ? v.length : 0);
    final nodes = len(raw['proxies']);
    final stats = [
      (len(raw['proxy-groups']), '策略组'),
      (nodes == null ? null : nodes + providerNodes, '节点'),
      (len(raw['rules'] ?? raw['rule']), '规则'),
      (loading ? null : ruleSets.length, '规则集'),
    ];

    final rules = _RuleSetsSection(
      items: ruleSets,
      states: states,
      failures: failures,
      kind: _kind,
      search: _search,
      notice: _notice,
      onKind: (k) => setState(() => _kind = k),
      onSearch: (q) => setState(() => _search = q),
      onUpdateAll: updating.isEmpty ? () => _updateAll(ruleSets) : null,
      busyAll: updating.isNotEmpty,
      onRowTap: _rowTap,
    );
    final rawButton = M3IconButton(
      icon: Icons.description_outlined,
      tooltip: '查看原文',
      onPressed: profile == null ? null : () => showProfileText(context, profile),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900) {
          return MeSubPage.list(
            title: '配置总览',
            actions: [rawButton],
            children: [
              _ProfileCard(profile: profile),
              _StatsCard(stats: stats),
              const _SettingsSection(),
              rules,
            ],
          );
        }
        // 宽屏：左栏概况、右栏规则集（各自滚动）
        final bottom = 24 + MediaQuery.paddingOf(context).bottom;
        return MeSubPage(
          title: '配置总览',
          actions: [rawButton],
          contentMaxWidth: 1180,
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 360,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16, 4, 8, bottom),
                  children: [
                    _ProfileCard(profile: profile),
                    const SizedBox(height: 12),
                    _StatsCard(stats: stats, grid: true),
                    const SizedBox(height: 12),
                    const _SettingsSection(),
                  ],
                ),
              ),
              Expanded(
                child: ListView(padding: EdgeInsets.fromLTRB(8, 4, 16, bottom), children: [rules.wide()]),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 当前配置文件：名称、上次更新 · 到期、更新按钮；来源给了总量时下面是已用 / 总量、剩余与波浪进度条。
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.profile});

  final Profile? profile;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final p = profile;
    final fg = cs.onSecondaryContainer;
    final direct = p != null && isDirectProfile(p.id);
    final info = p?.subscriptionInfo;
    final used = (info?.upload ?? 0) + (info?.download ?? 0);
    final total = info?.total ?? 0;
    final expire = info?.expire ?? 0;
    // 来源没给用量 / 到期就不显示（同「我的」与 iOS）；缺 subscription-userinfo 时底层也给全 0 的 SubscriptionInfo
    final hasUsage = p != null && !direct && info != null && (total > 0 || used > 0 || expire > 0);
    final meta = p == null
        ? '还没有配置文件'
        : direct
        ? '未使用配置文件，流量全部直连'
        : [
            if (p.lastUpdateDate != null) '${fmtRelative(p.lastUpdateDate!)}更新',
            if (hasUsage)
              expire <= 0 || isPermanentExpire(expire) ? '长期有效' : '${fmtDate(DateTime.fromMillisecondsSinceEpoch(expire * 1000))} 到期',
          ].join(' · ');
    final frac = total > 0 ? (used / total).clamp(0.0, 1.0) : 0.0;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
      decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(MeowShape.xl)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p == null ? '配置文件' : (direct ? '直连' : p.label ?? p.id),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MeowFont.title2, fontWeight: FontWeight.w800, color: fg),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        meta,
                        style: TextStyle(fontSize: MeowFont.caption, color: fg.withValues(alpha: 0.8)),
                      ),
                    ],
                  ],
                ),
              ),
              if (p != null && p.url.isNotEmpty) ...[const SizedBox(width: 8), _RefreshButton(profile: p)],
            ],
          ),
          if (hasUsage && total > 0) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // 窄栏（宽屏左栏 / 大字号）里缩小已用与总量，「剩余」照常
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            fmtSize(used),
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: fg,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '/ ${fmtSize(total)}',
                            style: TextStyle(fontSize: MeowFont.subheadline, fontWeight: FontWeight.w600, color: fg.withValues(alpha: 0.7)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '剩余 ${fmtSize(total - used < 0 ? 0 : total - used)}',
                    style: TextStyle(fontSize: MeowFont.caption, color: fg.withValues(alpha: 0.8)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: M3WavyProgress(
                value: frac,
                color: frac > 0.9 ? cs.error : cs.primary,
                trackColor: fg.withValues(alpha: 0.2),
                height: 10,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 更新配置文件：更新中转圈（底层不标 isUpdating，按钮自己记）；失败弹一句原因
class _RefreshButton extends StatefulWidget {
  const _RefreshButton({required this.profile});

  final Profile profile;

  @override
  State<_RefreshButton> createState() => _RefreshButtonState();
}

class _RefreshButtonState extends State<_RefreshButton> {
  bool _busy = false;

  Future<void> _refresh() async {
    setState(() => _busy = true);
    try {
      await globalState.appController.updateProfile(widget.profile);
    } catch (e) {
      globalState.showNotifier('更新配置文件失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return IconButton.filled(
      tooltip: '更新配置文件',
      style: IconButton.styleFrom(backgroundColor: cs.surface, foregroundColor: cs.primary, fixedSize: const Size.square(48)),
      onPressed: _busy ? null : _refresh,
      icon: _busy
          ? SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary))
          : const Icon(Icons.refresh_rounded),
    );
  }
}

/// 策略组 / 节点 / 规则 / 规则集四个数（null = 还在读配置）；[grid] = 宽屏左栏的两行两列。
class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats, this.grid = false});

  final List<(int?, String)> stats;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    Widget cell((int?, String) s) => Expanded(
      child: Semantics(
        label: '${s.$2} ${s.$1 ?? ''}',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            children: [
              Text(
                s.$1?.toString() ?? '—',
                style: TextStyle(
                  fontSize: MeowFont.title2,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                s.$2,
                style: TextStyle(fontSize: MeowFont.caption, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
    final rows = grid ? [stats.sublist(0, 2), stats.sublist(2)] : [stats];
    return Material(
      color: cs.card,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (final r in rows) Row(children: [for (final s in r) cell(s)]),
          ],
        ),
      ),
    );
  }
}

/// 出站模式、DNS 模式（实际生效的）、本地规则入口
class _SettingsSection extends ConsumerWidget {
  const _SettingsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = context.cs;
    final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
    final dnsMode = ref.watch(meowSettingProvider.select((s) => s.dnsMode));
    final declared = ref.watch(declaredDnsModeProvider);
    final localRules = ref.watch(meowSettingProvider.select((s) => s.customRules.length));
    Widget icon(IconData i) => M3IconTile(icon: i, size: 36, bg: cs.surfaceContainerHighest, fg: cs.onSurfaceVariant);
    return MeSection(
      children: [
        MeRow(leading: icon(Icons.alt_route_rounded), label: '出站模式', value: modeLabel(mode)),
        MeRow(leading: icon(Icons.dns_outlined), label: 'DNS 模式', value: effectiveDnsMode(dnsMode, declared)),
        MeRow(
          leading: icon(Icons.playlist_add_rounded),
          label: '本地规则',
          value: '$localRules 条',
          chevron: true,
          onTap: () => mePush(context, const CustomRulesPage()),
        ),
      ],
    );
  }
}

/// 规则集：标题 + 全部更新、汇总（共几条 / 待更新 / 失败，刚更新完换成结果）、类型筛选（宽屏加搜索）、列表。
class _RuleSetsSection extends StatelessWidget {
  const _RuleSetsSection({
    required this.items,
    required this.states,
    required this.failures,
    required this.kind,
    required this.search,
    required this.notice,
    required this.onKind,
    required this.onSearch,
    required this.onUpdateAll,
    required this.busyAll,
    required this.onRowTap,
    this.isWide = false,
  });

  final List<RuleSetInfo> items;
  final Map<String, RuleSetState> states;
  final Map<String, (String, DateTime)> failures;
  final RuleSetKind? kind;
  final String search;
  final String? notice;
  final ValueChanged<RuleSetKind?> onKind;
  final ValueChanged<String> onSearch;
  final VoidCallback? onUpdateAll;
  final bool busyAll;
  final Future<void> Function(RuleSetInfo, RuleSetState, Rect) onRowTap;
  final bool isWide;

  _RuleSetsSection wide() => _RuleSetsSection(
    items: items,
    states: states,
    failures: failures,
    kind: kind,
    search: search,
    notice: notice,
    onKind: onKind,
    onSearch: onSearch,
    onUpdateAll: onUpdateAll,
    busyAll: busyAll,
    onRowTap: onRowTap,
    isWide: true,
  );

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final mm = context.mm;
    final q = isWide ? search.trim().toLowerCase() : '';
    final shown = [
      for (final i in items)
        if ((kind == null || i.kind == kind) && (q.isEmpty || i.name.toLowerCase().contains(q))) i,
    ];
    final pending = states.values.where((s) => s == RuleSetState.stale || s == RuleSetState.missing).length;
    final failed = states.values.where((s) => s == RuleSetState.failed).length;
    final total = items.fold(0, (s, i) => s + (i.count ?? 0));
    final maxCount = items.fold(1, (m, i) => (i.count ?? 0) > m ? i.count! : m);
    final hasRemote = items.any((i) => i.remote);
    final small = TextStyle(fontSize: MeowFont.caption, color: cs.onSurfaceVariant);

    Widget summaryItem(IconData icon, String text, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 3),
        Text(text, style: small.copyWith(color: color)),
      ],
    );

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 0, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '规则集',
                  style: TextStyle(fontSize: MeowFont.title3, fontWeight: FontWeight.w800, color: cs.onSurface),
                ),
                const SizedBox(height: 2),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  layoutBuilder: (current, previous) => Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                  child: notice != null
                      ? Text(notice!, key: const ValueKey('notice'), maxLines: 2, style: small)
                      : Wrap(
                          key: const ValueKey('summary'),
                          spacing: 10,
                          runSpacing: 2,
                          children: [
                            if (items.isNotEmpty) Text('共 ${compactCount(total)} 条', style: small),
                            if (pending > 0) summaryItem(Icons.schedule_rounded, '$pending 个待更新', mm.mid),
                            if (failed > 0) summaryItem(Icons.error_outline_rounded, '$failed 个失败', mm.slow),
                          ],
                        ),
                ),
              ],
            ),
          ),
          if (hasRemote)
            FilledButton.tonalIcon(
              onPressed: onUpdateAll,
              icon: busyAll
                  ? SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: cs.onSecondaryContainer))
                  : const Icon(Icons.sync_rounded, size: 18),
              label: const Text('全部更新'),
            ),
        ],
      ),
    );

    if (items.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: 10),
          const _EmptyCard(text: '这份配置没有规则集（rule-providers）'),
        ],
      );
    }

    int countOf(RuleSetKind? k) => k == null ? items.length : items.where((i) => i.kind == k).length;
    final chips = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (k, label) in const [(null, '全部'), (RuleSetKind.domain, '域名'), (RuleSetKind.ip, 'IP 段'), (RuleSetKind.classical, '混合')])
          if (k == null || countOf(k) > 0) M3FilterChip(label: '$label ${countOf(k)}', selected: kind == k, onTap: () => onKind(k)),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: 12),
        if (isWide)
          Row(
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  onChanged: onSearch,
                  decoration: const InputDecoration(isDense: true, hintText: '搜索规则集', prefixIcon: Icon(Icons.search_rounded, size: 20)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: chips),
            ],
          )
        else
          chips,
        const SizedBox(height: 12),
        if (shown.isEmpty)
          const _EmptyCard(text: '没有符合的规则集')
        else
          MeSection(
            children: [
              for (final i in shown)
                _RuleSetRow(
                  key: ValueKey(i.name),
                  item: i,
                  state: states[i.name]!,
                  failure: failures[i.name]?.$1,
                  bar: ruleSetBar(i.count, maxCount),
                  onTap: (rect) => onRowTap(i, states[i.name]!, rect),
                ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
          child: Text('点按规则集可单独更新或拷贝链接。', style: small),
        ),
      ],
    );
  }
}

/// 空状态的一张卡
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Material(
      color: cs.card,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: Text(
          text,
          style: TextStyle(fontSize: MeowFont.footnote, color: cs.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// 一条规则集：类型图标块（右下角状态点 / 更新中转圈）+ 名称与条数 + 体量条 + 格式与状态。点按出菜单。
class _RuleSetRow extends StatelessWidget {
  const _RuleSetRow({super.key, required this.item, required this.state, required this.failure, required this.bar, required this.onTap});

  final RuleSetInfo item;
  final RuleSetState state;
  final String? failure;
  final double bar;
  final void Function(Rect anchor) onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final mm = context.mm;
    final when = item.updated == null ? '—' : fmtRelative(item.updated!);
    final (stateText, stateColor) = switch (state) {
      RuleSetState.fresh => (when, mm.good),
      RuleSetState.stale => ('$when · 已过期', mm.mid),
      RuleSetState.updating => ('更新中…', cs.onSurfaceVariant),
      RuleSetState.missing => ('还没下载', mm.mid),
      RuleSetState.failed => ('更新失败：${failure ?? ''}', mm.slow),
      RuleSetState.inline => ('写在配置里', cs.onSurfaceVariant),
      RuleSetState.local => ('本地文件 · $when', cs.onSurfaceVariant),
    };
    final kindIcon = switch (item.kind) {
      RuleSetKind.domain => Icons.language_rounded,
      RuleSetKind.ip => Icons.lan_outlined,
      RuleSetKind.classical => Icons.category_outlined,
    };
    final kindText = switch (item.kind) {
      RuleSetKind.domain => '域名',
      RuleSetKind.ip => 'IP 段',
      RuleSetKind.classical => '混合',
    };
    final dotColor = switch (state) {
      RuleSetState.fresh => mm.good,
      RuleSetState.stale || RuleSetState.missing => mm.mid,
      RuleSetState.failed => mm.slow,
      _ => null,
    };
    final leading = SizedBox.square(
      dimension: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          M3IconTile(icon: kindIcon, size: 40, bg: cs.surfaceContainerHighest, fg: cs.onSurfaceVariant),
          if (state == RuleSetState.updating)
            Positioned(
              right: -3,
              bottom: -3,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(color: cs.card, shape: BoxShape.circle),
                child: SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary)),
              ),
            )
          else if (dotColor != null)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.card, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
    final failed = state == RuleSetState.failed;
    final metaStyle = TextStyle(fontSize: MeowFont.caption, color: cs.onSurfaceVariant);
    return Builder(
      builder: (ctx) {
        // 菜单从行的右端长出来
        void tap() {
          final box = ctx.findRenderObject() as RenderBox?;
          final rect = box == null ? Rect.zero : box.localToGlobal(Offset.zero) & box.size;
          onTap(Rect.fromLTWH(rect.right - 48, rect.top, 48, rect.height));
        }

        return Semantics(
          button: true,
          label: '${item.name}，${item.count == null ? '' : '${item.count} 条，'}$kindText，$stateText',
          onTap: tap,
          excludeSemantics: true,
          child: InkWell(
            onTap: tap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: MeowFont.callout, fontWeight: FontWeight.w700, color: cs.onSurface),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              item.count == null ? '—' : compactCount(item.count!),
                              style: TextStyle(
                                fontSize: MeowFont.subheadline,
                                fontWeight: FontWeight.w800,
                                color: cs.onSurface,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: bar,
                            minHeight: 4,
                            color: cs.primary,
                            backgroundColor: cs.surfaceContainerHighest,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text('$kindText · ${item.format.toUpperCase()}', style: metaStyle),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                failed ? '更新失败' : stateText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: metaStyle.copyWith(color: stateColor),
                              ),
                            ),
                          ],
                        ),
                        // 失败原因往往很长（带地址的网络错误），单独一行、最多两行
                        if (failed && (failure ?? '').isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            failure!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: metaStyle.copyWith(color: stateColor),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
