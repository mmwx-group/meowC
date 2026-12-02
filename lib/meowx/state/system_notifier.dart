import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';

/// 发一条系统通知的出口（主控通知用，见 panel_notices.dart）。各平台用系统自己的通知：
/// - 安卓：原生 `meowx/notice` 通道（android/…/meowx/MeowXNoticePlugin.kt），渠道「主控通知」、重要性默认；
/// - Windows：托盘图标的气泡通知（`tray_manager` 插件的 `displayBalloon`，Windows 10 起系统把它显示成 Toast、进通知中心；
///   标题最多 63 字、正文 255 字，超出的系统截掉）；
/// - Linux：会话总线上的 `org.freedesktop.Notifications`（没有通知服务的桌面发不出去，静默丢弃）；
/// - 其它平台不发。
/// 发不出去（没有权限、没有通知服务、托盘图标还没建好）一律回 false，不抛错。
abstract class SystemNotifier {
  const SystemNotifier();

  /// 当前平台的实现
  factory SystemNotifier.platform() {
    if (Platform.isAndroid) return const _AndroidNotifier();
    if (Platform.isWindows) return const _WindowsNotifier();
    if (Platform.isLinux) return const _LinuxNotifier();
    return const _NoNotifier();
  }

  /// [tag] 相同的通知互相替换（安卓上是通知 ID 的来源），别的平台不用它。
  Future<bool> post({required String tag, required String title, required String body});

  /// 申请系统通知权限（只有安卓 13+ 要运行时权限，别的平台什么都不做）。
  Future<void> requestPermission() async {}
}

class _NoNotifier extends SystemNotifier {
  const _NoNotifier();

  @override
  Future<bool> post({required String tag, required String title, required String body}) async => false;
}

class _AndroidNotifier extends SystemNotifier {
  const _AndroidNotifier();

  static const _channel = MethodChannel('meowx/notice');

  /// 通知 ID：同一个 tag 同一个 ID（新的替换旧的）。从 1000 起，避开前台服务通知用的小号。
  static int idOf(String tag) => 1000 + tag.hashCode % 1000000;

  @override
  Future<bool> post({required String tag, required String title, required String body}) async {
    try {
      return await _channel.invokeMethod<bool>('post', {'id': idOf(tag), 'title': title, 'body': body}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> requestPermission() async {
    try {
      await _channel.invokeMethod<bool>('requestPermission');
    } on PlatformException {
      // 弹不出来就算了：没有权限时通知静默丢弃
    } on MissingPluginException {
      // 同上
    }
  }
}

class _WindowsNotifier extends SystemNotifier {
  const _WindowsNotifier();

  // tray_manager 插件自己的通道（plugins/tray_manager）；displayBalloon 是 MeowX 加的方法
  static const _channel = MethodChannel('tray_manager');

  @override
  Future<bool> post({required String tag, required String title, required String body}) async {
    try {
      return await _channel.invokeMethod<bool>('displayBalloon', {'title': title, 'body': body}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

class _LinuxNotifier extends SystemNotifier {
  const _LinuxNotifier();

  @override
  Future<bool> post({required String tag, required String title, required String body}) async {
    final client = DBusClient.session();
    try {
      // Notify(app_name, replaces_id, app_icon, summary, body, actions, hints, expire_timeout)；图标与桌面入口同安装包里的 meowx
      await client.callMethod(
        destination: 'org.freedesktop.Notifications',
        path: DBusObjectPath('/org/freedesktop/Notifications'),
        interface: 'org.freedesktop.Notifications',
        name: 'Notify',
        values: [
          const DBusString('MeowX'),
          const DBusUint32(0),
          const DBusString('meowx'),
          DBusString(title),
          DBusString(body),
          DBusArray.string(const []),
          DBusDict.stringVariant({'desktop-entry': const DBusString('meowx')}),
          const DBusInt32(-1),
        ],
        replySignature: DBusSignature('u'),
      );
      return true;
    } catch (_) {
      // 没有会话总线 / 没有通知服务（纯窗口管理器、容器里）
      return false;
    } finally {
      await client.close();
    }
  }
}
