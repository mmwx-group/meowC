import 'dart:async';
import 'dart:math' as math;

import 'package:bett_box/common/common.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:bett_box/state.dart';
import 'package:bett_box/common/delay_test.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/strings.dart';
import '../../panel/account.dart';
import '../../state/mesh.dart';
import '../../state/meow_settings.dart';
import '../../state/realtime_sync.dart';
import '../../state/status.dart';
import '../../theme/badges.dart';
import '../../theme/haptics.dart';
import '../../theme/m3.dart';
import '../../theme/tokens.dart';
import 'entry_badge.dart';
import '../../config/dialer_chains.dart' show supportsDialerType;
import '../../state/dialers.dart';
import 'dialer_editor.dart';
import 'group_reveal.dart';
import 'mesh_badge.dart';
import 'node_info_badge.dart';
import 'node_parts.dart';

const _gridSpacing = 8.0;

/// 节点格的尺寸：手机按 ANodes（内边距 10/12、行距 6、名 14、最矮 64、圆角 18），
/// 宽屏两栏按 WNodes（9/11、5、13、58、16）；紧凑档同 iOS（内边距 7、名 12）。
({double padH, double padV, double gap, double name, double minH, double radius}) _spec(bool dense, NodeCardSize size) =>
    size == NodeCardSize.compact
    ? (padH: 9, padV: 7, gap: 5, name: 12, minH: 50, radius: 16)
    : dense
    ? (padH: 11, padV: 9, gap: 5, name: 13, minH: 58, radius: 16)
    : (padH: 12, padV: 10, gap: 6, name: 14, minH: 64, radius: 18);

TextStyle _nameStyle(double size, [Color? color]) => TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: color);
TextStyle _subStyle([Color? color]) => MeowFont.mono(size: 11, color: color);

/// 第二行小标（喵窝 / 主控指定入口 / 信息按钮）每颗胶囊的高度，也是这一行的最小高度（同 iOS：22，紧凑 20）。
double _badgeHit(NodeCardSize size) => size == NodeCardSize.compact ? 20 : 22;

/// 紧凑档的延迟只画数字：点按范围的最小高度。
const _plainLatencyHit = 20.0;

/// 手机（窄屏、没有侧栏）上没有紧凑档（用户 2026-12-13，同 iOS）：尺寸选择里不列，存着紧凑的按标准显示。宽屏三档都有。
List<NodeCardSize> cardSizeChoices({required bool phone}) =>
    [for (final v in NodeCardSize.values) if (!phone || v != NodeCardSize.compact) v];

NodeCardSize shownCardSize(NodeCardSize stored, {required bool phone}) =>
    phone && stored == NodeCardSize.compact ? NodeCardSize.standard : stored;

/// 延迟放在哪：手机的标准档（两列，格子窄）第一行只放节点名，延迟在右下角（小标的右边）、胶囊收窄；
/// 大档与宽屏（平板 / 桌面）在右上角、和节点名同一行（用户 2026-12-13，同 iOS 的 `latencyBelow`）。
bool latencyBelowName(NodeCardSize size, {required bool phone}) => phone && size == NodeCardSize.standard;

