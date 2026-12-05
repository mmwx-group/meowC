import 'package:flutter/material.dart';

import '../app/window_controls.dart';
import 'glass.dart';
import 'm3.dart';
import 'tokens.dart';
import 'widgets.dart';

/// 主页面标题及同一行的页面操作。
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final desktop = DesktopPageToolbar.visible(context);
    final row = Padding(
      padding: EdgeInsets.only(top: desktop ? 0 : 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: desktop ? 1 : null,
              overflow: desktop ? TextOverflow.ellipsis : null,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.2,
                color: context.mm.t1,
                height: 1.15,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
    return desktop ? row : WindowDragArea(child: row);
  }
}

/// 桌面标题栏中，48 的点击区域内居中绘制 36 的圆钮。
class PageTitleIconActions extends StatelessWidget {
  const PageTitleIconActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final desktop = DesktopPageToolbar.visible(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: desktop ? 0 : 8,
      children: desktop
          ? [
              for (final button in children)
                Transform.scale(scale: 36 / 48, transformHitTests: false, child: button),
            ]
          : children,
    );
  }
}

/// 标题右侧的圆形按钮（48）：液态玻璃主题下使用与 Dock 同款的光学折射玻璃圆钮，其余主题用 M3 实色圆钮。
class RoundGlassButton extends StatelessWidget {
  const RoundGlassButton({
    super.key,
    this.icon,
    this.glyph,
    required this.onTap,
    this.color,
    this.busy = false,
    this.tooltip,
    this.filled = false,
  });

  /// [icon]（Material 图标）与 [glyph]（设计稿的线性图标）二选一
  final IconData? icon;
  final MeowGlyph? glyph;
  final VoidCallback? onTap;
  final Color? color;
  final bool busy;
  final String? tooltip;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final glass = meowGlassOn(context);
    final fg = color ?? (filled ? (glass ? cs.onSurface : cs.onPrimary) : cs.onSurface);
    final inner = SizedBox.square(
      dimension: 48,
      child: Center(
        child: busy
            ? SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: fg))
            : glyph != null
            ? MeowIcon(glyph!, size: 22, color: fg)
            : Icon(icon, size: 24, color: fg),
      ),
    );
    if (glass) {
      return MeowGlassButton(
        tooltip: tooltip,
        onTap: busy ? null : onTap,
        style: MeowGlassStyles.control(context, accentTint: filled ? cs.primary : null),
        child: inner,
      );
    }
    final btn = Material(
      color: filled ? cs.primary : cs.surfaceContainerHighest,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: busy ? null : onTap, child: inner),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}
