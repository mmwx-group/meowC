import 'dart:async';

import 'package:bett_box/clash/clash.dart';
import 'package:bett_box/common/common.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/subscription_meta.dart';
import '../panel/account.dart';
import '../panel/entry_pick.dart';
import '../panel/node_match.dart';
import '../panel/realtime.dart';
import 'entry_pick_demo.dart';
import 'meow_settings.dart';
import 'realtime_sync.dart';

// 管理员自选转发链入口（规格 MeowX 仓库 Design/entry-pick.md）在 App 这一侧的状态：
// - 固定 / 恢复跟随主控 / 测本机延迟：经内核（core/meow_realtime.go 的 pin / unpin / probe），做完立刻重取覆盖表；
// - 打开气泡时经加密 RPC 拉一次 `GET /user/forward/entry-state` 取最新的到出口延迟（exitMs 变化主控不推）；
// - 自动回退：内核经 meowPanelEvent 交来 kind = entry_pin_released，App 在前台时弹 App 内提示（不发系统通知），
//   日志内核已经记了一行。

/// 主控拉取接口里各链的最新 exitMs（chainId → IP → 毫秒）。只有登录的就是 [source] 这个主控时才拉；拿不到回空表。
typedef EntryExitFetcher = Future<Map<int, Map<String, int>>> Function(String source);

final entryExitFetcherProvider = Provider<EntryExitFetcher>((ref) {
  return (source) async {
    if (entryPickDemo) return entryPickDemoExit;
    final a = ref.read(meowSettingProvider).account;
    final login = PanelLogin.of(a.host, a.token);
    if (login == null || login.base != normalizePanelBase(source)) return const {};
    final client = ref.read(panelClientProvider);
    if (client == null) return const {};
    try {
      return parseEntryStateExitMs(await client.entryState(login.token));
    } catch (e) {
      commonPrint.log('MeowX: 取转发链入口的到出口延迟失败 $e');
      return const {};
    }
  };
});

/// 固定 / 恢复跟随主控（回错误文字，成功回 null）。做完重取覆盖表，节点上的小标马上换。
class EntryPickActions {
  EntryPickActions(this.ref);

  final Ref ref;

  CoreRealtime get _core => ref.read(coreRealtimeProvider);

  Future<String?> pin(EntryOverride e, String ip) async {
    String? err;
    try {
      err = await _core.pin(source: e.source, chainId: e.chainId, ip: ip);
    } catch (x) {
      err = '$x';
    }
    await ref.read(entryOverridesProvider.notifier).refresh(force: true);
    return err;
  }

  Future<void> unpin(EntryOverride e) async {
    try {
      await _core.unpin(source: e.source, chainId: e.chainId);
    } catch (x) {
      commonPrint.log('MeowX: 恢复跟随主控失败 $x');
    }
    await ref.read(entryOverridesProvider.notifier).refresh(force: true);
  }

  Future<Map<String, int?>?> probe(EntryOverride e) async {
    try {
      return await _core.probe(source: e.source, chainId: e.chainId);
    } catch (x) {
      commonPrint.log('MeowX: 测入口延迟失败 $x');
      return null;
    }
  }
}

final entryPickActionsProvider = Provider<EntryPickActions>(EntryPickActions.new);

/// 这条链（[source], [chainId]）用到的节点名里排第一个的（回退提醒「换一个入口」时打开它的气泡）。
String? nodeOfChain(List<EntryOverride> entries, Map<String, NodeMatchKey?> nodes, String source, int chainId) {
  final chain = [for (final e in entries) if (e.chainId == chainId && (source.isEmpty || e.source == source)) e];
  if (chain.isEmpty) return null;
  final names = nodes.keys.toList()..sort();
  for (final name in names) {
    final k = nodes[name];
    if (k != null && entryOverrideFor(k.server, chain, port: k.port) != null) return name;
  }
  return null;
}

/// 回退提醒的出口：App 内弹窗（界面在 pages/proxies/entry_badge.dart 的 [showEntryPinReleased]）。测试里换掉。
typedef EntryPinReleasedPresenter = void Function(EntryPinReleased ev, String? nodeName);

/// 内核交来的「入口固定已解除」：重取覆盖表；App 在前台时提示（不在前台只有内核那行日志）。
class EntryPinAlerts {
  EntryPinAlerts(this.ref, {Stream<Map<String, Object?>>? messages, this.presenter, bool Function()? foreground})
    : _messages = messages ?? clashMessage.controller.stream,
      // 启动后还没有过生命周期变化时 lifecycleState 为 null（同 mesh.dart 的判断：算前台）
      _foreground = foreground ?? _isForeground;

  static bool _isForeground() {
    final s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  final Ref ref;
  final Stream<Map<String, Object?>> _messages;
  final bool Function() _foreground;
  EntryPinReleasedPresenter? presenter;
  StreamSubscription<Map<String, Object?>>? _sub;

  void start() {
    if (entryPickDemo) entryPickDemoRelease = (ev) => unawaited(handle(ev));
    _sub = _messages.where((m) => m['type'] == 'meowPanelEvent').listen((m) {
      final ev = EntryPinReleased.fromCoreEvent(m['data']);
      if (ev != null) unawaited(handle(ev));
    });
  }

  Future<void> handle(EntryPinReleased ev) async {
    final entries = ref.read(entryOverridesProvider.notifier);
    await entries.refresh(force: true);
    if (!_foreground()) {
      commonPrint.log('MeowX: 入口固定已解除（${ev.title}），App 不在前台，不弹提示');
      return;
    }
    final node = nodeOfChain(ref.read(entryOverridesProvider), ref.read(localNodeKeysProvider), ev.source, ev.chainId);
    final show = presenter;
    if (show != null) {
      show(ev, node);
    } else {
      commonPrint.log('MeowX: 入口固定已解除，但没有界面能提示（${ev.title}）');
    }
  }

  void dispose() {
    unawaited(_sub?.cancel());
  }
}

final entryPinAlertsProvider = Provider<EntryPinAlerts>((ref) {
  final alerts = EntryPinAlerts(ref)..start();
  ref.onDispose(alerts.dispose);
  return alerts;
});
