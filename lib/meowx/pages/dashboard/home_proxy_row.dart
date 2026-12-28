import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';

import '../../state/meow_settings.dart';
import '../../state/status.dart';
import '../../state/ui_prefs.dart';
import '../../theme/haptics.dart';
import '../../theme/latency_badge.dart';
import '../../theme/m3.dart';
import '../../theme/meow_dialog.dart';
import '../proxies/node_grid.dart' show pendingPickProvider;
import '../proxies/node_parts.dart' show currentLeafProvider;
import 'node_picker.dart';

/// 固定的是当前订阅在首页显示的组。组下架时暂用首组，保留原名以便订阅更新后恢复。
class HomeProxyRow extends ConsumerWidget {
  const HomeProxyRow({
    super.key,
    required this.groups,
    required this.global,
    required this.color,
    required this.onSelect,
  });

  final List<Group> groups;
  final bool global;
  final Color color;
  final void Function(Group, Proxy) onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileIdProvider) ?? '';
    final pin = ref.watch(meowUiPrefsProvider.select((p) => p.homePinnedGroups[profile]));
    final name = global ? GroupName.GLOBAL.name : pin;
    final group = groups.firstWhereOrNull((g) => g.name == name) ?? groups.first;
    final current = ref.watch(getSelectedProxyNameProvider(group.name));
    final pending = ref.watch(pendingPickProvider.select((m) => m[group.name]));
    final selected = pending != null && pending.isNotEmpty ? pending : current;
    final index = group.all.indexWhere((p) => p.name == selected);
    final wide = ref.watch(isWideLayoutProvider);

    void showList() {
      showMeowPopover<void>(
        context,
        title: '切换节点',
        width: 400,
        builder: (_) => NodePickerPanel(initialGroup: group.name),
      );
    }

    Widget menu(Widget child) {
      if (global) return wide ? InkWell(onTap: showList, child: child) : child;
      return PopupMenuButton<String>(
        tooltip: '首页代理组',
        position: PopupMenuPosition.under,
        onSelected: (value) {
          if ((ref.read(currentProfileIdProvider) ?? '') != profile) return;
          if (pin == value) return;
          MeowHaptics.select();
          ref.read(meowUiPrefsProvider.notifier).update((p) => p.pinHomeGroup(profile, value));
        },
        itemBuilder: (context) => [
          CheckedPopupMenuItem(value: '', checked: pin != group.name, child: const Text('跟随首个代理组')),
          const PopupMenuDivider(),
          const PopupMenuItem(enabled: false, height: 32, child: Text('固定到首页')),
          for (final g in groups)
            CheckedPopupMenuItem(
              value: g.name,
              checked: g.name == pin,
              child: Text(g.name, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          if (wide) ...[const PopupMenuDivider(), PopupMenuItem(onTap: showList, child: const Text('切换节点'))],
        ],
        child: child,
      );
    }

    return Material(
      color: color,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      // 与直连、加载中的行同高，切模式时下面的分段按钮保持原位。
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: _NodeSlider(
          key: ValueKey((profile, group.name, global)),
          group: group,
          index: math.max(0, index),
          global: global,
          pinned: pin == group.name,
          menu: menu,
          onSelect: (proxy) => onSelect(group, proxy),
        ),
      ),
    );
  }
}

class _NodeSlider extends ConsumerStatefulWidget {
  const _NodeSlider({
    super.key,
    required this.group,
    required this.index,
    required this.global,
    required this.pinned,
    required this.menu,
    required this.onSelect,
  });
  final Group group;
  final int index;
  final bool global, pinned;
  final Widget Function(Widget) menu;
  final ValueChanged<Proxy> onSelect;

  @override
  ConsumerState<_NodeSlider> createState() => _NodeSliderState();
}

class _NodeSliderState extends ConsumerState<_NodeSlider> {
  static const _step = 30.0;
  static const _handleWidth = 52.0;
  static const _metaWidth = 62.0;
  int _origin = 0;
  double _startY = 0;
  double? _preview;

