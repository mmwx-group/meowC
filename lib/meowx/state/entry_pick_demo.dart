import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../panel/entry_pick.dart';

/// 仅 debug 生效的截图示例：`--dart-define=MEOWX_ENTRY_PICK_DEMO=true` 时，内核的 entries / pin / unpin / probe
/// 由这里的假数据回答（server 为 hk-entry.example.com、端口 50520 的节点上出现管理员的入口气泡；全是文档保留地址），
/// 主控拉取接口回固定的到出口延迟；固定深圳入口 C 12 秒后假装主控判定它异常，走一遍自动回退的提示。release 包里恒为 false。
const entryPickDemo = kDebugMode && bool.fromEnvironment('MEOWX_ENTRY_PICK_DEMO');

String? _pinned;
bool _cDown = false;
Timer? _fallback;

/// 自动回退时交给界面（[EntryPinAlerts.handle]）。
void Function(EntryPinReleased ev)? entryPickDemoRelease;

Map<String, Object?> _entry() => {
  'server': 'hk-entry.example.com',
  'ips': ['203.0.113.11'],
  'ports': [50520],
  'rev': 1794000123456,
  'chainId': 7,
  'source': 'https://panel.example.com',
  'updatedAt': DateTime.now().subtract(const Duration(minutes: 12)).millisecondsSinceEpoch,
  'active': true,
  'names': {'203.0.113.11': '香港入口 A'},
  'group': '香港入口组',
  'strategy': 'lowest_latency',
  'candidates': [
    {'ip': '203.0.113.11', 'name': '香港入口 A', 'healthy': true, 'exitMs': 38},
    {'ip': '203.0.113.12', 'name': '香港入口 B', 'healthy': true, 'exitMs': 52},
    {'ip': '198.51.100.7', 'name': '深圳入口 C', 'healthy': !_cDown, 'exitMs': 31},
    {'ip': '198.51.100.9', 'name': '广州入口 D', 'healthy': false},
  ],
  if (_pinned != null) 'pinned': {'ip': _pinned, 'pinnedAt': DateTime.now().millisecondsSinceEpoch},
};

/// 回答 entries / pin / unpin / probe；别的操作回 null（交给真的内核）。
Future<String?> entryPickDemoSend(Map<String, Object?> params) async {
  switch (params['op']) {
    case 'entries':
      return json.encode({
        'entries': [_entry()],
      });
    case 'pin':
      _pinned = params['ip'] as String?;
      _fallback?.cancel();
      if (_pinned == '198.51.100.7') {
        _fallback = Timer(const Duration(seconds: 12), () {
          _cDown = true;
          _pinned = null;
          entryPickDemoRelease?.call(
            EntryPinReleased(
              source: 'https://panel.example.com',
              chainId: 7,
              ip: '198.51.100.7',
              name: '深圳入口 C',
              group: '香港入口组',
              cause: 'unhealthy',
              following: const ['香港入口 A'],
              at: DateTime.now().millisecondsSinceEpoch,
            ),
          );
        });
      }
      return json.encode({
        'pinned': {'ip': _pinned, 'pinnedAt': 1},
      });
    case 'unpin':
      final had = _pinned != null;
      _pinned = null;
      return json.encode({'cleared': had});
    case 'probe':
      await Future<void>.delayed(const Duration(milliseconds: 600));
      return json.encode({
        'results': [
          {'ip': '203.0.113.11', 'ms': 14},
          {'ip': '203.0.113.12'},
          if (!_cDown) {'ip': '198.51.100.7', 'ms': 9},
        ],
      });
  }
  return null;
}

/// 主控拉取接口的到出口延迟（示例）。
const entryPickDemoExit = {
  7: {'203.0.113.11': 36, '203.0.113.12': 55, '198.51.100.7': 29},
};
