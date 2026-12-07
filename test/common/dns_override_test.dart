import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/common/dns_override.dart';

void main() {
  group('订阅中的节点 DNS', () {
    const invalid = 'https://114.114.1114.114:443/dns-query';
    const localResolver = 'https://doh.example/dns-query#DIRECT';

    test('订阅上游的 IPv4 越界时保留用户选择的节点 DNS', () {
      final dns = <String, dynamic>{'proxy-server-nameserver': [localResolver]};
      applyDnsNodeOverride({'dns': dns}, originalDns: {
        'nameserver': [invalid],
        'proxy-server-nameserver': ['114.114.1114.114:53#DIRECT'],
      });
      expect(dns['proxy-server-nameserver'], [localResolver]);
    });

    test('逐项处理策略和私有 DNS，保留合法的域名、IPv6 和特殊解析器', () {
      const valid = ['https://114.114.1114.114.example/dns-query', 'tls://[2001:db8::1]', 'ts://114.114.1114.114'];
      final dns = <String, dynamic>{};
      applyDnsNodeOverride({
        'dns': dns,
        'proxies': [
          {'server': 'a.example'},
          {'server': 'b.example'},
        ],
      }, originalDns: {
        'nameserver': [invalid, ...valid],
        'nameserver-policy': {'a.example': invalid},
        'proxy-server-nameserver-policy': {'b.example': [invalid, localResolver]},
      });
      expect(dns['proxy-server-nameserver'], valid);
      expect(dns['proxy-server-nameserver-policy'], {'b.example': [localResolver]});
    });

    test('生效配置中的坏地址按字段提示，不输出凭据或误报域名路径', () {
      final dns = {
        'enable': true,
        'nameserver': [localResolver, 'https://dns.example/path/114.114.1114.114'],
        'fallback': ['1.1.1.1', 'tls://[2001:db8::1]:853', 'system', 'dhcp://114.114.1114.114'],
        'nameserver-policy': {
          '+.example': [
            'https://user:password@114.114.1114.114/dns-query?token=secret',
            invalid,
          ],
        },
      };
      final warnings = dnsUpstreamWarnings(dns).toList();
      expect(warnings, hasLength(1));
      expect(warnings.single, contains('dns.nameserver-policy'));
      expect(warnings.single, contains('114.114.1114.114'));
      expect(warnings.single, isNot(anyOf(contains('password'), contains('secret'))));
      expect(dnsUpstreamWarnings({...dns, 'enable': false}), isEmpty);
    });
  });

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
