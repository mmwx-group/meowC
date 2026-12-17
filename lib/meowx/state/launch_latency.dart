import 'dart:async';
import 'dart:math';

import 'package:bett_box/common/delay_test.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:bett_box/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../pages/proxies/proxies_page.dart' show allLeafProxies;
import 'log_source.dart';

final launchLatencyProvider = Provider<LaunchLatencyTest>(LaunchLatencyTest.new);

/// 冷启动后给全部节点测一次延迟（同 macOS / iOS）：节点与超时和节点页「全部测速」一样，一次启动只测一轮，切回前台不重测。
/// 用户同时手动测也不会重复发——同一节点的请求在 delayTest 里合并。
///
/// 每次只交给 delayTest 10 个（同 iOS / 核心健康检查的并发），不像手动那样一次 250 个：几百个请求一起发会占住主线程
/// 好几秒（模拟器实测 300 个节点卡 4 秒），刚启动时界面就不跟手；卡过 6 秒时外层超时先到，测好的也全部记成超时。
class LaunchLatencyTest {
  LaunchLatencyTest(
    this._ref, {
    this.test = delayTest,
    this.refreshGroups = _refreshGroups,
    this.settleWindow = const Duration(seconds: 20),
  });

  final Ref _ref;
  final Future<void> Function(List<Proxy> proxies) test;
  final Future<void> Function() refreshGroups;
  final Duration settleWindow;
  static const _batch = 10;
  bool _tested = false;

  /// 排在正在进行的「应用配置」后面（同一把锁），等到时内核已经换好配置
  static Future<void> _refreshGroups() => globalState.appController.updateGroups();

  /// initProvider 置真之后调（代理组已经拉到）。
  Future<void> run() async {
    if (_tested) return;
    _tested = true;
    // 到期的配置启动时在后台自动更新，更新完重新应用会清空延迟表，刚测的结果就没了：
    // 启动后这一小段时间里被清空过，就等新配置生效再测一轮（只补一次）
    final cleared = Completer<void>();
    final sub = _ref.listen(delayDataSourceProvider, (_, next) {
      if (next.isEmpty && !cleared.isCompleted) cleared.complete();
    });
    final window = Future<void>.delayed(settleWindow);
    try {
      await _testAll(stop: () => cleared.isCompleted);
      await Future.any([cleared.future, window]);
    } finally {
      sub.close();
    }
    if (!cleared.isCompleted) return;
    await refreshGroups();
    await _testAll(stop: () => false);
  }

  /// [stop]：延迟表已被清空，这一轮剩下的不用测了，等着补测整轮
  Future<void> _testAll({required bool Function() stop}) async {
    final leaves = allLeafProxies(_ref.read(currentGroupsStateProvider).value);
    if (leaves.isEmpty) return;
    meowLog('启动自动测速：${leaves.length} 个节点');
    try {
      for (var i = 0; i < leaves.length && !stop(); i += _batch) {
        await test(leaves.sublist(i, min(i + _batch, leaves.length)));
      }
    } catch (e) {
      meowLog('启动自动测速中断：$e');
    }
  }
}
