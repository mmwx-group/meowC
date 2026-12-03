import 'package:bett_box/meowx/state/node_identity.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// 订阅片段里的 proxies 交给 [nodeIdentities]
Map<String, String> _identities(String yaml) {
  final list = (loadYaml(yaml) as Map)['proxies'] as List;
  return nodeIdentities([for (final proxy in list) proxy as Map]);
}

void main() {
  // 夹具与期望值逐字来自 MeowX（Swift）：把同样的 YAML 交给 `OutboundManager.nodeIdentities` 跑出来的结果
  // （SelectionScopeTests 的 nodeIdentities / sharedEntryIdentities 两组夹具 + 端口范围、hy2 端口跳跃、WireGuard 两种
  // 预共享密钥写法、没写端口的 socks5、带凭据与不带凭据混在一个入口上的 vmess）。两端标识必须相同。
  test('与 Swift 同一组夹具：结果逐字相同', () {
    expect(
      _identities('''
proxies:
  - {name: A 剩余 80G, type: trojan, server: HK.example, port: 443, password: p}
  - {name: B, type: trojan, server: sni.example, port: 443, password: p, sni: b.example}
  - {name: C, type: trojan, server: sni.example, port: 443, password: p, sni: c.example}
'''),
      {'A 剩余 80G': 'trojan|hk.example|443', 'B': 'trojan|sni.example|443|B', 'C': 'trojan|sni.example|443|C'},
    );
    expect(
      _identities('''
proxies:
  - {name: 香港 A 剩余 80G, type: vless, server: relay.example, port: 443, uuid: 11111111-1111-1111-1111-111111111111}
  - {name: 香港 B 剩余 80G, type: vless, server: relay.example, port: 443, uuid: 22222222-2222-2222-2222-222222222222}
  - {name: 日本 剩余 80G, type: miu, server: relay.example, port: 8443, psk: jp-secret}
  - {name: 美国 剩余 80G, type: miu, server: relay.example, port: 8443, psk: us-secret}
'''),
      {
        '日本 剩余 80G': 'miu|relay.example|8443|k631f755a',
        '美国 剩余 80G': 'miu|relay.example|8443|k807e51a5',
        '香港 A 剩余 80G': 'vless|relay.example|443|k304c3bca',
        '香港 B 剩余 80G': 'vless|relay.example|443|kf2873a6c',
      },
    );
    expect(
      _identities('''
proxies:
  - {name: 香港 A, type: vless, server: relay.example, port: 443, uuid: 11111111-1111-1111-1111-111111111111}
  - {name: 香港 B, type: vless, server: relay.example, port: 443, uuid: 22222222-2222-2222-2222-222222222222}
  - {name: 日本, type: miu, server: relay.example, port: 8443, psk: jp-secret}
  - {name: 美国, type: miu, server: relay.example, port: 8443, psk: us-secret}
  - {name: 日本 2, type: miu, server: relay.example, port: 8443, psk: jp-secret}
'''),
      {
        '日本': 'miu|relay.example|8443|日本',
        '日本 2': 'miu|relay.example|8443|日本 2',
        '美国': 'miu|relay.example|8443|k807e51a5',
        '香港 A': 'vless|relay.example|443|k304c3bca',
        '香港 B': 'vless|relay.example|443|kf2873a6c',
      },
    );
    expect(
      _identities('''
proxies:
  - {name: m1, type: mieru, server: M.example, port-range: 2090-2099, transport: TCP, username: u1, password: p}
  - {name: m2, type: mieru, server: m.example, port-range: 2090-2099, transport: TCP, username: u2, password: p}
  - {name: h1, type: Hysteria2, server: h.example, ports: "443,8443-8450", password: 123456}
  - {name: h2, type: hysteria2, server: h.example, port: 0, ports: "443", password: abc}
  - {name: w1, type: wireguard, server: w.example, port: 51820, ip: 10.0.0.2, private-key: cHJpdmF0ZQ==, public-key: cHVibGlj, pre-shared-key: cHNr}
  - {name: w2, type: wireguard, server: w.example, port: 51820, ip: 10.0.0.3, private-key: cHJpdmF0ZQ==, public-key: cHVibGlj, preshared-key: b3RoZXI=}
  - {name: s1, type: socks5, server: s.example, port: 1080}
  - {name: s2, type: socks5, server: s.example, port: 1080}
  - {name: v1, type: vmess, server: v.example, port: 443, uuid: aaaa, alterId: 0, cipher: auto}
  - {name: v2, type: vmess, server: v.example, port: 443, uuid: bbbb, alterId: 0, cipher: auto}
  - {name: v3, type: vmess, server: v.example, port: 443, uuid: aaaa, alterId: 0, cipher: auto, servername: x.example}
'''),
      {
        'h1': 'hysteria2|h.example|0|k449a5f06',
        'h2': 'hysteria2|h.example|0|k0eb26850',
        'm1': 'mieru|m.example|2090-2099|k09daada0',
        'm2': 'mieru|m.example|2090-2099|k7ab30b50',
        's1': 'socks5|s.example|1080|s1',
        's2': 'socks5|s.example|1080|s2',
        'v1': 'vmess|v.example|443|v1',
        'v2': 'vmess|v.example|443|k980ffe15',
        'v3': 'vmess|v.example|443|v3',
        'w1': 'wireguard|w.example|51820|k1dc697d7',
        'w2': 'wireguard|w.example|51820|keddf2bc5',
      },
    );
  });

  test('共用一个入口：改了名标识不变、不带明文凭据；凭据重复的只有那几个退回带名字', () {
    String fixture(String suffix, {String extra = ''}) => '''
proxies:
  - {name: 香港 A$suffix, type: vless, server: relay.example, port: 443, uuid: 11111111-1111-1111-1111-111111111111}
  - {name: 香港 B$suffix, type: vless, server: relay.example, port: 443, uuid: 22222222-2222-2222-2222-222222222222}
  - {name: 日本$suffix, type: miu, server: relay.example, port: 8443, psk: jp-secret}
  - {name: 美国$suffix, type: miu, server: relay.example, port: 8443, psk: us-secret}
$extra''';
    final before = _identities(fixture(' 剩余 80G'));
    expect(before.values.toSet(), hasLength(4));
    for (final key in before.values) {
      expect(key, contains('|k'));
      for (final secret in ['11111111', '22222222', 'jp-secret', 'us-secret']) {
        expect(key, isNot(contains(secret)));
      }
    }
    final after = _identities(fixture(' 剩余 79G'));
    expect(after.values.toSet(), before.values.toSet());
    expect(after['香港 B 剩余 79G'], before['香港 B 剩余 80G']);
  });

  test('没有名字的条目跳过；组网节点没有服务器与端口', () {
    expect(
      _identities('''
proxies:
  - {type: ss, server: x.example, port: 1}
  - {name: ts, type: tailscale, auth-key: tskey-1}
'''),
      {'ts': 'tailscale||0'},
    );
  });
}
