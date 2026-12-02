import 'dart:async';

import 'package:bett_box/meowx/panel/panel_notice.dart';
import 'package:bett_box/meowx/state/meow_settings.dart';
import 'package:bett_box/meowx/state/panel_notices.dart';
import 'package:bett_box/meowx/state/system_notifier.dart';
import 'package:bett_box/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// 主控通知在 App 这一侧：内核推来的事件 → 系统通知；设置里的开关；打开开关时申请权限。

class _Meow extends MeowSetting {
  _Meow(this.initial);

  final MeowSettings initial;

  @override
  MeowSettings build() => initial;

  @override
  void onUpdate(MeowSettings value) {}
}

class _Notifier extends SystemNotifier {
  final posted = <(String, String, String)>[];
  var permissionRequests = 0;

  @override
  Future<bool> post({required String tag, required String title, required String body}) async {
    posted.add((tag, title, body));
    return true;
  }

  @override
  Future<void> requestPermission() async => permissionRequests++;
}

void main() {
  late StreamController<Map<String, Object?>> messages;
  late _Notifier notifier;

  ProviderContainer container({bool enabled = true}) {
    messages = StreamController<Map<String, Object?>>.broadcast(sync: true);
    notifier = _Notifier();
    final c = ProviderContainer(
      overrides: [
        meowSettingProvider.overrideWith(() => _Meow(MeowSettings(panelNotices: enabled))),
        panelNoticesProvider.overrideWith((ref) {
          final n = PanelNotices(ref, notifier: notifier, messages: messages.stream)..start();
          ref.onDispose(n.dispose);
          return n;
        }),
      ],
    );
    addTearDown(c.dispose);
    addTearDown(messages.close);
    // 设置是 autoDispose 的：测试里一直看着它，免得被回收后重建成初值
    c.listen(meowSettingProvider, (_, _) {});
    c.read(panelNoticesProvider);
    return c;
  }

  Map<String, Object?> entryEvent(String server, String ip, {bool changed = true}) => {
    'type': 'meowPanelEvent',
    'data': {'kind': 'entry', 'server': server, 'ips': [ip], 'ipsChanged': changed, 'portsChanged': false, 'inConfig': true},
  };

  test('缺省开：内核推来的入口切换与文字消息发成系统通知，同一个键被节流', () {
    expect(const MeowSettings().panelNotices, isTrue);
    container();
    messages.add(entryEvent('hk.example.com', '203.0.113.8'));
    messages.add(entryEvent('hk.example.com', '203.0.113.9')); // 同一个入口 5 分钟内第二次
    messages.add(entryEvent('jp.example.com', '203.0.113.20', changed: false)); // 没变的重发
    messages.add({'type': 'meowSubChanged', 'data': {'base': 'https://panel.example.com', 'key': 'pkg:1', 'rev': 'a'}});
    messages.add({
      'type': 'meowPanelEvent',
      'data': {'kind': 'text', 'type': 'maintenance', 'title': '维护通知', 'body': '今晚重启'},
    });
    expect(notifier.posted, [
      ('entry:hk.example.com', '入口已切换', 'hk.example.com 改走 203.0.113.8'),
      ('text:maintenance:维护通知:今晚重启', '维护通知', '今晚重启'),
    ]);
  });

  test('开关：关着不发；从关拨到开时申请一次系统通知权限', () {
    final c = container(enabled: false);
    final notices = c.read(panelNoticesProvider);
    messages.add(entryEvent('hk.example.com', '203.0.113.8'));
    expect(notices.post(PanelNotice.subscriptionUpdated(name: 'AJ', reconnected: false)), isFalse);
    expect(notifier.posted, isEmpty);
    expect(notifier.permissionRequests, 0);

    c.read(meowSettingProvider.notifier).updateState((s) => s.copyWith(panelNotices: true));
    expect(notifier.permissionRequests, 1);
    expect(notices.post(PanelNotice.subscriptionUpdated(name: 'AJ', reconnected: true)), isTrue);
    expect(notifier.posted, [('sub:AJ', '订阅已更新', '主控更新了「AJ」，已换上新配置并重新连接')]);

    c.read(meowSettingProvider.notifier).updateState((s) => s.copyWith(panelNotices: false));
    messages.add(entryEvent('hk.example.com', '203.0.113.8'));
    expect(notifier.posted, hasLength(1));
    expect(notifier.permissionRequests, 1);
  });
}