  int get _last => widget.group.all.length - 1;
  int get _index => _preview?.round() ?? widget.index;

  @override
  void didUpdateWidget(_NodeSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 刷新期间不能把旧下标提交给新订阅。常规延迟、连接状态刷新不影响手势。
    if (_preview != null && !listEquals(oldWidget.group.all, widget.group.all)) _preview = null;
  }

  void _start(DragStartDetails details) {
    _origin = widget.index;
    _startY = details.globalPosition.dy;
    setState(() => _preview = _origin.toDouble());
  }

  void _move(DragUpdateDetails details) {
    if (_preview == null) return;
    final next = (_origin + (_startY - details.globalPosition.dy) / _step).clamp(0.0, _last.toDouble());
    final crossed = (next.round() - _index).abs();
    for (var i = 0; i < crossed; i++) {
      MeowHaptics.select();
    }
    setState(() => _preview = next);
  }

  void _cancel() {
    if (_preview != null) setState(() => _preview = null);
  }

  void _release(DragEndDetails details) {
    final target = _preview?.round();
    _cancel();
    if (target != null && target != _origin) _commit(target, slid: true);
  }

  void _tap(TapUpDetails details) {
    if (details.localPosition.dx < _metaWidth) return;
    final dy = details.localPosition.dy - 28;
    if (dy.abs() > 10) _commit(widget.index + dy.sign.toInt());
  }

  void _commit(int target, {bool slid = false}) {
    if (target == widget.index || target < 0 || target > _last) return;
    if (slid && !ref.read(meowUiPrefsProvider).didSlideHomeNode) {
      ref.read(meowUiPrefsProvider.notifier).update((p) => p.copyWith(didSlideHomeNode: true));
    }
    MeowHaptics.tap();
    widget.onSelect(widget.group.all[target]);
  }

