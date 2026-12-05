import 'dart:async';
import 'dart:convert';

import 'package:bett_box/clash/clash.dart';
import 'package:bett_box/common/common.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../panel/account.dart';
import '../panel/client.dart';
import 'dial_failures.dart';
import 'meow_settings.dart';
import 'whitelist_demo.dart';

typedef PanelFirewallAccount = ({String host, String token});

enum _ReportTrigger { periodic, network, nodeFailure }

class PanelFirewallReporter {
  PanelFirewallReporter({
    required this.fetchTarget,
    required this.send,
    required this.log,
    this.interval = const Duration(minutes: 10),
  });

  final Future<PanelFirewallTarget?> Function(PanelFirewallAccount) fetchTarget;
  final Future<List<int>> Function(Uri) send;
  final void Function(String) log;
  final Duration interval;
  PanelFirewallAccount? _account;
  PanelFirewallTarget? _target;
  Future<void>? _inFlight;
  _ReportTrigger? _queued;
  Timer? _timer;
  int _generation = 0;
  final _lastRecovery = Stopwatch();

  void setAccount(PanelFirewallAccount? account) {
    if (account == _account) return;
    _account = account;
    _generation++;
    _target = null;
    _inFlight = null;
    _queued = null;
    _lastRecovery
      ..stop()
      ..reset();
    _timer?.cancel();
    _timer = null;
    if (account == null) return;

    unawaited(refresh());
    _timer = Timer.periodic(interval, (_) => unawaited(refresh()));
  }

  Future<void> refresh() => _request(_ReportTrigger.periodic);

  Future<void> networkChanged() => _request(_ReportTrigger.network);

  Future<void> recoverNodeConnection() {
    if (_account == null ||
        (_lastRecovery.isRunning &&
            _lastRecovery.elapsed < const Duration(seconds: 30))) {
      return Future.value();
    }
    _lastRecovery
      ..reset()
      ..start();
    return _request(_ReportTrigger.nodeFailure);
  }

  Future<void> _request(_ReportTrigger trigger) {
    final account = _account;
    if (account == null) return Future.value();
    final active = _inFlight;
    if (active != null) {
      // A network change can arrive after the current POST has left on the old link.
      if (trigger != _ReportTrigger.periodic &&
          trigger.index > (_queued?.index ?? -1)) {
        _queued = trigger;
      }
      return active;
    }
    final generation = _generation;
    return _inFlight = _report(account, generation, trigger).whenComplete(() {
      if (_generation != generation) return;
      final queued = _queued;
      _queued = null;
      _inFlight = null;
      if (queued != null) unawaited(_request(queued));
    });
  }

  Future<PanelFirewallTarget?> _fetch(
    PanelFirewallAccount account,
    int generation,
  ) async {
    try {
      final target = await fetchTarget(account);
      if (_generation != generation) return null;
      return _target = target;
    } catch (_) {
      if (_generation != generation) return null;
      final cached = _target;
      if (cached != null) return cached;
      rethrow;
    }
  }

  static bool _succeeded(List<int> statuses) =>
      statuses.any((code) => code >= 200 && code < 300);

  Future<void> _report(
    PanelFirewallAccount account,
    int generation,
    _ReportTrigger trigger,
  ) async {
    try {
      final forced = trigger == _ReportTrigger.nodeFailure;
      // A failed proxy connection may also block the panel RPC. Reuse the known URL
      // to report from the new network or recover immediately after a failed dial.
      final cached = trigger == _ReportTrigger.periodic ? null : _target;
      final target = cached ?? await _fetch(account, generation);
      if (_generation != generation ||
          target == null ||
          !(target.enabled || forced)) {
        return;
      }

      var statuses = await send(target.url);
      if (_generation != generation) return;
      if (!_succeeded(statuses) && statuses.contains(404)) {
        _target = null;
        final fresh = await _fetch(account, generation);
        if (_generation != generation ||
            fresh == null ||
            !(fresh.enabled || forced)) {
          return;
        }
        statuses = await send(fresh.url);
      }
      if (_generation == generation && !_succeeded(statuses)) {
        log('客户端 IP 白名单上报失败');
      }
    } catch (_) {
      if (_generation == generation) {
        log('暂时无法更新客户端 IP 白名单');
      }
    }
  }
}

final _firewallAccountProvider = Provider<PanelFirewallAccount?>((ref) {
  final account = ref.watch(meowSettingProvider.select((s) => s.account));
  if (whitelistDemo ||
      !ref.watch(initProvider) ||
      account.host.isEmpty ||
      account.token.isEmpty) {
    return null;
  }
  return (host: account.host, token: account.token);
});

final panelFirewallReporterProvider = Provider<PanelFirewallReporter>((ref) {
  final reporter = PanelFirewallReporter(
    fetchTarget: (account) async =>
        ref.read(panelClientProvider)?.firewallReportTarget(account.token),
    send: (target) async {
      final result = await clashCore.clashInterface.invoke<String>(
        method: ActionMethod.meowPanelFirewallReport,
        data: target.toString(),
        timeout: const Duration(seconds: 15),
        defaultValue: '[]',
      );
      final decoded = jsonDecode(result);
      return decoded is List ? decoded.whereType<int>().toList() : const [];
    },
    log: commonPrint.log,
  );

  ref.listen(
    _firewallAccountProvider,
    (_, account) => reporter.setAccount(account),
    fireImmediately: true,
  );
  ref.listen(remoteSubsProvider, (previous, next) {
    if (previous?.isLoading == true && !next.isLoading && next.hasValue) {
      unawaited(reporter.refresh());
    }
  });
  ref.listen(dialFailuresProvider, (_, failures) {
    if (failures.isEmpty) return;
    final proxy = failures.first.proxy.toUpperCase();
    if (proxy != 'DIRECT' && proxy != 'PASS' && !proxy.startsWith('REJECT')) {
      unawaited(reporter.recoverNodeConnection());
    }
  });

  Timer? debounce;
  final network = Connectivity().onConnectivityChanged.listen((results) {
    debounce?.cancel();
    if (results.contains(ConnectivityResult.none)) return;
    debounce = Timer(
      const Duration(seconds: 2),
      () => unawaited(reporter.networkChanged()),
    );
  });
  final lifecycle = AppLifecycleListener(
    onResume: () => unawaited(reporter.networkChanged()),
  );
  ref.onDispose(() {
    debounce?.cancel();
    unawaited(network.cancel());
    lifecycle.dispose();
    reporter.setAccount(null);
  });
  return reporter;
});
