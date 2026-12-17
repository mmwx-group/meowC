import 'package:bett_box/meowx/panel/panel_notice.dart';
import 'package:flutter_test/flutter_test.dart';

// 主控通知：哪些事件通知、文字、节流（规格 MeowX 仓库 Design/panel-notices.md；用例同 MeowX 的 PanelNoticeTests）。

void main() {
  test('入口切换的文字；不在配置里 / 没变化的不通知', () {
    var change = const EntryChange(server: 'hk.example.com', ips: ['203.0.113.8']);
    expect(PanelNotice.entry(change)?.body, 'hk.example.com 改走 203.0.113.8');
    expect(
      PanelNotice.entry(change, ipNames: {'203.0.113.8': '香港 B'})?.body,
      'hk.example.com 改走「香港 B」（203.0.113.8）',
    );
    // 名称表里没有这个 IP、名字是空的：只写 IP
    expect(PanelNotice.entry(change, ipNames: {'203.0.113.9': '香港 C', '203.0.113.8': ''})?.body, 'hk.example.com 改走 203.0.113.8');
    change = change.copyWith(ips: ['203.0.113.8', '203.0.113.9'], reason: () => '入口故障');
    expect(
      PanelNotice.entry(change),
      const PanelNotice(key: 'entry:hk.example.com', title: '入口已切换', body: 'hk.example.com 改走 2 个入口地址（入口故障）'),
    );
    change = change.copyWith(ips: [], reason: () => null);
    expect(PanelNotice.entry(change)?.body, 'hk.example.com 恢复按域名解析');
    change = change.copyWith(inConfig: false);
    expect(PanelNotice.entry(change), isNull);
    change = change.copyWith(inConfig: true, ipsChanged: false);
    expect(PanelNotice.entry(change), isNull);
    change = change.copyWith(portsChanged: true);
    expect(PanelNotice.entry(change), isNotNull);
  });

  test('订阅与文字通知的文字', () {
    expect(PanelNotice.subscriptionUpdated(name: 'AJ', reconnected: true).body, '主控更新了「AJ」，已换上新配置并重新连接');
    expect(
      PanelNotice.subscriptionUpdated(name: 'AJ', reconnected: false),
      const PanelNotice(key: 'sub:AJ', title: '订阅已更新', body: '主控更新了「AJ」，已换上新配置'),
    );
    expect(
      PanelNotice.text(type: 'notice', title: ' 维护通知 ', body: '今晚 2 点重启'),
      const PanelNotice(key: 'text:notice:维护通知:今晚 2 点重启', title: '维护通知', body: '今晚 2 点重启'),
    );
    expect(PanelNotice.text(type: 'notice', body: '没有标题'), isNull);
    expect(PanelNotice.text(type: 'notice', title: '  \n', body: '标题全是空白'), isNull);
    expect(PanelNotice.text(type: 'notice', title: '只有标题')?.body, '');
  });

  test('文字通知：标题截到 80 字、正文截到 400 字（按字，不按 UTF-16 单元）', () {
    final n = PanelNotice.text(type: 'notice', title: '题' * 100, body: '😀' * 500)!;
    expect(n.title, '题' * 80);
    expect(n.body, '😀' * 400);
    // 键用没截过的原文：只差在第 80 字之后的两条是两条
    expect(n.key, 'text:notice:${'题' * 100}:${'😀' * 500}');
  });

  test('同一个键 5 分钟内只发一次；关着不发', () {
    final posted = <PanelNotice>[];
    var now = DateTime.fromMillisecondsSinceEpoch(1000000 * 1000);
    final t0 = now;
    final center = PanelNoticeCenter(sink: posted.add, now: () => now);
    const a = PanelNotice(key: 'entry:a', title: '入口已切换', body: '1');
    expect(center.post(a), isTrue);
    now = t0.add(const Duration(seconds: 299));
    expect(center.post(a), isFalse);
    now = t0.add(const Duration(seconds: 10));
    expect(center.post(const PanelNotice(key: 'entry:b', title: '入口已切换', body: '2')), isTrue);
    now = t0.add(const Duration(seconds: 301));
    expect(center.post(a), isTrue);
    center.enabled = false;
    now = t0.add(const Duration(seconds: 1000));
    expect(center.post(a), isFalse);
    expect(posted.map((n) => n.body), ['1', '2', '1']);
    // 关着时没发的不占节流：打开后马上能发
    center.enabled = true;
    expect(center.post(a), isTrue);
  });

  test('记着的键很多时清掉过了节流期的，没过期的照样拦', () {
    final posted = <PanelNotice>[];
    var now = DateTime(2026, 12, 2, 12);
    final center = PanelNoticeCenter(sink: posted.add, now: () => now);
    for (var i = 0; i < 300; i++) {
      expect(center.post(PanelNotice(key: 'k$i', title: 't', body: '')), isTrue);
    }
    expect(center.post(const PanelNotice(key: 'k299', title: 't', body: '')), isFalse);
    now = now.add(const Duration(minutes: 6));
    expect(center.post(const PanelNotice(key: 'fresh', title: 't', body: '')), isTrue);
    expect(center.post(const PanelNotice(key: 'k0', title: 't', body: '')), isTrue);
    expect(center.post(const PanelNotice(key: 'fresh', title: 't', body: '')), isFalse);
  });

  group('内核 meowPanelEvent', () {
    test('推送的入口切换：变了、在配置里才通知', () {
      Map<String, Object?> ev({bool ipsChanged = true, bool portsChanged = false, bool inConfig = true, Object? ips, Object? names}) => {
        'kind': 'entry',
        'base': 'https://panel.example.com',
        'server': 'hk.example.com',
        'ips': ips ?? ['203.0.113.8'],
        'names': ?names,
        'reason': '入口故障',
        'ipsChanged': ipsChanged,
        'portsChanged': portsChanged,
        'inConfig': inConfig,
      };
      expect(
        PanelNotice.fromCoreEvent(ev(names: {'203.0.113.8': '香港 B'})),
        const PanelNotice(key: 'entry:hk.example.com', title: '入口已切换', body: 'hk.example.com 改走「香港 B」（203.0.113.8）（入口故障）'),
      );
      expect(PanelNotice.fromCoreEvent(ev(ips: const <Object?>[]))?.body, 'hk.example.com 恢复按域名解析（入口故障）');
      expect(PanelNotice.fromCoreEvent(ev(ips: ['203.0.113.8', '203.0.113.9']))?.body, 'hk.example.com 改走 2 个入口地址（入口故障）');
      // 同一组 IP 换了个 rev 的重发、不在当前配置里的键
      expect(PanelNotice.fromCoreEvent(ev(ipsChanged: false)), isNull);
      expect(PanelNotice.fromCoreEvent(ev(inConfig: false)), isNull);
      // 只有端口变了也算
      expect(PanelNotice.fromCoreEvent(ev(ipsChanged: false, portsChanged: true)), isNotNull);
      // 字段缺了 / 形状不对：不通知，不抛错
      expect(PanelNotice.fromCoreEvent({'kind': 'entry', 'ips': ['203.0.113.8'], 'ipsChanged': true, 'inConfig': true}), isNull);
      expect(PanelNotice.fromCoreEvent({'kind': 'entry', 'server': 'hk.example.com', 'ips': 'x'}), isNull);
    });

    test('带标题的消息原样通知；别的不通知', () {
      expect(
        PanelNotice.fromCoreEvent({'kind': 'text', 'base': 'https://panel.example.com', 'type': 'maintenance', 'title': '维护通知', 'body': '今晚重启'}),
        const PanelNotice(key: 'text:maintenance:维护通知:今晚重启', title: '维护通知', body: '今晚重启'),
      );
      expect(PanelNotice.fromCoreEvent({'kind': 'text', 'type': 'maintenance', 'body': '没有标题'}), isNull);
      expect(PanelNotice.fromCoreEvent({'kind': 'other', 'title': 'x'}), isNull);
      expect(PanelNotice.fromCoreEvent({'kind': 'po0_changed', 'base': 'https://panel.example.com'}), isNull);
      expect(PanelNotice.fromCoreEvent(null), isNull);
      expect(PanelNotice.fromCoreEvent('entry'), isNull);
    });
  });
}