/// 节点格高度：两行（名 [+ 延迟] / 副标题 + 小标 [+ 延迟]），不加第三行。网格是懒加载、定高的（mainAxisExtent），不能让格子自己撑开，
/// 所以按主题字样和文字缩放量出来——写死的话文字继承 M3 bodyMedium 的行高 1.43，字号调大一档第二行就越出格子底边。
/// 小标主控下发了才有：第二行按「有小标」算，有没有小标的格子一样高。
double _nodeCellExtent(BuildContext context, bool dense, NodeCardSize size) {
  final s = _spec(dense, size);
  final scaler = MediaQuery.textScalerOf(context);
  final base = DefaultTextStyle.of(context).style;
  double lineHeight(TextStyle style, String sample) {
    final tp = TextPainter(
      text: TextSpan(text: sample, style: base.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final h = tp.height;
    tp.dispose();
    return h;
  }

  // 样例带中文和国旗：CJK 字体与彩色 emoji 的行高都比拉丁字母高
  final name = lineHeight(_nameStyle(s.name), 'Ag节点🇺🇸');
  // 延迟胶囊上下 padding 2+2（紧凑档只画数字、没有胶囊，点按范围至少 [_plainLatencyHit] 高）；
  // 它在第一行还是第二行看档位与屏宽，两行都按放得下它算
  final ms = lineHeight(MeowFont.mono(size: 11, weight: FontWeight.w700), '88 ms超时');
  final chip = size == NodeCardSize.compact ? math.max(_plainLatencyHit, ms) : ms + 4;
  final sub = [lineHeight(_subStyle(), 'vless · reality 直连'), chip, _badgeHit(size)].max;
  return math.max(s.minH, s.padV * 2 + math.max(name, chip) + s.gap + sub).ceilToDouble();
}

/// url-test / fallback 组正在切换的目标：组名 → 节点名（乐观高亮 + 格子转圈，核心回报后清掉）。
final pendingPickProvider = StateProvider<Map<String, String>>((ref) => const {});

/// url-test / fallback 组被手动固定的成员；没固定（或记下的名字已经不在组里）→ 空串。
String watchFixedMember(WidgetRef ref, Group group) {
  if (!group.type.isComputedSelected) return '';
  final name = ref.watch(getProxyNameProvider(group.name)) ?? '';
  return group.all.any((p) => p.name == name) ? name : '';
}

/// 点选节点。
/// - select 组：本地高亮即时生效，核心切换沿用 Bettbox 的 600 ms 防抖（合并连点）。
/// - url-test / fallback 组（2026-11-17 起没有「自动选择」开关，同 MeowX iOS / Mac）：点组内第一个成员 = 回到自动选择（ForceSet("")），
///   点其它成员 = 固定在它上面（SelectAble.Set），再点已固定的不变。高亮只认核心回报的 now，
///   所以不走防抖、先乐观高亮；另外 mihomo 的 Fallback.Set 遇到失效节点会持核心全局锁同步测速最多 5 秒，
///   期间拉代理组 / 连接列表全被卡住——已知失效的节点先在锁外单独测一次，测不通就不切。
///   切完以核心结果为准：没切过去（节点不可用被 mihomo 清掉）就撤掉图钉并提示，不留一个假的固定状态。
Future<void> pickNode(WidgetRef ref, Group group, Proxy proxy) async {
  final c = globalState.appController;
  if (!group.type.isComputedSelected) {
    c.updateCurrentSelectedMap(group.name, proxy.name);
    c.changeProxyDebounce(group.name, proxy.name);
    return;
  }
  final pinned = ref.read(getProxyNameProvider(group.name)) ?? '';
  final next = proxy.name == group.all.firstOrNull?.name ? '' : proxy.name;
  if (next == pinned) return;   // 已经是自动 / 已经固定在它上面
  final pending = ref.read(pendingPickProvider.notifier);
  pending.update((m) => {...m, group.name: next});
  c.updateCurrentSelectedMap(group.name, next);

  Future<void> reject() async {
    c.updateCurrentSelectedMap(group.name, '');
    await c.changeProxy(groupName: group.name, proxyName: '');
    await c.updateGroups();   // 立刻拿到自动选中的节点，高亮别先回到旧节点再跳
    globalState.showNotifier('$next 当前不可用，已恢复自动选择');
  }

  try {
    if (next.isNotEmpty) {
      final known = ref.read(getDelayProvider(proxyName: next, testUrl: group.testUrl));
      final tcping = ref.read(meowSettingProvider).latencyMode == LatencyMode.tcping;   // TCPing 不更新 mihomo 的存活状态，测了也没用
      if (known != null && known < 0 && !tcping) {
        await proxyDelayTest(proxy, group.testUrl);
        final after = ref.read(getDelayProvider(proxyName: next, testUrl: group.testUrl));
        if (after == null || after <= 0) {
          await reject();
          return;
        }
      }
    }
    await c.changeProxy(groupName: group.name, proxyName: next);
    await c.updateGroups();
    if (next.isNotEmpty) {
      final now = ref.read(groupsProvider).getGroup(group.name)?.now;
      if (now != null && now.isNotEmpty && now != next) await reject();
    }
  } catch (e) {
    commonPrint.log('pick node failed: $e');
  } finally {
    pending.update((m) => m[group.name] == next ? ({...m}..remove(group.name)) : m);
  }
}

/// 列数跟着网格宽度走：紧凑至少 3 列（手机上没有这一档，见 [shownCardSize]）、标准 2 列、大卡 1 列（同 iOS），更宽（平板、宽屏右栏）按最小格宽加列。
int nodeColumns(double width, NodeCardSize size) {
  final (minCols, minWidth) = switch (size) {
    NodeCardSize.compact => (3, 112.0),
    NodeCardSize.standard => (2, 185.0),
    NodeCardSize.large => (1, 260.0),
  };
  return math.max(minCols, ((width + _gridSpacing) / (minWidth + _gridSpacing)).floor());
}

/// 节点网格的排布：列数在布局阶段按网格自己的宽度算（[nodeColumns]），格高由外面量好传进来。
/// 不在滚动视图外面套 LayoutBuilder 量宽度：它在任何约束变化（键盘动画、只拖窗口高度）时都重跑 builder，
/// 整个滚动视图连同已建出的格子跟着重建；也不用 SliverLayoutBuilder（每滚一帧都重建网格）。
/// 放在这里，宽度变了只是重排。getLayout 每次滚动布局都会调：只做算术，量文字这类事留在外面。
class _NodeGridDelegate extends SliverGridDelegate {
  const _NodeGridDelegate({required this.size, required this.cellExtent});
  final NodeCardSize size;
  final double cellExtent;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) => SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: nodeColumns(constraints.crossAxisExtent, size),
    mainAxisSpacing: _gridSpacing,
    crossAxisSpacing: _gridSpacing,
    mainAxisExtent: cellExtent,
  ).getLayout(constraints);

  @override
  bool shouldRelayout(_NodeGridDelegate oldDelegate) => oldDelegate.size != size || oldDelegate.cellExtent != cellExtent;
}

