// 本地规则同步到主控（规格 MeowX 仓库 Design/local-rules.md §3）的状态与 I/O：只上传、用户手动点、先预览再确认。
// 写到哪里由主控按身份定（当前订阅；管理员且订阅关联了模板时同时写模板），这里只管把本机的规则发过去、
// 把主控的预览摆给界面，以及记住哪些规则已经同步过（[LocalRulesSyncState]，本机偏好）。纯逻辑在 panel/local_rules.dart。

import 'dart:async';
import 'dart:convert';

import 'package:bett_box/common/common.dart';
import 'package:bett_box/models/meow.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/subscription_meta.dart';
import '../panel/account.dart';
import '../panel/client.dart';
import '../panel/local_rules.dart';
import 'custom_rules.dart';
import 'meow_settings.dart';
import 'subscription_meta_store.dart';

export '../panel/local_rules.dart';

/// 能不能同步到主控（见 [localRulesAvailability]）：跟着登录状态、当前订阅档、它记下的应答头变。
final localRulesAvailabilityProvider = Provider<LocalRulesAvailability>((ref) {
  void changed() => ref.invalidateSelf();
  subscriptionMetaStore.metas.addListener(changed);
  ref.onDispose(() => subscriptionMetaStore.metas.removeListener(changed));
  final account = ref.watch(meowSettingProvider.select((s) => (s.account.host, s.account.token)));
  final profile = ref.watch(currentProfileProvider.select((p) => p == null ? null : (p.id, p.url, p.label ?? p.id)));
  return localRulesAvailability(
    host: account.$1,
    token: account.$2,
    profileUrl: profile?.$2,
    profileName: profile?.$3 ?? '',
    meta: profile == null
        ? null
        : SubscriptionProfileRef(id: profile.$1, url: profile.$2, meta: subscriptionMetaStore.metas.value[profile.$1]).currentMeta,
  );
});

/// 向主控发一次本地规则的请求（测试里换掉）。应答不是 JSON 对象时 body 为 null；连不上抛 [PanelException]。
typedef LocalRulesRpc =
    Future<({int status, Map<String, dynamic>? body})> Function(LocalRulesTarget target, String path, Map<String, dynamic> payload);

final localRulesRpcProvider = Provider<LocalRulesRpc>((ref) {
  return (target, path, payload) async {
    final client = ref.read(panelClientProvider) ?? PanelClient(target.base);
    final r = await client.rpcWithStatus(path, payload: payload, token: target.token);
    return (status: r.status, body: r.body.isEmpty ? null : r.body);
  };
});

/// 同步状态落盘（本机偏好，不随 WebDAV 备份走；测试里换成内存的）。
class LocalRulesSyncStorage {
  const LocalRulesSyncStorage();

  static const _key = 'meowx.localRulesSync';

  Future<LocalRulesSyncState> read() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      return raw == null ? const LocalRulesSyncState() : LocalRulesSyncState.fromJson(json.decode(raw));
    } catch (_) {
      return const LocalRulesSyncState();
    }
  }

  Future<void> write(LocalRulesSyncState state) async {
    try {
      await (await SharedPreferences.getInstance()).setString(_key, json.encode(state.toJson()));
    } catch (e) {
      commonPrint.log('MeowX: 存本地规则同步状态失败 $e');
    }
  }
}

final localRulesSyncStorageProvider = Provider<LocalRulesSyncStorage>((ref) => const LocalRulesSyncStorage());

enum LocalRulesPhase {
  idle,
  loading,

  /// 预览拿到了，等用户确认
  ready,
  syncing,
  done,
  failed,
}

/// 同步页的状态 + 本机记的同步状态。
class LocalRulesSyncView {
  const LocalRulesSyncView({
    this.phase = LocalRulesPhase.idle,
    this.reply,
    this.failure,
    this.onMissing = LocalRulesOnMissing.skip,
    this.state = const LocalRulesSyncState(),
  });

  final LocalRulesPhase phase;

  /// ready / syncing / done 时的应答
  final LocalRulesReply? reply;

  /// failed 时的原因（界面经 `LocalRulesText.failure` 换成句子）
  final LocalRulesFailure? failure;

  /// 指定的组在主控那份里不存在时：跳过（缺省）或改走主代理组。改了要重新预览。
  final LocalRulesOnMissing onMissing;
  final LocalRulesSyncState state;

  LocalRulesSyncView _with({
    LocalRulesPhase? phase,
    LocalRulesReply? reply,
    LocalRulesFailure? failure,
    LocalRulesOnMissing? onMissing,
    LocalRulesSyncState? state,
  }) => LocalRulesSyncView(
    phase: phase ?? this.phase,
    // 换阶段时应答 / 原因按新阶段给的算，不沿用旧的
    reply: phase == null ? this.reply : reply,
    failure: phase == null ? this.failure : failure,
    onMissing: onMissing ?? this.onMissing,
    state: state ?? this.state,
  );
}

final localRulesSyncProvider = NotifierProvider<LocalRulesSyncController, LocalRulesSyncView>(LocalRulesSyncController.new);

