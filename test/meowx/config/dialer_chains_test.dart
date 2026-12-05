import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/config/dialer_chains.dart';
import 'package:bett_box/meowx/config/dialer_profiles.dart';
import 'package:bett_box/models/profile.dart';

DialerTarget target(
  String profile,
  String name, {
  bool group = false,
  String? provider,
}) => (profile: profile, name: name, group: group, provider: provider);
DialerMap node(String name, {String? via, int port = 1000}) => {
  'name': name,
  'type': 'socks5',
  'server': '127.0.0.1',
  'port': port,
  if (via != null) 'dialer-proxy': via,
};
DialerMap selector(String name, List<String> members) => {
  'name': name,
  'type': 'select',
  'proxies': members,
};

void main() {
  final exit = target('home', '出口'),
      second = target('home', '出口2'),
      overseas = target('away', '入口'),
      g = target('away', '组', group: true);
  for (final rust in [false, true]) {
    test('$rust 跨订阅嵌套组、同名节点、复用和原始配置', () {
      final raw = <String, dynamic>{
        'proxies': [node('出口'), node('出口2'), node('入口')],
        'proxy-groups': [
          {'name': '自动收集', 'type': 'select', 'include-all-proxies': true},
        ],
      };
      final source = <String, dynamic>{
        'proxies': [node('入口', port: 1111), node('中转', via: '入口')],
        'proxy-groups': [
          selector('组', ['内组', '入口']),
          selector('内组', ['中转']),
        ],
      };
      final original = jsonEncode([raw, source]);
      final catalog = DialerCatalog([
        DialerProfile(
          'home',
          '本地',
          raw,
          rust: rust,
          overrides: {exit.key: g.key, second.key: overseas.key},
        ),
        DialerProfile('away', '外部', source, rust: rust),
      ]);
      final runtime = {...raw};
      expect(catalog.apply(runtime, 'home'), isEmpty);
      expect(jsonEncode([raw, source]), original);
      final proxies = {
        for (final m in dialerRows(runtime['proxies'])) m['name']: m,
      };
      final groups = {
        for (final m in dialerRows(runtime['proxy-groups'])) m['name']: m,
      };
      expect(proxies['出口']!['dialer-proxy'], g.alias('home'));
      expect(proxies['出口2']!['dialer-proxy'], overseas.alias('home'));
      expect(proxies[overseas.alias('home')]!['port'], 1111);
      expect(proxies.length, 5);
      expect(groups[g.alias('home')]!['hidden'], true);
      expect(groups['自动收集']!['proxies'], unorderedEquals(['出口', '出口2', '入口']));
      expect(
        groups['GLOBAL']!['proxies'],
        isNot(contains(overseas.alias('home'))),
      );
      expect(groups[g.alias('home')]!['proxies'], [
        target('away', '内组', group: true).alias('home'),
        overseas.alias('home'),
      ]);
    });
    test('$rust 检查未选中的分支和跨订阅循环，失效的链路单独拒绝', () {
      final raw = {
        'proxies': [node('出口'), node('出口2')],
      };
      final source = {
        'proxies': [node('入口'), node('绕回')],
        'proxy-groups': [
          selector('组', ['入口', '绕回']),
        ],
      };
      final catalog = DialerCatalog([
        DialerProfile(
          'home',
          '本地',
          raw,
          rust: rust,
          overrides: {exit.key: g.key, second.key: overseas.key},
        ),
        DialerProfile(
          'away',
          '外部',
          source,
          rust: rust,
          overrides: {target('away', '绕回').key: exit.key},
        ),
      ]);
      expect(catalog.cyclicFronts(exit), contains(g));
      expect(() => catalog.preview(exit, g.key), throwsA(isA<DialerIssue>()));
      final runtime = <String, dynamic>{...raw};
      expect(catalog.apply(runtime, 'home').keys, [exit]);
      final nodes = dialerRows(runtime['proxies']);
      expect(nodes.first['dialer-proxy'], 'REJECT');
      expect(nodes[1]['dialer-proxy'], overseas.alias('home'));
      expect(nodes.length, 3);
    });
    test('$rust 节点集成员、改名、缺失缓存与按成员覆写', () {
      final p = target('away', '入口', provider: '来源'),
          local = target('home', '出口', provider: '本地集');
      final raw = {
        'proxy-providers': {
          '本地集': {
            'type': 'inline',
            'payload': [node('出口'), node('保留')],
            'override': {'additional-prefix': '本地-'},
          },
        },
      };
      final remote = {
        'proxy-providers': {
          '来源': {
            'type': 'inline',
            'payload': [node('入口', port: 2000)],
            'override': {'additional-prefix': '异地-'},
          },
          '空集': {'type': 'http'},
        },
        'proxy-groups': [
          {
            'name': '组',
            'type': 'fallback',
            'use': ['来源'],
          },
          {
            'name': '残缺',
            'type': 'select',
            'use': ['来源', '空集'],
          },
        ],
      };
      final catalog = DialerCatalog([
        DialerProfile(
          'home',
          '本地',
          raw,
          rust: rust,
          providerMembers: {
            '本地集': [
              for (final n in ['出口', '保留'])
                {'original': n, 'config': node('本地-' + n)},
            ],
          },
          overrides: {local.key: g.key},
        ),
        DialerProfile(
          'away',
          '外部',
          remote,
          rust: rust,
          providerMembers: {
            '来源': [
              {'original': '入口', 'config': node('异地-入口', port: 2000)},
            ],
          },
        ),
      ]);
      final runtime = <String, dynamic>{...raw};
      expect(catalog.apply(runtime, 'home'), isEmpty);
      expect(dialerRows(runtime['proxy-groups']).last['proxies'], [
        p.alias('home'),
      ]);
      expect(dialerRows(runtime['proxies']).single['port'], 2000);
      final cfg = runtime['proxy-providers']['本地集'];
      if (rust) {
        expect(cfg['x-meowx-dialers'], {'出口': g.alias('home')});
      } else {
        expect(cfg['override']['x-meowx-dialers'], {'出口': g.alias('home')});
      }
      expect(
        () => catalog.preview(local, target('away', '残缺', group: true).key),
        throwsA(isA<DialerIssue>()),
      );
    });
  }
  test('失效来源、跟随订阅和显式取消', () {
    final raw = {
      'proxies': [node('出口', via: '直达'), node('直达')],
    };
    for (final value in [overseas.key, dialerOff, null]) {
      final cat = DialerCatalog([
        DialerProfile(
          'home',
          '本地',
          raw,
          overrides: {if (value != null) exit.key: value},
        ),
      ]);
      final output = <String, dynamic>{...raw};
      final issues = cat.apply(output, 'home');
      expect(
        dialerRows(output['proxies']).first['dialer-proxy'],
        value == null
            ? '直达'
            : value == dialerOff
            ? null
            : 'REJECT',
      );
      expect(issues.isNotEmpty, value == overseas.key);
    }
  });
  test('旧档与本地覆写读写、跨订阅刷新依赖', () {
    final old = Profile.fromJson({
      'id': 'home',
      'autoUpdateDuration': 3600000000,
    });
    expect(old.dialerOverrides, isEmpty);
    final saved = old.copyWith(dialerOverrides: {exit.key: overseas.key});
    final next = Profile.fromJson(
      jsonDecode(jsonEncode(saved)) as Map<String, dynamic>,
    );
    expect(next.dialerOverrides, saved.dialerOverrides);
    expect(
      dialerSourceIds([
        next,
        Profile(
          autoUpdateDuration: const Duration(hours: 1),
          id: 'away',
          dialerOverrides: {overseas.key: target('third', '跳板').key},
        ),
      ], 'home'),
      {'home', 'away', 'third'},
    );
  });
}