  String _leaf(int i) {
    final name = widget.group.all[i].name;
    final leaf = ref.watch(currentLeafProvider(name));
    return leaf.isEmpty ? name : leaf;
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final learned = ref.watch(meowUiPrefsProvider.select((p) => p.didSlideHomeNode));
    final reduced = MediaQuery.disableAnimationsOf(context);
    final group = widget.group;
    final i = _index;
    final member = group.all[i].name;
    final leaf = _leaf(i);
    final via = leaf != member
        ? '› $member'
        : i == 0 && group.type.isComputedSelected
        ? '自动选择'
        : '';
    final delay = ref.watch(getDelayProvider(proxyName: leaf, testUrl: group.testUrl));
    final mode = ref.watch(meowSettingProvider.select((s) => s.latencyMode));
    final dragging = _preview != null;
    final position = reduced ? i.toDouble() : _preview ?? i.toDouble();
    final readout = widget.menu(
      Padding(
        padding: const EdgeInsets.only(left: 12, right: 4),
        child: SizedBox(
          height: 56,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Transform.rotate(
                    angle: widget.pinned && !widget.global ? 0.55 : 0,
                    child: Icon(
                      widget.global
                          ? Icons.public
                          : widget.pinned
                          ? Icons.push_pin
                          : Icons.layers_rounded,
                      size: 14,
                      color: cs.primary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    flex: 3,
                    child: Text(
                      group.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, height: 1.3, color: cs.primary, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (!widget.global) Icon(Icons.expand_more_rounded, color: cs.primary, size: 16),
                  if (via.isNotEmpty)
                    Flexible(
                      child: Text(
                        via,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 1),
              SizedBox(
                height: 22,
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      for (var k = math.max(0, i - 1); k <= math.min(i + 1, _last); k++)
                        if ((k - position).abs() < 1)
                          Transform.translate(
                            offset: Offset(0, (k - position) * 22),
                            child: Opacity(
                              opacity: 1 - (k - position).abs(),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  k == i ? leaf : _leaf(k),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: cs.onSurface,
                                    fontSize: 15,
                                    height: 1.25,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final badge = LatencyBadge(ms: delay, mode: mode, fontSize: 12);
    return Row(
      children: [
        Expanded(child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.25, child: readout)),
        if (_last == 0)
          Padding(padding: const EdgeInsets.only(right: 12), child: badge)
        else
          Semantics(
            label: '切换节点',
            value: '$member，${i + 1} / ${_last + 1}',
            increasedValue: i < _last ? group.all[i + 1].name : null,
            decreasedValue: i > 0 ? group.all[i - 1].name : null,
            onIncrease: i < _last ? () => _commit(i + 1) : null,
            onDecrease: i > 0 ? () => _commit(i - 1) : null,
            excludeSemantics: true,
            // Flutter 已判定为拖动后，PointerCancel 也可能走 dragEnd。先撤掉预览，禁止误切。
            child: Listener(
              onPointerCancel: (_) => _cancel(),
              child: GestureDetector(
                key: const ValueKey('home-node-slider'),
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onTapUp: _tap,
                onVerticalDragStart: _start,
                onVerticalDragUpdate: _move,
                onVerticalDragCancel: _cancel,
                onVerticalDragEnd: _release,
                child: SizedBox(
                  height: 56,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: _metaWidth,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                !dragging && !learned ? '上下滑动' : '${i + 1} / ${_last + 1}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: dragging || !learned ? cs.primary : cs.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              badge,
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: _handleWidth,
                        child: _Handle(
                          first: i == 0,
                          last: i == _last,
                          learned: learned,
                          pull: dragging ? _origin - position : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Handle extends StatefulWidget {
  const _Handle({required this.first, required this.last, required this.learned, required this.pull});
  final bool first, last, learned;
  final double? pull;

  @override
  State<_Handle> createState() => _HandleState();
}

class _HandleState extends State<_Handle> with SingleTickerProviderStateMixin {
  late final _hint = AnimationController(vsync: this, duration: const Duration(milliseconds: 1420));
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // 只演示手柄，不驱动选择或震动。
    if (!widget.learned) {
      _timer = Timer(const Duration(milliseconds: 650), () {
        if (!widget.learned && widget.pull == null && !MediaQuery.disableAnimationsOf(context)) _hint.forward();
      });
    }
  }

  @override
  void didUpdateWidget(_Handle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pull != null || widget.learned) {
      _timer?.cancel();
      if (_hint.isAnimating) _hint.reset();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _hint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final active = widget.pull != null;
    final lifted = active && !reduced;
    final accent = cs.primary;
    final spread = lifted ? 19.0 : 16.0;
    final pull = widget.pull ?? 0;
    return AnimatedBuilder(
      animation: _hint,
      builder: (context, _) {
        final hint = active || reduced ? 0.0 : -4 * math.sin(2 * math.pi * _hint.value);
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: lifted ? 42 : 38,
              height: lifted ? 54 : 48,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: active ? .18 : .11),
                borderRadius: BorderRadius.circular(22),
              ),
            ),
            for (final up in [true, false])
              Transform.translate(
                offset: Offset(0, up ? -spread + math.min(0, hint * .6) : spread + math.max(0, hint * .6)),
                child: Icon(
                  up ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: accent.withValues(alpha: (up ? widget.first : widget.last) ? .24 : .9),
                ),
              ),
            AnimatedSlide(
              duration: active || reduced ? Duration.zero : const Duration(milliseconds: 180),
              curve: Curves.easeOutBack,
              offset: Offset(0, lifted ? .31 * pull / (pull.abs() + .38) : 0),
              child: Transform.translate(
                offset: Offset(0, hint),
                child: Container(
                  width: lifted ? 36 : 32,
                  height: 18,
                  decoration: BoxDecoration(
                    color: active ? cs.primary : cs.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(color: cs.shadow.withValues(alpha: .12), blurRadius: 3, offset: const Offset(0, 1)),
                    ],
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var y = 0; y < 2; y++)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var x = 0; x < 3; x++)
                                Container(
                                  width: 3,
                                  height: 3,
                                  margin: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 1),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: active ? cs.onPrimary : accent,
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