class LocalRulesSyncController extends Notifier<LocalRulesSyncView> {
  int _generation = 0;
  bool _loaded = false;

  @override
  LocalRulesSyncView build() {
    _loaded = false;
    unawaited(_load());
    return const LocalRulesSyncView();
  }

  Future<void> _load() async {
    final saved = await ref.read(localRulesSyncStorageProvider).read();
    // 读盘期间已经记下新的同步结果：以它为准
    if (_loaded) return;
    _loaded = true;
    state = state._with(state: saved);
  }

  LocalRulesTarget? get _target => ref.read(localRulesAvailabilityProvider).target;

  void _store(LocalRulesSyncState next) {
    _loaded = true;
    if (next == state.state) return;
    state = state._with(state: next);
    unawaited(ref.read(localRulesSyncStorageProvider).write(next));
  }

  int _session = 0;

  /// 打开同步页：从初始状态开始预览。返回这一次的编号，离开时交给 [close]。
  int open(List<MeowCustomRule> rules) {
    _session++;
    reset();
    unawaited(preview(rules));
    return _session;
  }

  /// 离开同步页：回到初始状态（在飞的请求回来后作废）。这期间又打开了新的一页（[session] 对不上）就不动它。
  void close(int session) {
    if (session == _session) reset();
  }

  /// 回到初始状态（在飞的请求回来后作废）；本机记的同步状态不动。
  void reset() {
    _generation++;
    state = LocalRulesSyncView(state: state.state);
  }

  /// 换「主控那份里没有的组」的处理方式，并重新预览。
  Future<void> setOnMissing(LocalRulesOnMissing value, List<MeowCustomRule> rules) async {
    if (value == state.onMissing) return;
    state = state._with(onMissing: value);
    await preview(rules);
  }

  Future<void> preview(List<MeowCustomRule> rules) async {
    final target = _target;
    if (target == null) return;
    final mine = ++_generation;
    state = state._with(phase: LocalRulesPhase.loading);
    final result = await _call(target, localRulesPreviewPath, localRulesPayload(subKey: target.subKey, rules: rules, onMissing: state.onMissing));
    if (mine != _generation) return;
    state = result.reply != null
        ? state._with(phase: LocalRulesPhase.ready, reply: result.reply)
        : state._with(phase: LocalRulesPhase.failed, failure: result.failure);
  }

  Future<void> sync(List<MeowCustomRule> rules) async {
    final target = _target;
    final preview = state.reply;
    if (state.phase != LocalRulesPhase.ready || preview == null || target == null) return;
    final mine = ++_generation;
    state = state._with(phase: LocalRulesPhase.syncing, reply: preview);
    final result = await _call(target, localRulesSyncPath, localRulesPayload(subKey: target.subKey, rules: rules, onMissing: state.onMissing));
    final reply = result.reply;
    if (reply != null) {
      // 就算页面已经关了，写进去的也要记下
      _store(state.state.marking(synced: reply.synced, rules: rules, scope: target.scope));
      commonPrint.log('MeowX: ${localRulesSyncedLog(reply)}');
      if (mine == _generation) state = state._with(phase: LocalRulesPhase.done, reply: reply);
    } else {
      commonPrint.log('MeowX: 本地规则同步失败：${result.failure}');
      if (mine == _generation) state = state._with(phase: LocalRulesPhase.failed, failure: result.failure);
    }
  }

  /// 本机删掉了一条已同步的规则、用户选了「也从主控删掉」：发一次只带 `remove` 的同步。返回没删成的原因，null = 删掉了。
  Future<LocalRulesFailure?> removeRemote(MeowCustomRule rule) async {
    final target = _target;
    if (target == null) return const LocalRulesFailure(LocalRulesFailureKind.unavailable);
    final result = await _call(target, localRulesSyncPath, localRulesPayload(subKey: target.subKey, rules: const [], remove: [rule]));
    if (result.reply == null) return result.failure;
    commonPrint.log('MeowX: 已从主控删掉本地规则 ${customRuleText(rule)}');
    return null;
  }

  /// 本机删掉了一条规则：不再记它的同步状态
  void forget(String id) => _store(state.state.removing(id));

  Future<LocalRulesCallResult> _call(LocalRulesTarget target, String path, Map<String, dynamic> payload) async {
    try {
      final r = await ref.read(localRulesRpcProvider)(target, path, payload);
      return localRulesCallResult(r.status, r.body);
    } on PanelException catch (e) {
      // 主控客户端抛的错自带说明（无法连接主控：… / 主控响应无法解密…），原样给用户看
      return (reply: null, failure: LocalRulesFailure(LocalRulesFailureKind.message, message: e.message));
    } catch (e) {
      return (reply: null, failure: const LocalRulesFailure(LocalRulesFailureKind.unreachable));
    }
  }
}

/// 现在能同步到的那份订阅的 scope（主控主机|订阅键）；不能同步时为 null——所有规则都算「未同步」。
final localRulesScopeProvider = Provider<String?>((ref) => ref.watch(localRulesAvailabilityProvider.select((a) => a.target?.scope)));
