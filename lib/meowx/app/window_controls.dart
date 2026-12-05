import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:bett_box/common/common.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../theme/page_background.dart';
import '../theme/tokens.dart';

/// Linux 构建机上的 widget 测试默认使用移动布局。
final hasDesktopWindowControls =
    system.isWindows ||
    (system.isLinux && !Platform.environment.containsKey('FLUTTER_TEST'));

const previewDesktop = bool.fromEnvironment('MEOWX_PREVIEW_DESKTOP');

/// 按住拖动窗口（Windows / Linux）；别的平台原样返回。只接拖动、不接双击：祖先上挂双击会让里面按钮的单击要等双击超时才触发。
class WindowDragArea extends StatelessWidget {
  const WindowDragArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!hasDesktopWindowControls) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => windowManager.startDragging(),
      child: child,
    );
  }
}

const desktopWindowButtonWidth = 38.0;
const _controlsWidth = 4 * desktopWindowButtonWidth;
const _rightInset = 4.0;

// 48 高的页面操作和窗口按钮共用中线，大字号时整行一起增高。
double _toolbarHeight(BuildContext context) =>
    math.max(48, MediaQuery.textScalerOf(context).scale(30) * 1.15);

/// 窗口按钮始终在 Navigator 上层，页面操作留在路由内，气泡可以用自己的按钮作锚点。
class DesktopWindowFrame extends StatelessWidget {
  const DesktopWindowFrame({
    super.key,
    required this.controls,
    required this.child,
    this.inlineToolbar = true,
  });

  final Widget controls;
  final bool inlineToolbar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MeowPageBackground(
      child: SafeArea(
        bottom: false,
        child: !inlineToolbar
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 40,
                    child: Row(
                      children: [
                        const Expanded(
                          child: WindowDragArea(child: SizedBox.expand()),
                        ),
                        controls,
                        const SizedBox(width: _rightInset),
                      ],
                    ),
                  ),
                  Expanded(child: child),
                ],
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  child,
                  Positioned(
                    top: 0,
                    right: _rightInset,
                    width: _controlsWidth,
                    height: _toolbarHeight(context),
                    child: controls,
                  ),
                ],
              ),
      ),
    );
  }
}

/// 窗口栏有独立的点击区域。滚动内容从栏的下方开始，右端留给固定的窗口按钮。
class DesktopPageToolbar extends StatelessWidget {
  const DesktopPageToolbar({
    super.key,
    required this.child,
    this.header,
    this.leftInset = 0,
  });

  final Widget child;
  final Widget? header;
  final double leftInset;

  static bool visible(BuildContext context) =>
      context
          .findAncestorWidgetOfExactType<DesktopWindowFrame>()
          ?.inlineToolbar ??
      false;

  /// 桌面把整行页头固定在正文上方；手机和平板将页头交给原有的页面布局。
  static Widget layout(
    BuildContext context, {
    required Widget header,
    required double leftInset,
    required Widget Function(Widget? inlineHeader) body,
  }) {
    if (!visible(context)) return body(header);
    return DesktopPageToolbar(
      header: header,
      leftInset: leftInset,
      child: body(null),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!visible(context)) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _toolbarHeight(context),
          child: WindowDragArea(
            child: Padding(
              padding: EdgeInsets.only(
                left: leftInset,
                right: _controlsWidth + _rightInset + 4,
              ),
              child: Align(alignment: Alignment.centerLeft, child: header),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

/// Android 模拟器预览桌面布局时使用与桌面相同的窗口栏尺寸。
class PreviewWindowControls extends StatelessWidget {
  const PreviewWindowControls({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final icon in [
          Icons.push_pin_outlined,
          Icons.remove,
          Icons.crop_square,
          Icons.close,
        ])
          SizedBox(
            width: desktopWindowButtonWidth,
            child: Icon(icon, size: 17, color: context.mm.t1),
          ),
      ],
    );
  }
}
