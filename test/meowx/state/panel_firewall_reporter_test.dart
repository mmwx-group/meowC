import 'dart:async';

import 'package:bett_box/meowx/panel/client.dart';
import 'package:bett_box/meowx/state/panel_firewall_reporter.dart';
import 'package:flutter_test/flutter_test.dart';

const _account = (host: 'https://panel.example', token: 'session-fixture');
final _reportUrl = Uri.parse(
  'https://subscriptions.example/api/fw/fixture/add',
);
final _rotatedUrl = Uri.parse(
  'https://subscriptions.example/api/fw/new-fixture/add',
);

class _Panel extends PanelClient {
  _Panel(this.reply) : super(_account.host);

  final Map<String, dynamic> reply;
  ({String path, String method, String? token})? request;

  @override
  Future<Map<String, dynamic>> rpc(
    String path, {
    String method = 'POST',
    Map<String, dynamic> payload = const {},
    String? token,
  }) async {
    request = (path: path, method: method, token: token);
    return reply;
  }
}

void main() {
  test(
    'gets the report URL through authenticated RPC even when reporting is disabled',
    () async {
      final panel = _Panel({
        'success': true,
        'enabled': false,
        'report_url': _reportUrl.toString(),
      });
      expect(await panel.firewallReportTarget(_account.token), (
        url: _reportUrl,
        enabled: false,
      ));
      expect(panel.request, (
        path: '/user/firewall-token',
        method: 'GET',
        token: _account.token,
      ));
      panel.reply['report_url'] =
          'https://user@subscriptions.example/api/fw/fixture/add';
      expect(await panel.firewallReportTarget(_account.token), isNull);
      panel.reply['report_url'] =
          'https://subscriptions.example/api/firewall/fixture/add';
      expect(await panel.firewallReportTarget(_account.token), isNull);
    },
  );

  test(
    'reports at startup or login and accepts success from either address family',
    () async {
      final reports = <Uri>[];
      final logs = <String>[];
      final reporter = PanelFirewallReporter(
        fetchTarget: (_) async => (url: _reportUrl, enabled: true),
        send: (target) async {
          reports.add(target);
          return [0, 200];
        },
        log: logs.add,
      );
      addTearDown(() => reporter.setAccount(null));
      await reporter.refresh();
      expect(reports, isEmpty);
      reporter.setAccount(_account);
      await reporter.refresh();
      expect(reports, [_reportUrl]);
      expect(logs, isEmpty);
    },
  );

  test(
    'a dial failure reports the cached URL even when disabled and is rate limited',
    () async {
      final reports = <Uri>[];
      var lookups = 0;
      final reporter = PanelFirewallReporter(
        fetchTarget: (_) async {
          lookups++;
          return (url: _reportUrl, enabled: false);
        },
        send: (target) async {
          reports.add(target);
          return [200, 0];
        },
        log: (_) {},
      );
      addTearDown(() => reporter.setAccount(null));
      reporter.setAccount(_account);
      await reporter.refresh();
      await reporter.networkChanged();
      expect(reports, isEmpty);
      await reporter.recoverNodeConnection();
      await reporter.recoverNodeConnection();
      expect(lookups, 1);
      expect(reports, [_reportUrl]);
    },
  );

  test('refreshes a rotated report URL on 404 and retries only once', () async {
    final reports = <Uri>[];
    final logs = <String>[];
    var lookups = 0;
    final reporter = PanelFirewallReporter(
      fetchTarget: (_) async =>
          (url: ++lookups == 1 ? _reportUrl : _rotatedUrl, enabled: true),
      send: (target) async {
        reports.add(target);
        return [404, 0];
      },
      log: logs.add,
    );
    addTearDown(() => reporter.setAccount(null));
    reporter.setAccount(_account);
    await reporter.refresh();
    expect(lookups, 2);
    expect(reports, [_reportUrl, _rotatedUrl]);
    expect(logs, ['客户端 IP 白名单上报失败']);
  });

  test('ignores a late token response from the previous account', () async {
    final oldTarget = Completer<PanelFirewallTarget>();
    final reports = <Uri>[];
    final reporter = PanelFirewallReporter(
      fetchTarget: (account) async {
        if (account == _account) return oldTarget.future;
        return (url: _rotatedUrl, enabled: true);
      },
      send: (target) async {
        reports.add(target);
        return [200, 0];
      },
      log: (_) {},
    );
    addTearDown(() => reporter.setAccount(null));
    reporter.setAccount(_account);
    final oldRun = reporter.refresh();
    reporter.setAccount((host: _account.host, token: 'new-session'));
    await reporter.refresh();
    oldTarget.complete((url: _reportUrl, enabled: true));
    await oldRun;
    expect(reports, [_rotatedUrl]);
  });

  test(
    'a network event during a POST queues another report on the new network',
    () async {
      final firstPost = Completer<List<int>>();
      final secondPost = Completer<void>();
      final reports = <Uri>[];
      final reporter = PanelFirewallReporter(
        fetchTarget: (_) async => (url: _reportUrl, enabled: true),
        send: (target) async {
          reports.add(target);
          if (reports.length == 1) return firstPost.future;
          secondPost.complete();
          return [200, 0];
        },
        log: (_) {},
      );
      addTearDown(() => reporter.setAccount(null));
      reporter.setAccount(_account);
      await Future<void>.delayed(Duration.zero);
      expect(reports, [_reportUrl]);
      final firstRun = reporter.networkChanged();
      unawaited(reporter.networkChanged());
      firstPost.complete([200, 0]);
      await firstRun;
      await secondPost.future.timeout(const Duration(seconds: 2));
      expect(reports, [_reportUrl, _reportUrl]);
    },
  );

  test('the periodic refresh picks up the server enabling reporting', () async {
    final didReport = Completer<Uri>();
    var enabled = false;
    final reporter = PanelFirewallReporter(
      interval: const Duration(milliseconds: 50),
      fetchTarget: (_) async => (url: _reportUrl, enabled: enabled),
      send: (target) async {
        if (!didReport.isCompleted) didReport.complete(target);
        return [200, 0];
      },
      log: (_) {},
    );
    addTearDown(() => reporter.setAccount(null));
    reporter.setAccount(_account);
    await reporter.refresh();
    expect(didReport.isCompleted, isFalse);
    enabled = true;
    expect(
      await didReport.future.timeout(const Duration(seconds: 2)),
      _reportUrl,
    );
  });
}
