import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/common/dns_override.dart';

void main() {
  group('splitPolicyKey', () {
    test('普通域名键按逗号拆，去首尾空白、空项丢掉', () {
      expect(splitPolicyKey('www.a.com,+.b.cn'), ['www.a.com', '+.b.cn']);
      expect(splitPolicyKey(' www.a.com , +.b.cn ,, *.c.org ,'), ['www.a.com', '+.b.cn', '*.c.org']);
    });

    test('不带逗号的键原样返回', () {
      expect(splitPolicyKey('+.a.com'), ['+.a.com']);
      expect(splitPolicyKey(' spaced.a.com '), [' spaced.a.com ']);
    });

    test('geosite: / rule-set: 键不拆', () {
      expect(splitPolicyKey('geosite:cn,private'), ['geosite:cn,private']);
      expect(splitPolicyKey('rule-set:Office,Games'), ['rule-set:Office,Games']);
      expect(splitPolicyKey('GEOSITE:cn,private'), ['GEOSITE:cn,private']);
    });
  });

  group('applyDnsNodeOverride 生成 proxy-server-nameserver-policy', () {
    Map<String, dynamic> generate(Map<String, dynamic> originalDns, List<String> servers) {
      final rawConfig = <String, dynamic>{
        'dns': <String, dynamic>{'enable': true},
        'proxies': [
          for (final (i, server) in servers.indexed) {'name': 'n$i', 'type': 'ss', 'server': server, 'port': 443},
        ],
      };
      applyDnsNodeOverride(rawConfig, originalDns: originalDns);
      final policy = (rawConfig['dns'] as Map)['proxy-server-nameserver-policy'];
      return policy == null ? {} : Map<String, dynamic>.from(policy as Map);
    }

    test('逗号并列的键：命中的模式各自成键，没命中的不写', () {
      final policy = generate(
        {
          'proxy-server-nameserver-policy': {
            'hk.airport.example, +.self.example ,unused.example,': 'https://doh.airport.example/dns-query#节点组',
          },
        },
        ['hk.airport.example', 'jp.self.example'],
      );
      expect(policy, {
        'hk.airport.example': 'https://doh.airport.example/dns-query',
        '+.self.example': 'https://doh.airport.example/dns-query',
      });
    });

    test('并列的模式一个都没命中：整条不写', () {
      final policy = generate(
        {
          'nameserver-policy': {'a.example,+.b.example': '223.5.5.5'},
        },
        ['node.other.example'],
      );
      expect(policy, isEmpty);
    });

    test('nameserver-policy 里的并列键同样拆；值是列表时去掉 #出站，保留 #DIRECT', () {
      final policy = generate(
        {
          'nameserver-policy': {
            '+.cn.example,node.plain.example': ['https://1.1.1.1/dns-query#PROXY', '223.5.5.5#DIRECT'],
          },
        },
        ['node.plain.example'],
      );
      expect(policy, {
        'node.plain.example': ['https://1.1.1.1/dns-query', '223.5.5.5#DIRECT'],
      });
    });

    test('不带逗号的键、geosite: / rule-set: 键照旧', () {
      final policy = generate(
        {
          'proxy-server-nameserver-policy': {
            '+.airport.example': '119.29.29.29',
            'exact.self.example': '223.5.5.5',
            'geosite:cn,hk.airport.example': '1.1.1.1',
            'rule-set:Nodes,hk.airport.example': '8.8.8.8',
            '+.unused.example': '9.9.9.9',
          },
        },
        ['hk.airport.example', 'exact.self.example'],
      );
      expect(policy, {
        '+.airport.example': '119.29.29.29',
        'exact.self.example': '223.5.5.5',
      });
    });
  });
}
