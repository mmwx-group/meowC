// 代理延迟测试的调度（原 Bettbox 的 lib/views/proxies/common.dart，2026-11-17 删掉 Bettbox 界面时挪到这里）：
// 节点页、代理组测速钮、托盘菜单与 ClashManager 都用它；原文件里只给旧代理页排版用的几个函数没有搬过来。
import 'dart:async';
import 'dart:collection';

import 'package:bett_box/clash/clash.dart';
import 'package:bett_box/common/common.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/state.dart';

import 'package:flutter/foundation.dart';

class DelayTestCoordinator extends ChangeNotifier {
  String? _testingGroupName;

  String? get testingGroupName => _testingGroupName;

  bool get isTesting => _testingGroupName != null;

  bool isTestingGroup(String groupName) => _testingGroupName == groupName;

  Future<bool> run(String groupName, Future<void> Function() action) async {
    if (isTesting) {
      return false;
    }

    _testingGroupName = groupName;
    notifyListeners();
    try {
      await action();
      return true;
    } finally {
      _testingGroupName = null;
      notifyListeners();
    }
  }
}

final delayTestCoordinator = DelayTestCoordinator();

@immutable
class DelayTestTarget {
  final String name;
  final String url;

  const DelayTestTarget({required this.name, required this.url});

  @override
  bool operator ==(Object other) {
    return other is DelayTestTarget && other.name == name && other.url == url;
  }

  @override
  int get hashCode => Object.hash(name, url);
}

class DelayTestRequestPool {
  final Map<DelayTestTarget, Future<Delay>> _pendingRequests = {};

  int get pendingCount => _pendingRequests.length;

  Future<Delay> run(DelayTestTarget target, Future<Delay> Function() action) {
    final pendingRequest = _pendingRequests[target];
    if (pendingRequest != null) {
      return pendingRequest;
    }

    final request = action();
    _pendingRequests[target] = request;
    return request.whenComplete(() {
      if (identical(_pendingRequests[target], request)) {
        _pendingRequests.remove(target);
      }
    });
  }
}

final _delayTestRequestPool = DelayTestRequestPool();

/// MeowX：批量测速的并发名额，先到先得，空出一个补一个。
class DelayTestGate {
  DelayTestGate(this.limit);

  final int limit;
  int _running = 0;
  final _waiting = Queue<Completer<void>>();

  Future<T> run<T>(Future<T> Function() action) async {
    if (_running < limit) {
      _running++;
    } else {
      // 名额由跑完的那个直接转交，_running 不变
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    try {
      return await action();
    } finally {
      if (_waiting.isEmpty) {
        _running--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }
}

/// MeowX：所有批量测速共用，同时最多 50 个，与核心的测速并发（core/common.go 的 mBatch）一致。
/// 多发的只会在核心里排队，而 asyncTestDelay 的 6 秒从发出就算：排得久的正常节点还没开始测就被记成超时。
/// 单独点一个节点（proxyDelayTest）不排这个队。
final _batchGate = DelayTestGate(50);

/// MeowX：有没有界面发起的测速还在等结果（ClashManager.onDelay 据此决定要不要为这条 delay 消息再排一趟拉代理组）。
bool get hasPendingDelayTest => _delayTestRequestPool.pendingCount > 0;

Future<void> proxyDelayTest(Proxy proxy, [String? testUrl]) async {
  if (_isNonTestableProxy(proxy)) return;
  final appController = globalState.appController;
  final state = appController.getProxyCardState(proxy.name);
  final url = appController.getRealTestUrl(
    state.testUrl.getSafeValue(testUrl ?? ''),
  );
  if (state.proxyName.isEmpty) {
    return;
  }
  await _testProxyDelay(DelayTestTarget(name: state.proxyName, url: url));
  appController.addSortNum();
  appController.updateGroupsDebounce();   // MeowX：fallback / url-test 的当前节点随测速结果变化
}

Future<Delay> _testProxyDelay(DelayTestTarget target) {
  return _delayTestRequestPool.run(target, () async {
    final appController = globalState.appController;
    appController.setDelay(Delay(url: target.url, name: target.name, value: 0));
    // MeowX：测速方式由「设置 → 测速方式」决定（HTTPS 延迟 / 真连接 / TCPing）
    final delay = await clashCore.getDelay(
      target.url,
      target.name,
      mode: globalState.config.meow.latencyMode.wireName,
    );
    appController.setDelay(delay);
    return delay;
  });
}

bool _isNonTestableProxyName(String proxyName) {
  final name = proxyName.toUpperCase();
  return name == 'REJECT' || name == 'REJECT-DROP' || name == 'PASS';
}

bool _isNonTestableProxyType(String proxyType) {
  return proxyType.toUpperCase() == 'REMATCH';
}

bool _isNonTestableProxy(Proxy proxy) {
  return _isNonTestableProxyName(proxy.name) ||
      _isNonTestableProxyType(proxy.type);
}

// MeowX：名字 → 类型（组名给组类型，节点名给节点类型；同名取遍历中先遇到的，与原来逐个线性查找的结果一致）。
// 批量测速前建一次，不再为每个节点把全部组的全部成员扫一遍。
Map<String, String> _proxyTypeMap() {
  final types = <String, String>{};
  for (final group in globalState.appController.getCurrentGroups()) {
    types.putIfAbsent(group.name, () => group.type.name);
    for (final proxy in group.all) {
      types.putIfAbsent(proxy.name, () => proxy.type);
    }
  }
  return types;
}

Future<void> delayTest(
  List<Proxy> proxies, {
  String? testUrl,
  String? groupName,
  Future<void> Function()? onDelayUpdated,
}) async {
  Future<void> runTest() async {
    final appController = globalState.appController;
    final targets = <DelayTestTarget>{};
    late final proxyTypes = _proxyTypeMap();
    for (final proxy in proxies) {
      if (_isNonTestableProxy(proxy)) {
        continue;
      }
      final state = appController.getProxyCardState(proxy.name);
      final url = appController.getRealTestUrl(
        state.testUrl.getSafeValue(testUrl ?? ''),
      );
      final name = state.proxyName;
      if (name.isEmpty ||
          _isNonTestableProxyName(name) ||
          _isNonTestableProxyType(proxyTypes[name] ?? '')) {
        continue;
      }
      targets.add(DelayTestTarget(name: name, url: url));
    }

    // 按实际节点和实际测试地址创建任务，避免多个代理组别名重复测速。
    final delayTasks = targets.map((target) {
      return () async {
        await _testProxyDelay(target);
        await onDelayUpdated?.call();
      };
    }).toList();

    await Future.wait(delayTasks.map(_batchGate.run));
    appController.addSortNum();
    appController.updateGroupsDebounce();
  }

  if (groupName == null || groupName.isEmpty) {
    await runTest();
    return;
  }
  await delayTestCoordinator.run(groupName, runTest);
}
