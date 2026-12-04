import 'dart:io' show Platform;

import 'package:bett_box/common/common.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../theme/page_background.dart';
import '../theme/tokens.dart';

/// Windows / Linux：无边框窗口（`TitleBarStyle.hidden`），窗口按钮（钉住 / 最小化 / 最大化 / 关闭）由 App 自己画，
/// 放在窗口顶上单独一条 40 高、可拖动的窗口栏（[DesktopWindowFrame]）里，主页、弹窗与二级页共用这一条。
/// 2026-12 以前按钮并在页面标题行里（参考 Clash Party），窗口缩小再往下滚时首页电源键会滚到按钮底下、点击互相抢，改回单独一条。
/// 页面标题行仍可拖动窗口（[WindowDragArea]）。
///
/// Linux 桌面版同 Windows。单测跑在 Linux 构建机上（`flutter test` 会设 FLUTTER_TEST），用例按非桌面形态写：别因为构建机是 Linux 就变了样
final hasDesktopWindowControls = system.isWindows || (system.isLinux && !Platform.environment.containsKey('FLUTTER_TEST'));

/// 只在 Android 模拟器上预览桌面布局时用（`--dart-define=MEOWX_PREVIEW_DESKTOP=true`）：同样画这条窗口栏（按钮是假的），正式包不带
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

/// 窗口栏在 Navigator 的滚动和点击区域之外；主页、弹窗与二级页共用这一行。
/// 栏的底与页面底同一套（[MeowPageBackground]，取当前 M3 / 视觉主题的 token），看起来和下面的页面连成一片。
class DesktopWindowFrame extends StatelessWidget {
  const DesktopWindowFrame({super.key, required this.controls, required this.child});

  final Widget controls;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MeowPageBackground(
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  const Expanded(child: WindowDragArea(child: SizedBox.expand())),
                  controls,
                  const SizedBox(width: 4),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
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
        for (final icon in [Icons.push_pin_outlined, Icons.remove, Icons.crop_square, Icons.close])
          SizedBox(width: 38, child: Icon(icon, size: 17, color: context.mm.t1)),   // 同真的窗口按钮：36 宽 + 两侧各 1
      ],
    );
  }
}