/// 懒加载节点网格：只构建可见格子；每格的 RepaintBoundary 由 [StaggeredItem] 套在位移里面（见它的说明）。
class NodeSliverGrid extends ConsumerWidget {
  const NodeSliverGrid({
    super.key,
    required this.group,
    required this.size,
    this.dense = false,
    this.reveal,
  });
  final Group group;

  /// 列表布局里正在展开 / 收起时的错峰动画；null = 静止。
  final GroupReveal? reveal;

  /// 卡片档位（决定最小格宽；列数在布局阶段按网格宽度算）。
  final NodeCardSize size;

  /// 宽屏两栏里的小一号格子。
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedName = ref.watch(getSelectedProxyNameProvider(group.name)) ?? '';
    final metas = ref.watch(proxyMetaProvider);
    final mode = ref.watch(meowSettingProvider.select((s) => s.latencyMode));
    // select 组点了就切；url-test / fallback 组点了是「固定」到该节点，再点一次取消（见 pickNode）
    final computed = group.type.isComputedSelected;
    final selectable = computed || group.type == GroupType.Selector;
    final pinned = watchFixedMember(ref, group);
    final pendingPick = computed ? ref.watch(pendingPickProvider.select((m) => m[group.name])) : null;
    final shownSelected = (pendingPick != null && pendingPick.isNotEmpty) ? pendingPick : selectedName;
    // 不排序，按订阅里的顺序（2026-11-18 起同 iOS，节点视图里去掉了排序）
    final nodes = group.all;
    final badges = ref.watch(dialerBadgesProvider);
    final badgeHeight = badges.isNotEmpty && nodes.any((n) => badges.containsKey(n.name))
        ? math.max(26.0, MediaQuery.textScalerOf(context).scale(12) * 1.6 + 8) : 0.0;
    final latencyBelow = latencyBelowName(size, phone: !ref.watch(isWideLayoutProvider));
    VoidCallback? tapOf(Proxy p) => selectable
        ? () {
            // select 组点已选中的那个什么都不变，不震；url-test / fallback 组点了不是固定就是取消固定，都算换了
            if (computed || p.name != selectedName) MeowHaptics.select();
            unawaited(pickNode(ref, group, p));
          }
        : null;
    final delegate = SliverChildBuilderDelegate(
      (context, i) {
        final p = nodes[i];
        final selected = p.name == shownSelected;
        final isPinned = pinned.isNotEmpty && p.name == pinned;
        final busy = pendingPick != null && pendingPick.isNotEmpty && pendingPick == p.name;
        return StaggeredItem(
          key: ValueKey(p.name),
          reveal: reveal,
          index: i,
          child: _NodeCell(
                  proxy: p,
                  upstream: badges[p.name],
                  group: group,
                  meta: metas[p.name],
                  selected: selected,
                  pinned: isPinned,
                  busy: busy,
                  mode: mode,
                  dense: dense,
                  size: size,
                  latencyBelow: latencyBelow,
                  onTap: tapOf(p),
                ),
        );
      },
      childCount: nodes.length,
      addRepaintBoundaries: false,
    );
    return SliverGrid(
      gridDelegate: _NodeGridDelegate(size: size, cellExtent: _nodeCellExtent(context, dense, size) + badgeHeight),
      delegate: delegate,
    );
  }
}

