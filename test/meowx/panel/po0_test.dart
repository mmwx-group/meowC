import 'dart:convert';

import 'package:bett_box/meowx/panel/po0.dart';
import 'package:bett_box/models/meow.dart';
import 'package:bett_box/meowx/state/po0_reporter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const server = {
    'server_id': 2,
    'name': 'AgentB-Exit',
    'ip': '209.248.57.93',
    'token': 'pgnfw_agentbtoken1',
    'slot': 1,
    'url': 'https://209.248.57.93/api/firewall/pgnfw_agentbtoken1/add?slot=1',
  };

  test('po0 服务器列表解析', () {
    final list = Po0Server.parse({'success': true, 'servers': [server]});
    expect(list.length, 1);
    final s = list.single;
    expect(s.serverId, 2);
    expect(s.name, 'AgentB-Exit');
    expect(s.ip, '209.248.57.93');
    expect(s.token, 'pgnfw_agentbtoken1');
    expect(s.slot, 1);
    expect(s.url, 'https://209.248.57.93/api/firewall/pgnfw_agentbtoken1/add?slot=1');

    // 没设槽位 → slot 为 null；server_id 是字符串也认
    final noSlot = Po0Server.parse({
      'success': true,
      'servers': [
        {'server_id': '7', 'name': 'x', 'ip': '::1', 'token': 't', 'url': 'https://[::1]/api/firewall/t/add'},
      ],
    }).single;
    expect(noSlot.slot, isNull);
    expect(noSlot.serverId, 7);

    // 缺 url 的条目跳过；空列表 / 失败 / 形状不对 → 空
    expect(Po0Server.parse({'success': true, 'servers': [{'name': 'no-url'}]}), isEmpty);
    expect(Po0Server.parse({'success': true, 'servers': []}), isEmpty);
    expect(Po0Server.parse({'success': false, 'error': 'unauthorized'}), isEmpty);
    expect(Po0Server.parse('nope'), isEmpty);
  });

  test('上报结果解析', () {
    final results = Po0ReportResult.parseList(
      '[{"url":"https://a/add","status":200,"body":"{\\"enabled\\":true,\\"whitelist\\":[{\\"ip\\":\\"1.2.3.4\\",\\"slot\\":1},{\\"ip\\":\\"5.6.7.8\\",\\"slot\\":2}],\\"limit\\":5,\\"currentIp\\":\\"1.2.3.4\\"}"},'
      '{"url":"https://b/add","status":403,"body":"forbidden"},'
      '{"url":"https://c/add","error":"dial tcp: i/o timeout"}]',
    );
    expect(results.length, 3);

    final ok = results[0];
    expect(ok.ok, isTrue);
    final w = ok.whitelist!;
    expect(w.enabled, isTrue);
    expect(w.count, 2);
    expect(w.limit, 5);
    expect(w.currentIp, '1.2.3.4');

    expect(results[1].status, 403);
    expect(results[1].whitelist, isNull);

    expect(results[2].status, 0);
    expect(results[2].error, 'dial tcp: i/o timeout');

    expect(Po0ReportResult.parseList(''), isEmpty);
    expect(Po0ReportResult.parseList('not json'), isEmpty);
    expect(Po0ReportResult.parseList('{"a":1}'), isEmpty);
  });

  test('日志文案', () {
    expect(
      Po0Reporter.describeResult(
        'AgentB-Exit',
        const Po0ReportResult(url: 'u', status: 200, body: '{"enabled":true,"whitelist":[{"ip":"1.2.3.4","slot":1}],"limit":5,"currentIp":"1.2.3.4"}'),
      ),
      'po0 加白 AgentB-Exit：白名单 1/5，当前 IP 1.2.3.4',
    );
    expect(Po0Reporter.describeResult('n', const Po0ReportResult(url: 'u', status: 403)), 'po0 加白 n 失败：po0 token 无效');
    expect(Po0Reporter.describeResult('n', const Po0ReportResult(url: 'u', status: 500)), 'po0 加白 n 失败：HTTP 500');
    expect(Po0Reporter.describeResult('n', const Po0ReportResult(url: 'u', error: 'refused')), 'po0 加白 n 失败：refused');
    expect(Po0Reporter.describeResult('n', const Po0ReportResult(url: 'u', status: 200, body: 'html')), 'po0 加白 n 失败：应答无法解析');
  });

  test('直连主机：取上报地址的 host（去方括号、转小写），IP 规范化、域名保留，去重', () {
    Po0Server srv(String ip, String url) => Po0Server(serverId: 0, name: '', ip: ip, token: '', url: url);
    final hosts = po0DirectHosts([
      srv('209.248.57.93', 'https://209.248.57.93/api/firewall/a/add?slot=1'),
      srv('209.248.57.93', 'https://209.248.57.93:8443/api/firewall/b/add'), // 同 IP 两个 token → 去重
      srv('', 'https://[2001:DB8::1]/api/firewall/c/add'),
      srv('', 'https://[2001:db8:0::1]:8443/api/firewall/c2/add'), // 同一个 v6 的不同写法
      srv('', 'https://PO0.Example.com/api/firewall/d/add'), // 域名 → 小写保留
      srv('', 'https://po0.example.com:8443/api/firewall/d2/add'), // 同域名不同端口 → 去重
      srv('', 'https://1.2.3.4:21018/api/firewall/e/add'),
      srv('5.6.7.8', ''), // url 解析不出 host 才退回 ip 字段
    ]);
    expect(hosts, ['209.248.57.93', '2001:db8::1', 'po0.example.com', '1.2.3.4', '5.6.7.8']);
    expect(po0DirectRules(hosts), [
      'IP-CIDR,209.248.57.93/32,DIRECT,no-resolve',
      'IP-CIDR6,2001:db8::1/128,DIRECT,no-resolve',
      'DOMAIN,po0.example.com,DIRECT',
      'IP-CIDR,1.2.3.4/32,DIRECT,no-resolve',
      'IP-CIDR,5.6.7.8/32,DIRECT,no-resolve',
    ]);
    expect(po0DirectRules(const []), isEmpty);
    // 旧版落盘的纯 IP 列表照旧生成；不是 IP 也不是合法域名的（逗号会破坏规则）跳过
    expect(po0DirectRules(const ['1.2.3.4', 'bad,host', '']), ['IP-CIDR,1.2.3.4/32,DIRECT,no-resolve']);
  });

  group('自定义 po0 服务器', () {
    test('地址规范化：合法', () {
      const ok = {
        '1.2.3.4': '1.2.3.4',
        ' 1.2.3.4:8443 ': '1.2.3.4:8443',
        'https://1.2.3.4/': '1.2.3.4',
        'http://1.2.3.4:08443': '1.2.3.4:8443',
        'HTTP://FW.Example.com:8443/': 'fw.example.com:8443',
        'fw.example.com': 'fw.example.com',
        'localhost': 'localhost',
        '2001:DB8::1': '[2001:db8::1]',
        '[2001:db8::1]': '[2001:db8::1]',
        '[2001:db8::1]:8443': '[2001:db8::1]:8443',
        'https://[2001:db8::1]:8443/': '[2001:db8::1]:8443',
        'a-b.example.com:65535': 'a-b.example.com:65535',
        '1.2.3.4:1': '1.2.3.4:1',
        '1.2.3.4//': '1.2.3.4', // 结尾连续的 / 全去掉
        'https://fw.example.com:8443///': 'fw.example.com:8443',
        '1.2.3.4:0008443': '1.2.3.4:8443',
        '::ffff:1.2.3.4': '[::ffff:1.2.3.4]',
        '[::FFFF:1.2.3.4]:443': '[::ffff:1.2.3.4]:443',
        '2001:DB8:0:0::1': '[2001:db8:0:0::1]', // 只转小写，不压缩不展开
        '0.0.0.0': '0.0.0.0',
        '255.255.255.255:65535': '255.255.255.255:65535',
      };
      for (final e in ok.entries) {
        expect(parsePo0Address(e.key), (e.value, null), reason: e.key);
        expect(normalizePo0Address(e.key), e.value, reason: e.key);
      }
    });

    test('地址规范化：非法，给出具体提示', () {
      const bad = {
        '': po0AddressEmptyMessage,
        '  ': po0AddressEmptyMessage,
        'https://': po0AddressEmptyMessage,
        '1.2.3.4/api': po0AddressPathMessage,
        '1.2.3.4?x=1': po0AddressPathMessage,
        '1.2.3.4#x': po0AddressPathMessage,
        'user@1.2.3.4': po0AddressPathMessage,
        '1.2.3.4/api/': po0AddressPathMessage,
        'ftp://1.2.3.4': po0AddressPathMessage,
        '1.2.3.4:000000': po0AddressPortMessage,
        '1.2.3.4:100000': po0AddressPortMessage,
        '1.2.3.4.': po0AddressInvalidMessage,
        '1234': po0AddressInvalidMessage,
        '256.1.1.1': po0AddressInvalidMessage,
        '1.2.3.4:0': po0AddressPortMessage,
        '1.2.3.4:65536': po0AddressPortMessage,
        '1.2.3.4:': po0AddressPortMessage,
        '1.2.3.4:abc': po0AddressPortMessage,
        '[2001:db8::1]:0': po0AddressPortMessage,
        '1.2.3.999': po0AddressInvalidMessage,
        '1.2.3': po0AddressInvalidMessage,
        '12345': po0AddressInvalidMessage,
        '01.2.3.4': po0AddressInvalidMessage,
        'fw_example.com': po0AddressInvalidMessage,
        '-fw.example.com': po0AddressInvalidMessage,
        'fw-.example.com': po0AddressInvalidMessage,
        'fw..example.com': po0AddressInvalidMessage,
        'fw.example.com.': po0AddressInvalidMessage,
        'fw example.com': po0AddressInvalidMessage,
        '[2001:db8::1': po0AddressInvalidMessage,
        '[2001:db8::1]8443': po0AddressInvalidMessage,
        '[1.2.3.4]': po0AddressInvalidMessage,
        '[fw.example.com]': po0AddressInvalidMessage,
        'fe80::1%en0': po0AddressInvalidMessage,
        '[fe80::1%en0]': po0AddressInvalidMessage,
        '2001:db8::zz': po0AddressInvalidMessage,
      };
      for (final e in bad.entries) {
        expect(parsePo0Address(e.key), (null, e.value), reason: e.key);
        expect(normalizePo0Address(e.key), isNull, reason: e.key);
      }
      // 不带方括号的「v6:端口」：提示要加方括号（`2001:db8::1:8443` 本身是合法 v6，只能按裸 v6 收）
      expect(parsePo0Address('2001:db8:1:2:3:4:5:6:8443'), (null, po0AddressV6PortMessage));
      expect(parsePo0Address('2001:db8::1:8443'), ('[2001:db8::1:8443]', null));
    });

    test('token 校验：与主控同一个正则', () {
      for (final t in ['pgnfw_abcd', 'pgnfw_abcd1234wxyz', ' pgnfw_a-b_c@2 ', 'pgnfw_abcd@0', 'pgnfw_abcd@99', 'pgnfw_${'a' * 200}']) {
        expect(validatePo0Token(t), isNull, reason: t);
      }
      expect(validatePo0Token(''), po0TokenEmptyMessage);
      expect(validatePo0Token('   '), po0TokenEmptyMessage);
      for (final t in ['pgnfw_abc', 'abcd1234', 'PGNFW_abcd', 'pgnfw_abcd@', 'pgnfw_abcd@123', 'pgnfw_ab cd', 'pgnfw_abc.d', 'pgnfw_abcd@2@3', 'pgnfw_${'a' * 201}']) {
        expect(validatePo0Token(t), po0TokenInvalidMessage, reason: t);
      }
    });

    test('上报地址：去掉 @槽位，有槽位加 ?slot=N', () {
      expect(po0ReportUrl('1.2.3.4', 'pgnfw_abcd1234wxyz'), 'https://1.2.3.4/api/firewall/pgnfw_abcd1234wxyz/add');
      expect(po0ReportUrl('[2001:db8::1]:8443', 'pgnfw_abcd1234wxyz@2'), 'https://[2001:db8::1]:8443/api/firewall/pgnfw_abcd1234wxyz/add?slot=2');
      expect(po0ReportUrl('fw.example.com:8443', ' pgnfw_abcd@12 '), 'https://fw.example.com:8443/api/firewall/pgnfw_abcd/add?slot=12');
    });

    test('token 脱敏', () {
      expect(maskPo0Token('pgnfw_abcd1234wxyz@2'), 'pgnfw_••••wxyz@2');
      expect(maskPo0Token('pgnfw_abcd1234wxyz'), 'pgnfw_••••wxyz');
      expect(maskPo0Token('pgnfw_abcd1234'), 'pgnfw_••••1234'); // 正好 8 个字符
      expect(maskPo0Token('pgnfw_abcd123'), 'pgnfw_••••'); // 少于 8 个
      expect(maskPo0Token('pgnfw_abcd123@3'), 'pgnfw_••••@3');
      expect(maskPo0Token('whatever-secret'), '••••');
    });

    test('文字里的 token 脱敏：上报地址那一段 + 散落的 pgnfw_…', () {
      expect(
        redactPo0('Post "https://1.2.3.4/api/firewall/pgnfw_abcd1234wxyz/add?slot=2": dial tcp 1.2.3.4:443: i/o timeout'),
        'Post "https://1.2.3.4/api/firewall/pgnfw_••••wxyz/add?slot=2": dial tcp 1.2.3.4:443: i/o timeout',
      );
      expect(redactPo0('https://[::1]/api/firewall/secret-debug-token/add'), 'https://[::1]/api/firewall/••••/add');
      expect(redactPo0('token pgnfw_abcd1234wxyz@2 无效'), 'token pgnfw_••••wxyz@2 无效');
      // 已脱敏的不再动；没有 token 的原样
      expect(redactPo0('po0 加白 1.2.3.4（pgnfw_••••wxyz@2）：白名单 1/5'), 'po0 加白 1.2.3.4（pgnfw_••••wxyz@2）：白名单 1/5');
      expect(redactPo0('白名单 1/5，当前 IP 1.2.3.4'), '白名单 1/5，当前 IP 1.2.3.4');
    });

    test('合并：自定义追加在主控之后，按上报地址去重，不合法的跳过；直连规则含域名', () {
      const panel = [
        Po0Server(serverId: 2, name: 'AgentB-Exit', ip: '209.248.57.93', token: 'pgnfw_abcd1234wxyz', slot: 1, url: 'https://209.248.57.93/api/firewall/pgnfw_abcd1234wxyz/add?slot=1'),
      ];
      final merged = mergePo0Servers(panel, const [
        Po0CustomServer(address: '209.248.57.93', token: 'pgnfw_abcd1234wxyz@1'), // 与主控那条同一个上报地址
        Po0CustomServer(address: 'fw.example.com:8443', token: 'pgnfw_efgh5678ijkl@2'),
        Po0CustomServer(address: 'fw.example.com:8443', token: 'pgnfw_efgh5678ijkl@2'), // 自己重复
        Po0CustomServer(address: '[2001:db8::1]', token: 'pgnfw_mnop9012'),
        Po0CustomServer(address: 'bad host', token: 'pgnfw_qrst3456'),
        Po0CustomServer(address: '5.6.7.8', token: 'not-a-token'),
      ]);
      expect(merged.map((s) => s.url), [
        'https://209.248.57.93/api/firewall/pgnfw_abcd1234wxyz/add?slot=1',
        'https://fw.example.com:8443/api/firewall/pgnfw_efgh5678ijkl/add?slot=2',
        'https://[2001:db8::1]/api/firewall/pgnfw_mnop9012/add',
      ]);
      expect(merged.first.name, 'AgentB-Exit');
      expect(merged[1].name, 'fw.example.com:8443（pgnfw_••••ijkl@2）');
      expect(merged[1].slot, 2);
      expect(merged[2].slot, isNull);
      // 没有主控列表时只剩自定义的
      expect(mergePo0Servers(const [], const [Po0CustomServer(address: '1.2.3.4', token: 'pgnfw_abcd')]).single.url,
          'https://1.2.3.4/api/firewall/pgnfw_abcd/add');
      // 直连主机：主控的 IP + 自定义的域名 / v6
      expect(po0DirectRules(po0DirectHosts(merged)), [
        'IP-CIDR,209.248.57.93/32,DIRECT,no-resolve',
        'DOMAIN,fw.example.com,DIRECT',
        'IP-CIDR6,2001:db8::1/128,DIRECT,no-resolve',
      ]);
    });

    test('日志文案：名字找不到时退回的上报地址、核心错误里的 token 都脱敏', () {
      expect(
        Po0Reporter.describeResult(
          'https://1.2.3.4/api/firewall/pgnfw_abcd1234wxyz/add',
          const Po0ReportResult(
            url: 'https://1.2.3.4/api/firewall/pgnfw_abcd1234wxyz/add',
            error: 'Post "https://1.2.3.4/api/firewall/pgnfw_abcd1234wxyz/add": context deadline exceeded',
          ),
        ),
        'po0 加白 https://1.2.3.4/api/firewall/pgnfw_••••wxyz/add 失败：'
        'Post "https://1.2.3.4/api/firewall/pgnfw_••••wxyz/add": context deadline exceeded',
      );
    });
  });

  group('主控条目在本机修改（Design/po0-panel-override.md）', () {
    // 主控给的：带加白地址与槽位；另一台没槽位、IPv6、带端口
    const a = Po0Server(
      serverId: 2,
      name: 'AgentB-Exit',
      ip: '209.248.57.93',
      token: 'pgnfw_abcd1234wxyz',
      slot: 1,
      url: 'https://fw.panel.example/api/firewall/pgnfw_abcd1234wxyz/add?slot=1',
      address: 'fw.panel.example',
      panelHost: 'panel.example.com',
    );
    const b = Po0Server(
      serverId: 3,
      name: 'v6',
      ip: '2001:db8::9',
      token: 'pgnfw_efgh5678ijkl',
      url: 'https://[2001:db8::9]:8443/api/firewall/pgnfw_efgh5678ijkl/add',
      panelHost: 'panel.example.com',
    );

    test('解析：记下 address 与主控主机名（小写）；键 = 主控主机名#server_id，server_id 缺失 / 0 时退回 url', () {
      final list = Po0Server.parse({
        'success': true,
        'servers': [
          {...server, 'address': 'fw.panel.example'},
          {'name': 'no-id', 'token': 'pgnfw_x', 'url': 'https://1.2.3.4/api/firewall/pgnfw_x/add'},
        ],
      }, panelHost: 'Panel.Example.COM');
      expect(list[0].address, 'fw.panel.example');
      expect(list[0].panelHost, 'panel.example.com');
      expect(list[0].overrideKey, 'panel.example.com#2');
      expect(list[1].address, '');
      expect(list[1].overrideKey, 'panel.example.com#url:https://1.2.3.4/api/firewall/pgnfw_x/add');
      expect(po0PanelKey('A.example', 0, 'https://u'), 'a.example#url:https://u');
      expect(po0PanelKey('a.example', 7, 'https://u'), 'a.example#7');
      // 自定义条目、没传主机名的解析：主机名为空
      expect(Po0Server.parse({'success': true, 'servers': [server]}).single.overrideKey, '#2');
    });

    test('上报地址里的主机[:端口]：规范形式，IPv6 带方括号，缺省端口不写', () {
      expect(po0UrlAddress(a.url), 'fw.panel.example');
      expect(po0UrlAddress(b.url), '[2001:db8::9]:8443');
      expect(po0UrlAddress('https://1.2.3.4:443/api/firewall/t/add'), '1.2.3.4');
      expect(po0UrlAddress('https://FW.Example.com:08443/x'), 'fw.example.com:8443');
      expect(po0UrlAddress('not a url'), isNull);
    });

    test('有效条目：没覆盖 / 只有 enabled:true 原样用主控 url；关掉 → 不报', () {
      expect(identical(po0PanelTarget(a, null), a), isTrue);
      expect(identical(po0PanelTarget(a, const Po0PanelOverride(enabled: true)), a), isTrue);
      expect(po0PanelTarget(a, const Po0PanelOverride(enabled: false)), isNull);
      // 关掉的同时改了地址：也不报；不看开关时照样算出改后的样子（列表里显示用）
      const off = Po0PanelOverride(address: '5.6.7.8', enabled: false);
      expect(po0PanelTarget(a, off), isNull);
      expect(po0ApplyOverride(a, off).url, 'https://5.6.7.8/api/firewall/pgnfw_abcd1234wxyz/add?slot=1');
      expect(po0OverrideModifies(off), isTrue);
      expect(po0OverrideModifies(const Po0PanelOverride(enabled: false)), isFalse);
      expect(po0OverrideModifies(null), isFalse);
    });

    test('有效条目：改地址 / token / 槽位按自定义 po0 同一拼法重拼，没改的栏跟随主控', () {
      // 只改地址：token、槽位跟主控
      final addr = po0PanelTarget(a, const Po0PanelOverride(address: '[2001:db8::1]:8443'))!;
      expect(addr.url, 'https://[2001:db8::1]:8443/api/firewall/pgnfw_abcd1234wxyz/add?slot=1');
      expect(addr.slot, 1);
      expect(addr.name, 'AgentB-Exit');
      expect(addr.overrideKey, a.overrideKey);
      // 只改 token：地址取主控 url 里的主机[:端口]
      expect(
        po0PanelTarget(b, const Po0PanelOverride(token: 'pgnfw_NEWtoken0001'))!.url,
        'https://[2001:db8::9]:8443/api/firewall/pgnfw_NEWtoken0001/add',
      );
      // 只改槽位
      final slot = po0PanelTarget(b, const Po0PanelOverride(slot: 0))!;
      expect(slot.url, 'https://[2001:db8::9]:8443/api/firewall/pgnfw_efgh5678ijkl/add?slot=0');
      expect(slot.slot, 0);
      // 槽位 -1：主控给了槽位、本机不带
      final noSlot = po0PanelTarget(a, const Po0PanelOverride(slot: -1))!;
      expect(noSlot.url, 'https://fw.panel.example/api/firewall/pgnfw_abcd1234wxyz/add');
      expect(noSlot.slot, isNull);
      // 三样都改
      expect(
        po0PanelTarget(a, const Po0PanelOverride(address: '1.2.3.4:8443', token: 'pgnfw_zzzz9999', slot: 9))!.url,
        'https://1.2.3.4:8443/api/firewall/pgnfw_zzzz9999/add?slot=9',
      );
    });

    test('保存：与主控相同的栏不记，全都相同 → null；不带槽位在主控有槽位时记 -1', () {
      expect(
        po0OverrideFromEdit(a, address: 'fw.panel.example', token: 'pgnfw_abcd1234wxyz', slot: 1, enabled: true),
        isNull,
      );
      expect(
        po0OverrideFromEdit(a, address: '1.2.3.4', token: 'pgnfw_abcd1234wxyz', slot: 1, enabled: true),
        const Po0PanelOverride(address: '1.2.3.4'),
      );
      expect(
        po0OverrideFromEdit(a, address: 'fw.panel.example', token: 'pgnfw_abcd1234wxyz', slot: null, enabled: true),
        const Po0PanelOverride(slot: -1),
      );
      // 主控没给槽位、这里也不带：不记
      expect(
        po0OverrideFromEdit(b, address: '[2001:db8::9]:8443', token: 'pgnfw_efgh5678ijkl', slot: null, enabled: true),
        isNull,
      );
      expect(
        po0OverrideFromEdit(b, address: '[2001:db8::9]:8443', token: 'pgnfw_efgh5678ijkl', slot: 3, enabled: false),
        const Po0PanelOverride(slot: 3, enabled: false),
      );
      expect(
        po0OverrideFromEdit(a, address: 'fw.panel.example', token: 'pgnfw_other0000', slot: 1, enabled: false),
        const Po0PanelOverride(token: 'pgnfw_other0000', enabled: false),
      );
      // 存一份再按它算有效条目，与主控同值的栏仍跟随主控
      final o = po0OverrideFromEdit(a, address: 'fw2.example', token: 'pgnfw_abcd1234wxyz', slot: 1, enabled: true);
      expect(po0PanelTarget(a, o)!.url, 'https://fw2.example/api/firewall/pgnfw_abcd1234wxyz/add?slot=1');
    });

    test('落盘：没有的字段不写；读回相同；设置里缺省是空表', () {
      expect(const Po0PanelOverride(slot: -1).toJson(), {'slot': -1});
      expect(const Po0PanelOverride(address: '1.2.3.4', enabled: false).toJson(), {'address': '1.2.3.4', 'enabled': false});
      expect(Po0PanelOverride.fromJson(const {'token': 'pgnfw_abcd', 'slot': 2}), const Po0PanelOverride(token: 'pgnfw_abcd', slot: 2));
      expect(MeowSettings.fromJson(const {}).po0PanelOverrides, isEmpty);
      final settings = const MeowSettings(
        po0PanelOverrides: {'panel.example.com#2': Po0PanelOverride(address: '1.2.3.4', slot: -1)},
      );
      final back = MeowSettings.fromJson(json.decode(json.encode(settings.toJson())) as Map<String, Object?>);
      expect(back.po0PanelOverrides, {'panel.example.com#2': const Po0PanelOverride(address: '1.2.3.4', slot: -1)});
    });

    test('token / 槽位输入校验', () {
      expect(validatePo0PanelToken(' pgnfw_abcd '), isNull);
      expect(validatePo0PanelToken(''), po0TokenEmptyMessage);
      expect(validatePo0PanelToken('pgnfw_abcd@2'), po0PanelTokenSlotMessage);
      expect(validatePo0PanelToken('pgnfw_abc'), po0PanelTokenInvalidMessage);
      expect(validatePo0PanelToken('token_abcd'), po0PanelTokenInvalidMessage);
      expect(parsePo0Slot(''), (null, null));
      expect(parsePo0Slot(' 0 '), (0, null));
      expect(parsePo0Slot('99'), (99, null));
      expect(parsePo0Slot('07'), (7, null));
      expect(parsePo0Slot('100'), (null, po0SlotInvalidMessage));
      expect(parsePo0Slot('-1'), (null, po0SlotInvalidMessage));
      expect(parsePo0Slot('a'), (null, po0SlotInvalidMessage));
    });

    test('合并：关掉的不报、不加直连；改后与自定义同一个上报地址时去重、主控那条在前', () {
      final overrides = {
        a.overrideKey: const Po0PanelOverride(address: '198.51.100.7'),
        b.overrideKey: const Po0PanelOverride(enabled: false),
        // 别家主控同一个 server_id 的覆盖不影响这台
        'other.example#2': const Po0PanelOverride(enabled: false),
      };
      final merged = mergePo0Servers(
        const [a, b],
        const [
          Po0CustomServer(address: '198.51.100.7', token: 'pgnfw_abcd1234wxyz@1'), // 与改后的 a 同一个上报地址
          Po0CustomServer(address: 'fw.example.com', token: 'pgnfw_ijkl0000'),
        ],
        overrides: overrides,
      );
      expect(merged.map((s) => s.url), [
        'https://198.51.100.7/api/firewall/pgnfw_abcd1234wxyz/add?slot=1',
        'https://fw.example.com/api/firewall/pgnfw_ijkl0000/add',
      ]);
      expect(merged.first.name, 'AgentB-Exit');
      // b 关掉了：它的 IPv6 不进直连规则
      expect(po0DirectRules(po0DirectHosts(merged)), [
        'IP-CIDR,198.51.100.7/32,DIRECT,no-resolve',
        'DOMAIN,fw.example.com,DIRECT',
      ]);
      // 没有覆盖时照旧
      expect(mergePo0Servers(const [a, b], const []).map((s) => s.url), [a.url, b.url]);
    });
  });

  // ---- v1 / v2 版本切换（规格：MeowX 仓库 Design/po0-v2-clients.md） ----

  group('v2：地址拼法与版本识别', () {
    const base = 'https://console.po0.io/modules/servers/penguin/api/firewall.php';

    test('拼法：参数顺序 action, serviceId, token, slot，与主控逐字节一致', () {
      expect(po0V2ReportUrl(4321, 'pgnfw_FAKEtoken1234'), '$base?action=add&serviceId=4321&token=pgnfw_FAKEtoken1234');
      expect(
        po0V2ReportUrl(4321, ' pgnfw_FAKEtoken1234@0 '),
        '$base?action=add&serviceId=4321&token=pgnfw_FAKEtoken1234&slot=0',
      );
    });

    test('按形状认：路径以 /firewall.php 结尾且带 serviceId 与 token = v2；v1 地址里恰好带 serviceId 字样不误判', () {
      for (final u in [
        '$base?action=add&serviceId=4321&token=pgnfw_FAKEtoken1234',
        'http://127.0.0.1:8080/x/firewall.php?slot=1&token=t&serviceId=1',
      ]) {
        expect(po0IsV2Url(u), isTrue, reason: u);
      }
      for (final u in [
        '$base?action=add&serviceId=4321',
        '$base?action=add&token=pgnfw_FAKEtoken1234',
        'https://1.2.3.4/api/firewall/pgnfw_serviceId/add?slot=2',
        'https://1.2.3.4/api/firewall/pgnfw_FAKEtoken1234/add?serviceId=1&token=x',
        'https://serviceid.example/api/firewall/pgnfw_FAKEtoken1234/add',
        '',
      ]) {
        expect(po0IsV2Url(u), isFalse, reason: u);
      }
    });

    test('列表写法、直连规则、槽位、脱敏都认 v2', () {
      const u = '$base?action=add&serviceId=4321&token=pgnfw_FAKEtoken1234&slot=2';
      expect(po0UrlLabel(u), 'v2 · serviceId 4321 · pgnfw_••••1234@2');
      expect(po0SlotFromUrl(u), 2);
      const s = Po0Server(serverId: 1, name: '', ip: '1.2.3.4', token: '', url: u);
      expect(po0DirectRules(po0DirectHosts(const [s])), ['DOMAIN,console.po0.io,DIRECT']);
      expect(redactPo0('Get "$u": EOF'), 'Get "$base?action=add&serviceId=4321&token=pgnfw_••••1234&slot=2": EOF');
      expect(redactPo0('$base?token=secret&serviceId=1'), '$base?token=••••&serviceId=1');
    });

    test('粘整条链接：两种都认，参数乱序、多余参数、@槽位；不是链接的不管', () {
      (Po0Version, String, int?, String?, int?)? pick(String t) {
        final (l, e) = parsePo0Link(t);
        expect(e, isNull, reason: t);
        return l == null ? null : (l.version, l.token, l.slot, l.address, l.serviceId);
      }

      const token = 'pgnfw_FAKEtoken1234';
      expect(pick(' $base?action=add&serviceId=4321&token=$token '), (Po0Version.v2, token, null, null, 4321));
      expect(pick('$base?slot=3&x=1&token=$token&serviceId=4321&action=add'), (Po0Version.v2, token, 3, null, 4321));
      expect(pick('$base?serviceId=4321&token=$token@5'), (Po0Version.v2, token, 5, null, 4321));
      expect(pick('https://1.2.3.4/api/firewall/$token/add'), (Po0Version.v1, token, null, '1.2.3.4', null));
      expect(
        pick('https://[2001:DB8::1]:8443/api/firewall/$token/add?slot=0'),
        (Po0Version.v1, token, 0, '[2001:db8::1]:8443', null),
      );
      expect(pick('fw.example.com:8443/api/firewall/$token/add'), (Po0Version.v1, token, null, 'fw.example.com:8443', null));
      for (final t in ['', '1.2.3.4', 'https://1.2.3.4/', token, '$token@2', '1.2.3.4/api']) {
        expect(pick(t), isNull, reason: t);
      }
    });

    test('粘整条链接：缺参数 / 不合法 / 不是官方主机 → 提示', () {
      const token = 'pgnfw_FAKEtoken1234';
      const bad = {
        '$base?action=add&token=$token': po0LinkServiceIdMessage,
        '$base?action=add&serviceId=0&token=$token': po0LinkServiceIdMessage,
        '$base?action=add&serviceId=abc&token=$token': po0LinkServiceIdMessage,
        '$base?action=add&serviceId=4321': po0LinkTokenMessage,
        '$base?action=add&serviceId=4321&token=abc': po0LinkTokenMessage,
        '$base?action=add&serviceId=4321&token=$token&slot=100': po0LinkSlotMessage,
        'http://console.po0.io/x/firewall.php?serviceId=1&token=$token': po0V2LinkHostMessage,
        'https://evil.example/x/firewall.php?serviceId=1&token=$token': po0V2LinkHostMessage,
        'https://console.po0.io@evil.example/firewall.php?serviceId=1&token=$token': po0V2LinkHostMessage,
        'https://1.2.3.4/api/firewall/abc/add': po0LinkTokenMessage,
        'https://1.2.3.4/api/firewall/': po0LinkTokenMessage,
      };
      for (final e in bad.entries) {
        expect(parsePo0Link(e.key), (null, e.value), reason: e.key);
      }
    });

    test('serviceId 输入', () {
      expect(parsePo0ServiceId(' 4321 '), (4321, null));
      expect(parsePo0ServiceId(''), (null, po0ServiceIdEmptyMessage));
      for (final t in ['0', '-1', '1.5', 'a', '1234567890123456']) {
        expect(parsePo0ServiceId(t), (null, po0ServiceIdInvalidMessage), reason: t);
      }
    });
  });

  group('v2：主控条目与本机覆盖', () {
    const v1Url = 'https://1.2.3.4/api/firewall/pgnfw_FAKEpanel1111/add?slot=1';
    const v2Base = 'https://console.example/penguin/api/firewall.php'; // 与内置地址不同，验证保留主控的
    const v2Url = '$v2Base?action=add&serviceId=4321&token=pgnfw_FAKEpanel1111&slot=1';
    Po0Server parse(Map<String, Object?> extra) => Po0Server.parse({
      'success': true,
      'servers': [
        {'server_id': 12, 'name': '华东', 'token': 'pgnfw_FAKEpanel1111', 'slot': 1, 'url': v1Url, ...extra},
      ],
    }, panelHost: 'panel.example.com').single;
    final onV1 = parse({'version': 'v1', 'service_id': 4321, 'url_v2': v2Url});
    final onV2 = parse({'version': 'v2', 'service_id': 4321, 'url_v2': v2Url});
    String? target(Po0Server s, [Po0PanelOverride? o]) => po0PanelTarget(s, o)?.url;

    test('解析：新字段；没有或认不得的版本 = v1；serviceId 不是正整数 = 没有', () {
      expect((onV2.version, onV2.serviceId, onV2.urlV2), (Po0Version.v2, 4321, v2Url));
      final old = parse({});
      expect((old.version, old.serviceId, old.urlV2), (Po0Version.v1, null, ''));
      expect(identical(po0PanelTarget(old, null), old), isTrue);
      expect(parse({'version': 'v3'}).version, Po0Version.v1);
      expect(parse({'service_id': 0}).serviceId, isNull);
      expect(parse({'service_id': -3}).serviceId, isNull);
    });

    test('url 为空、只有 v2：照样收；两个都没有才丢；server_id 缺失时键退回 v2 地址', () {
      final only = parse({'url': '', 'version': 'v2', 'service_id': 4321, 'url_v2': v2Url});
      expect(target(only), v2Url);
      expect(only.overrideKey, 'panel.example.com#12');
      final noId = parse({'server_id': null, 'url': null, 'version': 'v2', 'url_v2': v2Url});
      expect(noId.overrideKey, 'panel.example.com#url:$v2Url');
      expect(Po0Server.parse({'success': true, 'servers': [{'server_id': 1, 'url': '', 'version': 'v2'}]}), isEmpty);
      // 本机切到 v1：没有地址 → 不报、写明缺什么，不悄悄用 v2；补上地址就能报
      const toV1 = Po0PanelOverride(version: Po0Version.v1);
      expect(target(only, toV1), isNull);
      expect(po0MissingText(po0ApplyOverride(only, toV1)), '缺上报地址');
      expect(
        target(only, toV1.copyWith(address: '5.6.7.8')),
        'https://5.6.7.8/api/firewall/pgnfw_FAKEpanel1111/add?slot=1',
      );
    });

    test('跟随主控的版本；本机切换版本用主控给的那条原文', () {
      expect(target(onV1), v1Url);
      expect(target(onV2), v2Url);
      expect(target(onV1, const Po0PanelOverride(version: Po0Version.v2)), v2Url);
      expect(target(onV2, const Po0PanelOverride(version: Po0Version.v1)), v1Url);
      expect(target(onV2, const Po0PanelOverride(enabled: false)), isNull);
      expect(po0MissingText(po0ApplyOverride(onV2, null)), isNull);
    });

    test('v2 改 token / 槽位 / serviceId：保留主控 url_v2 的 ? 之前，重拼查询串；地址覆盖用不到', () {
      expect(
        target(onV2, const Po0PanelOverride(serviceId: 9)),
        '$v2Base?action=add&serviceId=9&token=pgnfw_FAKEpanel1111&slot=1',
      );
      expect(
        target(onV2, const Po0PanelOverride(token: 'pgnfw_FAKElocal2222')),
        '$v2Base?action=add&serviceId=4321&token=pgnfw_FAKElocal2222&slot=1',
      );
      expect(
        target(onV2, const Po0PanelOverride(slot: -1)),
        '$v2Base?action=add&serviceId=4321&token=pgnfw_FAKEpanel1111',
      );
      expect(target(onV2, const Po0PanelOverride(address: '5.6.7.8')), v2Url);
      // v1 用不到 serviceId
      expect(target(onV1, const Po0PanelOverride(serviceId: 9)), v1Url);
    });

    test('主控没给 url_v2（老主控）：本机填 serviceId 用内置地址；没填 → 缺 serviceId、不报', () {
      final old = parse({});
      const toV2 = Po0PanelOverride(version: Po0Version.v2);
      expect(target(old, toV2), isNull);
      expect(po0MissingText(po0ApplyOverride(old, toV2)), '缺 serviceId');
      expect(target(old, toV2.copyWith(serviceId: 7)), po0V2ReportUrl(7, 'pgnfw_FAKEpanel1111@1'));
      // url_v2 不是认得的形状：不拿去发（核心会当成 v1 去 POST），用内置地址重拼
      final odd = parse({'version': 'v2', 'service_id': 7, 'url_v2': 'https://console.example/other?x=1'});
      expect(target(odd), po0V2ReportUrl(7, 'pgnfw_FAKEpanel1111@1'));
    });

    test('保存：与主控相同的不记；切版本时另一种的值留着；任何一个被记下都算已修改', () {
      Po0PanelOverride? edit(Po0Server s, {Po0Version? version, String? address = '1.2.3.4', int? serviceId = 4321}) =>
          po0OverrideFromEdit(
            s,
            address: address,
            token: s.token,
            slot: s.slot,
            enabled: true,
            version: version ?? s.version,
            serviceId: serviceId,
          );
      expect(edit(onV1), isNull);
      expect(edit(onV2), isNull);
      expect(edit(onV1, version: Po0Version.v2), const Po0PanelOverride(version: Po0Version.v2));
      final both = edit(onV1, version: Po0Version.v2, address: '5.6.7.8', serviceId: 9)!;
      expect(both, const Po0PanelOverride(version: Po0Version.v2, address: '5.6.7.8', serviceId: 9));
      expect(target(onV1, both), '$v2Base?action=add&serviceId=9&token=pgnfw_FAKEpanel1111&slot=1');
      // 切回 v1：改过的地址还在
      expect(
        target(onV1, both.copyWith(version: null)),
        'https://5.6.7.8/api/firewall/pgnfw_FAKEpanel1111/add?slot=1',
      );
      expect(po0OverrideModifies(const Po0PanelOverride(version: Po0Version.v2)), isTrue);
      expect(po0OverrideModifies(const Po0PanelOverride(serviceId: 9)), isTrue);
    });

    test('落盘：键名 version / service_id，没有的不写；老数据读写逐字节不变；认不得的版本当没有', () {
      expect(const Po0PanelOverride(version: Po0Version.v2, serviceId: 9).toJson(), {'version': 'v2', 'service_id': 9});
      expect(
        Po0PanelOverride.fromJson(const {'version': 'v2', 'service_id': 9}),
        const Po0PanelOverride(version: Po0Version.v2, serviceId: 9),
      );
      expect(Po0PanelOverride.fromJson(const {'version': 'v9'}).version, isNull);
      const oldCustom = {'address': '1.2.3.4', 'token': 'pgnfw_FAKEtoken1234', 'note': ''};
      expect(Po0CustomServer.fromJson(oldCustom).toJson(), oldCustom);
      // v2 没填地址也照写空串
      expect(const Po0CustomServer(token: 'pgnfw_abcd', version: Po0Version.v2, serviceId: 9).toJson(), {
        'address': '',
        'token': 'pgnfw_abcd',
        'note': '',
        'version': 'v2',
        'service_id': 9,
      });
    });

    test('自己添加的：v2 用 serviceId；缺了不报；与主控同一台按整条地址去重，同主机不同 serviceId 各算一台', () {
      const c = Po0CustomServer(token: 'pgnfw_FAKEpanel1111@1', version: Po0Version.v2, serviceId: 4321);
      final t = po0CustomTarget(c)!;
      expect(t.url, po0V2ReportUrl(4321, 'pgnfw_FAKEpanel1111@1'));
      expect(t.name, 'serviceId 4321（pgnfw_••••1111@1）');
      expect(po0CustomTarget(c.copyWith(note: '洛杉矶'))!.name, '洛杉矶');
      expect(po0CustomTarget(c.copyWith(serviceId: null)), isNull);
      expect(po0CustomLabels(c), ('v2 · serviceId 4321', 'pgnfw_••••1111@1'));
      expect(po0CustomLabels(c.copyWith(note: '洛杉矶')), ('洛杉矶', 'v2 · serviceId 4321 · pgnfw_••••1111@1'));
      // 切回 v1 用留着的地址
      expect(
        po0CustomTarget(c.copyWith(address: '1.2.3.4', version: null))!.url,
        'https://1.2.3.4/api/firewall/pgnfw_FAKEpanel1111/add?slot=1',
      );

      final official = parse({
        'version': 'v2',
        'service_id': 4321,
        'url_v2': '$po0V2Endpoint?action=add&serviceId=4321&token=pgnfw_FAKEpanel1111&slot=1',
      });
      final merged = mergePo0Servers([official], [c, c.copyWith(serviceId: 5)]);
      expect(merged.map((s) => s.url), [official.urlV2, po0V2ReportUrl(5, 'pgnfw_FAKEpanel1111@1')]);
    });
  });
}
