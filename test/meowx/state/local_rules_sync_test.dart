import 'dart:async';

import 'package:bett_box/meowx/panel/client.dart';
import 'package:bett_box/meowx/state/custom_rules.dart';
import 'package:bett_box/meowx/state/local_rules_sync.dart';
import 'package:bett_box/models/meow.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// 本地规则同步到主控的状态机：预览 → 确认 → 写入，同步状态落盘；主控换成替身。界面上的流程在 pages/custom_rules_test.dart。

const _target = LocalRulesTarget(base: 'https://panel.example', token: 't', subKey: 'pkg:27', scope: 'panel.example|pkg:27', name: 'Pro');

class _MemoryStorage extends LocalRulesSyncStorage {
  _MemoryStorage([this.saved = const LocalRulesSyncState()]);
  LocalRulesSyncState saved;
  var writes = 0;

  @override
  Future<LocalRulesSyncState> read() async => saved;

  @override
  Future<void> write(LocalRulesSyncState state) async {
    saved = state;
    writes++;
  }
}

typedef _Reply = ({int status, Map<String, dynamic>? body});

void main() {
  final rules = [
    localRule(value: 'openai.com', match: MeowRuleMatch.suffix, action: MeowRuleAction.proxy, group: 'AI'),
    localRule(value: 'a.example', match: MeowRuleMatch.domain, action: MeowRuleAction.direct),
  ];
  const ok = {
    'success': true,
    'subscription': {'ok': true, 'name': 'Pro'},
    'counts': {'add': 2, 'remote_total': 2},
  };

  late _MemoryStorage storage;
  late List<(String, Map<String, dynamic>)> calls;
  late FutureOr<_Reply> Function(String path, Map<String, dynamic> payload) answer;

  ProviderContainer container({LocalRulesAvailability availability = (target: _target, reason: null), _MemoryStorage? saved}) {
    storage = saved ?? _MemoryStorage();
    calls = [];
    answer = (_, _) => (status: 200, body: ok);
    final c = ProviderContainer(
      overrides: [
        localRulesAvailabilityProvider.overrideWithValue(availability),
        localRulesSyncStorageProvider.overrideWithValue(storage),
        localRulesRpcProvider.overrideWithValue((target, path, payload) async {
          calls.add((path, payload));
          return answer(path, payload);
        }),
      ],
    );
    addTearDown(c.dispose);
    c.listen(localRulesSyncProvider, (_, _) {});
    return c;
  }

  test('启动时读回落盘的同步状态', () async {
    final saved = const LocalRulesSyncState().marking(synced: [customRuleId(rules[0])], rules: rules, scope: _target.scope);
    final c = container(saved: _MemoryStorage(saved));
    expect(c.read(localRulesSyncProvider).state, const LocalRulesSyncState());
    await pumpEventQueue();
    expect(c.read(localRulesSyncProvider).state, saved);
    expect(c.read(localRulesSyncProvider).state.unsyncedCount(rules, _target.scope), 1);
  });

  test('预览 → 确认：sync 的应答里 synced 的那几条记成已同步并落盘；没预览过不能直接写', () async {
    final c = container();
    final sync = c.read(localRulesSyncProvider.notifier);
    await sync.sync(rules);
    expect(calls, isEmpty);

    await sync.preview(rules);
    expect(c.read(localRulesSyncProvider).phase, LocalRulesPhase.ready);
    expect(c.read(localRulesSyncProvider).reply?.subscriptionName, 'Pro');
    expect(calls.single.$1, localRulesPreviewPath);

    answer = (_, _) => (
      status: 200,
      body: {
        ...ok,
        'synced': [
          {'match': 'suffix', 'value': 'openai.com'},
        ],
      },
    );
    await sync.sync(rules);
    expect(calls.last.$1, localRulesSyncPath);
    final view = c.read(localRulesSyncProvider);
    expect(view.phase, LocalRulesPhase.done);
    expect(view.state.isSynced(rules[0], _target.scope), isTrue);
    expect(view.state.isSynced(rules[1], _target.scope), isFalse);
    expect(storage.saved, view.state);
    expect(storage.writes, 1);
  });

  test('写入途中离开了同步页：结果照样记下，页面状态不动；回来的旧预览作废', () async {
    final c = container();
    final sync = c.read(localRulesSyncProvider.notifier);
    final session = sync.open(rules);
    await pumpEventQueue();
    expect(c.read(localRulesSyncProvider).phase, LocalRulesPhase.ready);

    final gate = Completer<_Reply>();
    answer = (_, _) => gate.future;
    final writing = sync.sync(rules);
    expect(c.read(localRulesSyncProvider).phase, LocalRulesPhase.syncing);
    sync.close(session);
    expect(c.read(localRulesSyncProvider).phase, LocalRulesPhase.idle);
    gate.complete((
      status: 200,
      body: {
        ...ok,
        'synced': [
          {'match': 'domain', 'value': 'a.example'},
        ],
      },
    ));
    await writing;
    expect(c.read(localRulesSyncProvider).phase, LocalRulesPhase.idle);
    expect(storage.saved.isSynced(rules[1], _target.scope), isTrue);

    // 旧的一页晚到的 close 不动新开的一页
    final next = sync.open(rules);
    sync.close(session);
    expect(c.read(localRulesSyncProvider).phase, LocalRulesPhase.loading);
    sync.close(next);
    expect(c.read(localRulesSyncProvider).phase, LocalRulesPhase.idle);
  });

  test('出错：连不上、主控太旧、登录过期、主控拒绝各是各的种类；换「没有的组」的处理方式会重新预览', () async {
    final c = container();
    final sync = c.read(localRulesSyncProvider.notifier);
    Future<LocalRulesFailure?> failure(FutureOr<_Reply> Function() reply) async {
      answer = (_, _) => reply();
      await sync.preview(rules);
      expect(c.read(localRulesSyncProvider).phase, LocalRulesPhase.failed);
      return c.read(localRulesSyncProvider).failure;
    }

    // 主控客户端抛的错自带说明，原样给用户看
    expect(
      await failure(() => throw const PanelException('无法连接主控：超时')),
      const LocalRulesFailure(LocalRulesFailureKind.message, message: '无法连接主控：超时'),
    );
    expect(await failure(() => throw StateError('x')), const LocalRulesFailure(LocalRulesFailureKind.unreachable));
    expect(await failure(() => (status: 404, body: null)), const LocalRulesFailure(LocalRulesFailureKind.unsupported));
    expect(await failure(() => (status: 401, body: {'error': 'unauthorized'})), const LocalRulesFailure(LocalRulesFailureKind.expired));
    expect(
      await failure(() => (status: 200, body: {'success': false, 'error': '请求里的规则太多'})),
      const LocalRulesFailure(LocalRulesFailureKind.message, message: '请求里的规则太多'),
    );

    answer = (_, _) => (status: 200, body: ok);
    calls.clear();
    await sync.setOnMissing(LocalRulesOnMissing.main, rules);
    expect(calls.single.$2['on_missing'], 'main');
    expect(c.read(localRulesSyncProvider).phase, LocalRulesPhase.ready);
    await sync.setOnMissing(LocalRulesOnMissing.main, rules);
    expect(calls.length, 1); // 没变不重发
    sync.reset();
    expect(c.read(localRulesSyncProvider).onMissing, LocalRulesOnMissing.skip);
  });

  test('从主控删一条：只带 remove 的同步；现在不能同步时直接给原因；本机删掉的规则不再记同步状态', () async {
    final saved = const LocalRulesSyncState().marking(synced: [customRuleId(rules[1])], rules: rules, scope: _target.scope);
    final c = container(saved: _MemoryStorage(saved));
    await pumpEventQueue();
    final sync = c.read(localRulesSyncProvider.notifier);
    expect(await sync.removeRemote(rules[1]), isNull);
    expect(calls.single.$1, localRulesSyncPath);
    expect(calls.single.$2, {
      'sub_key': 'pkg:27',
      'rules': <Object>[],
      'remove': [
        {'match': 'domain', 'value': 'a.example'},
      ],
      'on_missing': 'skip',
    });
    answer = (_, _) => (status: 500, body: {'success': false, 'error': '写入失败'});
    expect(await sync.removeRemote(rules[1]), const LocalRulesFailure(LocalRulesFailureKind.message, message: '写入失败'));

    sync.forget(customRuleId(rules[1]));
    expect(c.read(localRulesSyncProvider).state.entries, isEmpty);
    expect(storage.saved.entries, isEmpty);
    sync.forget('domain:none');
    expect(storage.writes, 1);

    final offline = container(availability: (target: null, reason: LocalRulesUnavailable.notLoggedIn));
    expect(
      await offline.read(localRulesSyncProvider.notifier).removeRemote(rules[1]),
      const LocalRulesFailure(LocalRulesFailureKind.unavailable),
    );
    await offline.read(localRulesSyncProvider.notifier).preview(rules);
    expect(calls, isEmpty);
  });
}
