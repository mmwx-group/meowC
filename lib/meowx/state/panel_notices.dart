import 'dart:async';

import 'package:bett_box/clash/clash.dart';
import 'package:bett_box/common/common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../panel/panel_notice.dart';
import 'meow_settings.dart';
import 'system_notifier.dart';

/// 主控通知（入口切换、订阅更新等发成系统通知，规格 MeowX 仓库 Design/panel-notices.md）在 App 这一侧的三件事：
/// - 开关：设置里的「主控通知」（`MeowSettings.panelNotices`，缺省开，本机偏好、退出登录不清）；
/// - 事件：内核推来的 `meowPanelEvent`（主控推送的入口切换、带标题的消息，见 core/meow_realtime.go）在这里拼文字、过节流；
///   「订阅已更新」由重拉订阅的地方（realtime_sync.dart）调 [post]；
/// - 出口：[SystemNotifier]（安卓通知渠道「主控通知」/ Windows Toast / Linux 通知服务）。
///
/// 通道在内核里，界面不在时（安卓上界面被收、VPN 服务在后台跑）`meowPanelEvent` 没人收，入口切换就不通知了；
/// 订阅变更在内核那边排着队，界面回来重拉、内容真变了照样通知。
///
/// 系统通知权限（只有安卓 13+ 要）：App 每次启动时底层已经申请过一次（前台服务通知要用，`ServicePlugin` 的 init），
/// 这里不再自动弹第二次，免得刚拒绝又被问；用户在设置里把开关从关拨到开时再申请一次。没有权限时通知静默丢弃。
class PanelNotices {
  PanelNotices(this.ref, {SystemNotifier? notifier, Stream<Map<String, Object?>>? messages})
    : notifier = notifier ?? SystemNotifier.platform(),
      _messages = messages ?? clashMessage.controller.stream;

  final Ref ref;
  final SystemNotifier notifier;
  final Stream<Map<String, Object?>> _messages;
  late final PanelNoticeCenter center = PanelNoticeCenter(sink: _deliver);
  StreamSubscription<Map<String, Object?>>? _msgSub;

  void start() {
    center.enabled = ref.read(meowSettingProvider).panelNotices;
    ref.listen<bool>(meowSettingProvider.select((s) => s.panelNotices), (prev, next) {
      center.enabled = next;
      commonPrint.log('MeowX: 主控通知：${next ? '开' : '关'}');
      if (next && prev == false) unawaited(notifier.requestPermission());
    });
    _msgSub = _messages.where((m) => m['type'] == 'meowPanelEvent').listen((m) {
      final notice = PanelNotice.fromCoreEvent(m['data']);
      if (notice != null) post(notice);
    });
  }

  /// 过开关与节流后发成系统通知；返回发没发（被关掉 / 被节流的为 false）。
  bool post(PanelNotice notice) => center.post(notice);

  void _deliver(PanelNotice notice) {
    commonPrint.log('MeowX: 主控通知「${notice.title}」${notice.body}');
    unawaited(notifier.post(tag: notice.key, title: notice.title, body: notice.body));
  }

  void dispose() {
    unawaited(_msgSub?.cancel());
  }
}

final panelNoticesProvider = Provider<PanelNotices>((ref) {
  final notices = PanelNotices(ref)..start();
  ref.onDispose(notices.dispose);
  return notices;
});
