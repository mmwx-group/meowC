// 主控通知：主控实时通道来的事件发成系统通知（规格 MeowX 仓库 Design/panel-notices.md，五端同一套文字与规则；
// 这份照 MeowX 的 Realtime/PanelNotice.swift 写，用例同 PanelNoticeTests）。这里只有纯逻辑：
// 哪些事件通知、文字、节流。发系统通知在 state/system_notifier.dart，接事件在 state/panel_notices.dart。
//
// 哪些事件会通知：
// - 入口切换（主控推送的 entry_failover，且真的改了当前配置里某个节点的入口 IP / 端口）：内核就地生效，当场通知；
// - 订阅已更新（主控推送的 subscription_changed）：重拉之后内容真的换了才通知；
// - 主控的文字通知（任何带 title 的消息，类型不限）：原样显示，给以后新增的通知类型留的口子。
// 连上时的快照、主动拉取到的不通知：那不是「刚发生的事」（内核不把它们交过来，见 core/meow_realtime.go）。

/// 一条要发的通知。[key] 是节流用的键：同一个键 5 分钟内只发一次。
class PanelNotice {
  const PanelNotice({required this.key, required this.title, required this.body});

  final String key;
  final String title;
  final String body;

  /// 文字通知的标题 / 正文最多留这么多字
  static const maxTitleLength = 80;
  static const maxBodyLength = 400;

  /// 入口切换。不在当前配置里的键、IP 与端口都没变的（旧主控重连时重发的状态）不通知。
  /// [ipNames]：入口 IP → 主控里那台服务器的名字（`entry_failover.names`，老主控、普通用户的连接没有）。
  static PanelNotice? entry(EntryChange change, {Map<String, String>? ipNames}) {
    if (!change.inConfig || !(change.ipsChanged || change.portsChanged)) return null;
    final who = change.server;
    String body;
    if (change.ips.isEmpty) {
      body = '$who 恢复按域名解析';
    } else if (change.ips.length == 1) {
      final ip = change.ips.first;
      final name = ipNames?[ip] ?? '';
      body = name.isEmpty ? '$who 改走 $ip' : '$who 改走「$name」（$ip）';
    } else {
      body = '$who 改走 ${change.ips.length} 个入口地址';
    }
    final reason = change.reason ?? '';
    if (reason.isNotEmpty) body += '（$reason）';
    return PanelNotice(key: 'entry:${change.server}', title: '入口已切换', body: body);
  }

  /// 主控推送之后重拉，内容真的变了。[reconnected]：正在用这份订阅、代理开着，因此换上新配置重新连接了。
  static PanelNotice subscriptionUpdated({required String name, required bool reconnected}) => PanelNotice(
    key: 'sub:$name',
    title: '订阅已更新',
    body: '主控更新了「$name」，${reconnected ? '已换上新配置并重新连接' : '已换上新配置'}',
  );

  /// 主控直接给了标题的消息；没有标题（或全是空白）的不通知。
  static PanelNotice? text({required String type, String? title, String? body}) {
    final t = (title ?? '').trim();
    if (t.isEmpty) return null;
    final b = (body ?? '').trim();
    return PanelNotice(key: 'text:$type:$t:$b', title: _prefix(t, maxTitleLength), body: _prefix(b, maxBodyLength));
  }

  /// 内核 `meowPanelEvent` 消息的 data（内核 panelrt.NoticeEvent）→ 通知；不该通知的回 null。
  /// 内核只交推送来的、刚换上的入口切换与带标题的消息，变没变 / 在不在配置里随消息带来，在这里按规格筛。
  static PanelNotice? fromCoreEvent(Object? data) {
    if (data is! Map) return null;
    String str(String k) => data[k] is String ? data[k] as String : '';
    switch (data['kind']) {
      case 'entry':
        final server = str('server');
        if (server.isEmpty) return null;
        final ips = data['ips'];
        final names = data['names'];
        return entry(
          EntryChange(
            server: server,
            ips: [
              if (ips is List)
                for (final ip in ips)
                  if (ip is String && ip.isNotEmpty) ip,
            ],
            reason: str('reason'),
            inConfig: data['inConfig'] == true,
            ipsChanged: data['ipsChanged'] == true,
            portsChanged: data['portsChanged'] == true,
          ),
          ipNames: {
            if (names is Map)
              for (final MapEntry(:key, :value) in names.entries)
                if (value is String) key.toString(): value,
          },
        );
      case 'text':
        return text(type: str('type'), title: str('title'), body: str('body'));
    }
    return null;
  }

  static String _prefix(String s, int max) => s.runes.length <= max ? s : String.fromCharCodes(s.runes.take(max));

  @override
  bool operator ==(Object other) => other is PanelNotice && other.key == key && other.title == title && other.body == body;

  @override
  int get hashCode => Object.hash(key, title, body);

  @override
  String toString() => 'PanelNotice($key, $title, $body)';
}

/// 主控推送的一次入口变更（内核换上之后交来的）。
class EntryChange {
  const EntryChange({
    required this.server,
    required this.ips,
    this.reason,
    this.inConfig = true,
    this.ipsChanged = true,
    this.portsChanged = false,
  });

  /// 入口键 = 订阅里节点的 server（规范化后的）
  final String server;

  /// 新的入口 IP；空 = 撤销覆盖，回到按域名解析
  final List<String> ips;
  final String? reason;

  /// 键在当前配置里（有节点的 server 等于它、端口也对得上）
  final bool inConfig;

  /// IP 集合真变了（同一组 IP 换了个 rev 的重发为 false）
  final bool ipsChanged;

  /// 入口端口变了（链上加 / 删了节点；IP 可能没变）
  final bool portsChanged;

  EntryChange copyWith({List<String>? ips, String? Function()? reason, bool? inConfig, bool? ipsChanged, bool? portsChanged}) =>
      EntryChange(
        server: server,
        ips: ips ?? this.ips,
        reason: reason == null ? this.reason : reason(),
        inConfig: inConfig ?? this.inConfig,
        ipsChanged: ipsChanged ?? this.ipsChanged,
        portsChanged: portsChanged ?? this.portsChanged,
      );
}

/// 通知的开关、节流与出口：过了开关与节流的交给 [sink]（App 里是发系统通知，测试里换成记录）。
class PanelNoticeCenter {
  PanelNoticeCenter({required this.sink, DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// 同一个键两次通知之间至少隔这么久
  static const minInterval = Duration(minutes: 5);

  /// 记着的键超过这么多就把过了节流期的清掉
  static const _maxKeys = 256;

  final void Function(PanelNotice notice) sink;
  final DateTime Function() _now;
  final _lastPosted = <String, DateTime>{};

  /// 设置里的「主控通知」开关（缺省开）
  bool enabled = true;

  /// 过开关与节流后发出去；返回发没发。
  bool post(PanelNotice notice) {
    if (!enabled) return false;
    final now = _now();
    final last = _lastPosted[notice.key];
    if (last != null && now.difference(last) < minInterval) return false;
    if (_lastPosted.length >= _maxKeys) _lastPosted.removeWhere((_, at) => now.difference(at) >= minInterval);
    _lastPosted[notice.key] = now;
    sink(notice);
    return true;
  }
}