/// 节点的副标题：协议（+ 版本）· 安全性；内置出站（直连 / 拒绝）写用途；成员是代理组写「代理组 · 类型」。
String nodeSubtitle(Proxy proxy, ProxyMeta? meta, MeowTokens mm) {
  final builtin = builtinSubtitle(proxy.name);
  if (builtin != null) return builtin;
  if (isGroupType(proxy.type)) return '${S.nestedGroup} · ${groupBadge(proxy.type, mm).label}';
  final proto = '${protoStyle(proxy.type, mm).label}${meta?.versionSuffix ?? ''}';
  return meta?.securitySubtitle.isNotEmpty == true ? '$proto · ${meta!.securitySubtitle}' : proto;
}

bool _testable(Proxy proxy) => !const {'REJECT', 'REJECT-DROP', 'PASS'}.contains(proxy.name.toUpperCase());

/// 节点格，两行：行 1 节点名（+ 图钉）[+ 右上角的延迟]；行 2 左边协议 / 安全性副标题，右边小标 [+ 右下角的延迟]。
/// 延迟在哪一行见 [latencyBelowName]；点延迟 = 测该成员。小标只有符号、不带字：喵窝、主控指定入口各一颗，
/// 回程 + 解锁合成一颗信息按钮（[NodeInfoBadge]）；主控下发了才有，没有的不画、不留空壳。
/// 白卡；选中 = 柔粉底 + 玫红 2px 描边。
class _NodeCell extends ConsumerWidget {
  const _NodeCell({
    required this.proxy,
    required this.group,
    required this.meta,
    required this.selected,
    this.pinned = false,
    this.busy = false,
    required this.mode,
    required this.dense,
    required this.size,
    required this.latencyBelow,
    required this.onTap,
    required this.upstream,
  });

  final Proxy proxy;
  final Group group;
  final ProxyMeta? meta;
  final bool selected;

  /// url-test / fallback 组里被手动固定的节点（名字旁画图钉）。
  final bool pinned;

  /// 正在切到这个节点（核心还没回报）：延迟胶囊的位置转圈。
  final bool busy;
  final LatencyMode mode;
  final bool dense;
  final NodeCardSize size;

  /// 延迟放在第二行最右（手机标准档），否则在第一行右侧
  final bool latencyBelow;
  final VoidCallback? onTap;
  final String? upstream;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mm = context.mm;
    final s = _spec(dense, size);
    final compact = size == NodeCardSize.compact;
    final nested = isGroupType(proxy.type);
    final subtitle = nodeSubtitle(proxy, meta, mm);
    final edit = !nested && supportsDialerType(meta?.type ?? proxy.type) && builtinSubtitle(proxy.name) == null ? DialerActions.of(context)?.open : null;
    final delay = ref.watch(
      getDelayProvider(proxyName: proxy.name, testUrl: group.testUrl),
    );
    // 「节点小标」里关掉的那一项不取数据：不参与信息按钮的颜色，气泡里也没有那一段
    final show = ref.watch(nodeBadgeSwitchesProvider);
    final medal = show.route ? ref.watch(nodeMedalsProvider.select((m) => m[proxy.name])) : null;
    final unlocks = show.unlock ? ref.watch(nodeUnlocksProvider.select((m) => m[proxy.name])) : null;
    final hasEntry = show.entry && ref.watch(nodeEntryOverrideProvider(proxy.name).select((e) => e != null));
    final viaMesh = ref.watch(meshWhitelistNodesProvider.select((m) => m.contains(proxy.name)));
    final testable = _testable(proxy);

