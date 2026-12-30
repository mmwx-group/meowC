import 'dart:convert';
import 'dart:io';

import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/meowx/config/windows_bypass.dart';
import 'package:bett_box/meowx/state/meow_settings.dart';
import 'package:bett_box/meowx/state/tun_routes.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _manual = ['manual.example', '10.*'];
const _profile = ['192.0.2.0/24'];
const _rule = ClashConfig();
const _tun = ClashConfig(tun: Tun(enable: true));
const _settings = MeowSettings(
  directBypassKernel: true,
  bypassDomains: [
    '+.Games.Example.',
    '*.one.example',
    'cache.example',
    'MANUAL.EXAMPLE',
  ],
  bypassCidrs: [
    '203.0.113.7',
    '203.0.113.7/32',
    '192.0.2.67/26',
    '2001:db8::1',
  ],
);

class _Settings extends MeowSetting {
  @override
  MeowSettings build() => _settings;
  @override
  void onUpdate(MeowSettings value) {}
}

class _Network extends NetworkSetting {
  @override
  NetworkProps build() => const NetworkProps(
    systemProxy: true,
    bypassDomain: _manual,
    bypassPrivateRoute: false,
  );
  @override
  void onUpdate(NetworkProps value) {}
}

class _Config extends PatchClashConfig {
  @override
  ClashConfig build() => _rule;
  @override
  void onUpdate(ClashConfig value) {}
}

class _Running extends RunTime {
  @override
  int? build() => 1;
  @override
  void onUpdate(int? value) {}
}

void main() {
  test('旧设置默认关闭，两个开关独立持久化', () {
    final old = MeowSettings.fromJson({});
    expect(old.directBypassKernel, isFalse);
    expect(old.steamDownloadBypass, isFalse);
    final saved = _settings.copyWith(steamDownloadBypass: true);
    expect(
      MeowSettings.fromJson(
        jsonDecode(jsonEncode(saved)) as Map<String, dynamic>,
      ),
      saved,
    );
  });

  test('关闭或全局模式恢复手动例外与订阅路由', () {
    for (final (s, config) in [
      (_settings.copyWith(directBypassKernel: false), _rule),
      (_settings, _rule.copyWith(mode: Mode.global)),
    ]) {
      final settings = s.copyWith(steamDownloadBypass: true);
      expect(windowsProxyBypass(_manual, settings, config, []), _manual);
      expect(
        windowsTunExcludes(_profile, settings, config.copyWith(tun: _tun.tun)),
        _profile,
      );
    }
  });

  test('域名保留精确、含根后缀与仅子域语义，单 IP 去重，网段不展开', () {
    final expected = [
      ..._manual,
      '203.0.113.7',
      'games.example',
      '*.games.example',
      '*.one.example',
      'cache.example',
    ];
    expect(windowsProxyBypass(_manual, _settings, _rule, []), expected);
    expect(
      windowsProxyBypass(
        _manual,
        _settings,
        _rule.copyWith(mode: Mode.direct),
        [],
      ),
      expected,
    );
    expect(windowsTunExcludes(_profile, _settings, _rule), _profile);
  });

  test('拒绝扩大通配范围、注入分隔符、覆盖 DNS 劫持和组网地址', () {
    final s = _settings.copyWith(
      bypassDomains: [
        '*',
        '*.com',
        '+.*',
        'a.*.com',
        'x.example;*',
        '203.0.113.7',
        '+.games.example',
        'pc.meowx.internal',
        'ok.example',
      ],
      dnsHijack: {'cache.games.example': '192.0.2.1'},
      mesh: const MeowMesh(enabled: true),
    );
    expect(windowsProxyBypass(_manual, s, _rule, ['203.0.113.0/24']), [
      ..._manual,
      'ok.example',
    ]);
  });

  test('Steam 仅显式开启时添加下载域名，不覆盖共享 CDN 及商店或社区', () {
    final s = _settings.copyWith(steamDownloadBypass: true);
    final list = windowsProxyBypass([], s, _rule, []);
    expect(
      list,
      containsAll([
        '*.steamcontent.com',
        'steampipe.akamaized.net',
        'st.dl.eccdnx.com',
      ]),
    );
    expect(list, isNot(contains('*.akamaized.net')));
    expect(
      list.any(
        (d) => d.contains('steamcommunity') || d.contains('steampowered'),
      ),
      isFalse,
    );
    expect(windowsProxyBypass([], s, _tun, []), ['203.0.113.7']);
  });

  test('TUN 合并并规范化 IP 网段，跳过默认路由、损坏项以及与 fake-ip 冲突的前缀', () {
    final s = _settings.copyWith(
      bypassCidrs: [
        ..._settings.bypassCidrs,
        '0.0.0.0/0',
        '::/0',
        'invalid',
        '198.18.0.2',
        '198.0.0.0/8',
        '2001:2::7',
        '2001::/24',
        '198.51.100.9',
      ],
    );
    expect(windowsTunExcludes(_profile, s, _tun), [
      ..._profile,
      '203.0.113.7/32',
      '192.0.2.64/26',
      '2001:db8::1/128',
      '198.51.100.9/32',
    ]);
    final custom = _tun.copyWith(
      dns: _tun.dns.copyWith(
        fakeIpRange: '203.0.113.1/24',
        fakeIpRangeV6: '2001:db8::1/64',
      ),
    );
    expect(windowsTunExcludes(_profile, _settings, custom), [
      ..._profile,
      '192.0.2.64/26',
    ]);
  });

  test('运行中切换系统代理、TUN、模式和开关，例外不写回原始设置；其他平台不变', () {
    final container = ProviderContainer(
      overrides: [
        meowSettingProvider.overrideWith(_Settings.new),
        networkSettingProvider.overrideWith(_Network.new),
        patchClashConfigProvider.overrideWith(_Config.new),
        runTimeProvider.overrideWith(_Running.new),
        routeExcludesProvider.overrideWithValue(_profile),
      ],
    );
    addTearDown(container.dispose);
    final config = container.read(patchClashConfigProvider.notifier);
    final settings = container.read(meowSettingProvider.notifier);
    final network = container.read(networkSettingProvider.notifier);
    List<String> proxy() => container.read(proxyStateProvider).bypassDomain;
    List<String> routes() =>
        container.read(updateParamsProvider).tun.routeExcludeAddress;
    expect(proxy().contains('*.games.example'), Platform.isWindows);
    settings.updateState((s) => s.copyWith(steamDownloadBypass: true));
    expect(proxy().contains('*.steamcontent.com'), Platform.isWindows);
    network.updateState((s) => s.copyWith(systemProxy: false));
    expect(proxy(), _manual);
    network.updateState((s) => s.copyWith(systemProxy: true));
    config.updateState((_) => _tun);
    expect(proxy(), Platform.isWindows ? [..._manual, '203.0.113.7'] : _manual);
    expect(routes().contains('203.0.113.7/32'), Platform.isWindows);
    config.updateState((s) => s.copyWith(mode: Mode.global));
    expect(proxy(), _manual);
    expect(routes(), _profile);
    config.updateState((_) => _tun);
    expect(routes().contains('203.0.113.7/32'), Platform.isWindows);
    settings.updateState((s) => s.copyWith(directBypassKernel: false));
    expect(routes(), _profile);
    config.updateState((_) => _rule);
    expect(proxy(), _manual);
    expect(container.read(networkSettingProvider).bypassDomain, _manual);
    expect(container.read(routeExcludesProvider), _profile);
  });
}