    final glyph = compact || dense ? 13.0 : 14.0;
    final hit = _badgeHit(size);
    // 小标都带和延迟胶囊同色的胶囊底，彼此隔 4
    final badges = <Widget>[
      if (hasEntry) EntryOverrideBadge(proxy.name, size: glyph, fill: mm.card2, hit: hit),
      if (viaMesh) MeshViaBadge(proxy.name, size: glyph, fill: mm.card2, hit: hit),
      if (nodeInfoTone(medal, unlocks) != null)
        NodeInfoBadge(node: proxy.name, medal: medal, unlocks: unlocks, size: glyph, fill: mm.card2, hit: hit),
    ];
    final Widget? latency = busy
        ? Padding(
            padding: const EdgeInsets.only(left: 6, right: 8),
            child: SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.6, color: mm.accent),
            ),
          )
        : testable
        ? Padding(
            padding: EdgeInsets.only(left: latencyBelow && badges.isNotEmpty ? 4 : 6),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                MeowHaptics.tap();
                proxyDelayTest(proxy, group.testUrl);
              },
              // 紧凑档格子太窄：只画数字、不画胶囊底（同 iOS），点按范围至少 22×20；手机标准档胶囊收窄
              child: compact
                  ? Container(
                      constraints: const BoxConstraints(minWidth: 22, minHeight: _plainLatencyHit),
                      alignment: Alignment.centerRight,
                      child: MsChip(delay, mode: mode),
                    )
                  : MsChip(delay, mode: mode, bg: mm.card2, padH: latencyBelow ? 5 : null),
            ),
          )
        : null;
    final nameTail = <Widget>[
      if (nested) ...[
        const SizedBox(width: 4),
        Icon(Icons.layers_rounded, size: 14, color: mm.t2),
      ],
      if (pinned) ...[
        const SizedBox(width: 4),
        Tooltip(
          message: '已固定，点组内第一个节点恢复自动选择',
          child: Icon(Icons.push_pin_rounded, size: dense ? 13 : 14, color: mm.accent),
        ),
      ],
      if (!latencyBelow && latency != null) latency,
    ];
    final subTail = <Widget>[
      for (final (i, b) in badges.indexed) ...[SizedBox(width: i == 0 ? 6 : 4), b],
      if (latencyBelow && latency != null) latency,
    ];

    final cs = context.cs;
    final radius = BorderRadius.circular(s.radius);
    final cell = AnimatedContainer(
        duration: MeowSprings.effectsDuration,
        // 描边算在内边距里：选中 / 未选中内容不位移
        padding: EdgeInsets.symmetric(horizontal: s.padH - 1.5, vertical: s.padV - 1.5),
        decoration: BoxDecoration(
          color: selected ? mm.selectedCard : cs.card,
          borderRadius: radius,
          border: Border.all(
            color: selected ? cs.primary.withValues(alpha: 0.65) : cs.cardBorder,
            width: selected ? 1.4 : 0.8,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FitRow(
              // 成员是代理组时画它自己的 icon（没配就不画）
              head: nested ? NestedGroupIcon(proxy.name, size: dense ? 16 : 18) : null,
              text: Text(
                proxy.name,   // 国旗原样显示，和代理组名一个画法
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _nameStyle(s.name, mm.t1),
              ),
              tail: nameTail.isEmpty ? null : Row(mainAxisSize: MainAxisSize.min, children: nameTail),
            ),
            SizedBox(height: s.gap),
            // 这一行至少有一颗小标那么高：有没有小标的格子，两行的位置都一样
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: hit),
              child: FitRow(
                text: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _subStyle(mm.t2),
                ),
                tail: subTail.isEmpty ? null : Row(mainAxisSize: MainAxisSize.min, children: subTail),
              ),
            ),
            if (upstream != null && edit != null)
              Tooltip(message: '修改前置代理 · $upstream', child: InkWell(
                onTap: () => edit(proxy.name), borderRadius: BorderRadius.circular(12),
                child: Container(margin: const EdgeInsets.only(top: 2), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: mm.soft, borderRadius: BorderRadius.circular(10)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.link_rounded, size: 14, color: mm.accent), const SizedBox(width: 3),
                    Flexible(child: Text(upstream!, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: mm.accent))),
                  ]),
                ))),
          ],
        ),
      );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: edit == null ? null : () => edit(proxy.name),
      child: cell,
    );
  }
}
