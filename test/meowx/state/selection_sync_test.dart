import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/meowx/state/selection_sync.dart';
import 'package:bett_box/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

Group _group(String name, String now, List<String> members, {GroupType type = GroupType.Selector}) => Group(
  type: type,
  name: name,
  now: now,
  all: [for (final m in members) Proxy(name: m, type: 'Socks5')],
);

void main() {
  test('用户换了选择：内核的当前成员写回保存的选择', () {
    final next = syncSelectionsFromCore(
      previous: [_group('代理', '香港', ['香港', '东京'])],
      current: [_group('代理', '东京', ['香港', '东京'])],
      saved: {'代理': '香港', '别的组': 'x'},
    );
    expect(next, {'代理': '东京', '别的组': 'x'});
  });

  test('保存的节点不在新列表里（订阅更新后改名 / 新增节点排在最前）：不被第一个成员盖掉', () {
    // 订阅更新：原来选的「香港 剩 80G」改名成「香港 剩 79G」，最前面还多了一个新节点
    final next = syncSelectionsFromCore(
      previous: [_group('代理', '香港 剩 80G', ['香港 剩 80G', '东京'])],
      current: [_group('代理', '新节点', ['新节点', '香港 剩 79G', '东京'])],
      saved: {'代理': '香港 剩 80G'},
    );
    expect(next, isNull);
  });

  test('保存的节点还在、内核却换了：照旧写回；没有保存过的组也写回', () {
    expect(
      syncSelectionsFromCore(
        previous: [_group('代理', '香港', ['香港', '东京'])],
        current: [_group('代理', '东京', ['新节点', '香港', '东京'])],
        saved: {'代理': '香港'},
      ),
      {'代理': '东京'},
    );
    expect(
      syncSelectionsFromCore(
        previous: [_group('代理', '香港', ['香港', '东京'])],
        current: [_group('代理', '东京', ['香港', '东京'])],
        saved: {},
      ),
      {'代理': '东京'},
    );
  });

  test('界面显示：保存的节点不在组里时显示内核实际在用的成员，回来后又显示它', () {
    final gone = _group('代理', '新节点', ['新节点', '东京']);
    expect(gone.remembers('香港'), isFalse);
    expect(gone.currentSelected('香港'), '新节点');
    final back = _group('代理', '香港', ['新节点', '香港', '东京']);
    expect(back.currentSelected('香港'), '香港');
    // 刚点完、内核还没回报时仍先显示用户点的那个
    expect(_group('代理', '新节点', ['新节点', '香港']).currentSelected('香港'), '香港');
    expect(gone.currentSelected(null), '新节点');
  });

  group('节点改名后认回同一个节点', () {
    const before = '''
mixed-port: 7890
proxies:
  - {name: "香港 398.22GB📊 26Days⏳", type: trojan, server: hk.example.com, port: 443, password: p}
  - name: 东京
    type: ss
    server: jp.example.com
    port: 8388
    cipher: aes-128-gcm
    password: p
  - {name: 同机房 A, type: vless, server: dup.example.com, port: 443, uuid: a}
  - {name: 同机房 B, type: vless, server: dup.example.com, port: 443, uuid: b}
  - {name: 要下线的, type: ss, server: gone.example.com, port: 1, cipher: aes-128-gcm, password: p}
proxy-groups:
  - {name: 代理, type: select, proxies: [东京]}
rules:
  - MATCH,代理
''';
    const after = '''
proxies:
- {name: 新节点, type: trojan, server: new.example.com, port: 443, password: p}
- {name: "香港 397.10GB📊 25Days⏳", type: trojan, server: hk.example.com, port: 443, password: p}
- {name: 东京, type: ss, server: jp.example.com, port: 8388, cipher: aes-128-gcm, password: p}
- {name: 同机房 甲, type: vless, server: dup.example.com, port: 443, uuid: a}
- {name: 同机房 乙, type: vless, server: dup.example.com, port: 443, uuid: b}
proxy-groups:
- {name: 代理, type: select, proxies: [新节点]}
rules: [MATCH,代理]
''';

    test('只是名字变了：旧名对到新名；同一（类型, 服务器, 端口）的几个按内容分得清；没变的、下线的不动', () {
      expect(renamedNodes(before, after), {
        '香港 398.22GB📊 26Days⏳': '香港 397.10GB📊 25Days⏳',
        '同机房 A': '同机房 甲',
        '同机房 B': '同机房 乙',
      });
      // only：只要保存的选择用到的那几个
      expect(renamedNodes(before, after, only: {'同机房 A', '东京', ''}), {'同机房 A': '同机房 甲'});
      expect(renamedNodes(before, after, only: {'东京'}), isEmpty);
    });

    test('保存的选择跟着换名；没有改名时返回 null', () {
      final renames = renamedNodes(before, after);
      expect(
        remapSelections({'代理': '香港 398.22GB📊 26Days⏳', '流媒体': '东京', '自动': ''}, renames),
        {'代理': '香港 397.10GB📊 25Days⏳', '流媒体': '东京', '自动': ''},
      );
      expect(remapSelections({'代理': '东京'}, renames), isNull);
      expect(remapSelections({'代理': '东京'}, const {}), isNull);
    });

    test('旧名在新订阅里还在（换给了别的节点）、内容解析不了：不改', () {
      const swapped = '''
proxies:
  - {name: 东京, type: trojan, server: hk.example.com, port: 443, password: p}
  - {name: "香港 398.22GB📊 26Days⏳", type: ss, server: jp.example.com, port: 8388, cipher: aes-128-gcm, password: p}
''';
      expect(renamedNodes(before, swapped), isEmpty);
      expect(renamedNodes(before, 'not: [yaml'), isEmpty);
      expect(renamedNodes('rules: []', after), isEmpty);
    });

    test('去掉主控追加的流量 / 有效期尾缀，重名的 (n) 留着', () {
      expect(baseNodeName('香港 01 75.9GB📊 12天⏳'), '香港 01');
      expect(baseNodeName('香港 01 72.5%📊 20261028⏳'), '香港 01');
      expect(baseNodeName('美国 398.22GB📊 26Days⏳'), '美国');
      expect(baseNodeName('香港 01 75.9GB📊 12天⏳ (2)'), '香港 01 (2)');
      expect(baseNodeName('香港 01 512.0MB📊'), '香港 01');
      expect(baseNodeName('香港 01 1.2TB📊'), '香港 01');
      expect(baseNodeName('香港 01 12天⏳'), '香港 01');
      expect(baseNodeName('香港 01'), '香港 01');
      // 不是主控的写法（没有 📊）不动
      expect(baseNodeName('香港 01 75.9GB'), '香港 01 75.9GB');
    });

    test('主控真实格式：同一个 443 按 SNI 分流、订阅多了节点，按内容认回每一个', () {
      const old = '''
proxies:
  - {name: "香港 01 75.9GB📊 12天⏳", type: vless, server: hk.example.com, port: 443, uuid: u, servername: a.example.com}
  - {name: "香港 02 75.9GB📊 12天⏳", type: vless, server: hk.example.com, port: 443, uuid: u, servername: b.example.com}
  - {name: "日本 72.5%📊 20261028⏳", type: trojan, server: jp.example.com, port: 443, password: p}
  - {name: "美国 398.22GB📊 26Days⏳", type: ss, server: us.example.com, port: 8388, cipher: aes-128-gcm, password: p}
  - {name: "香港 01 75.9GB📊 12天⏳ (2)", type: vless, server: hk2.example.com, port: 443, uuid: v}
''';
      const updated = '''
proxies:
  - {name: 新节点, type: ss, server: new.example.com, port: 1, cipher: aes-128-gcm, password: p}
  - {name: "香港 01 75.8GB📊 11天⏳", type: vless, server: hk.example.com, port: 443, uuid: u, servername: a.example.com}
  - {name: "香港 02 75.8GB📊 11天⏳", type: vless, server: hk.example.com, port: 443, uuid: u, servername: b.example.com}
  - {name: "日本 71.0%📊 20261028⏳", type: trojan, server: jp.example.com, port: 443, password: p}
  - {name: "美国 397.10GB📊 25Days⏳", type: ss, server: us.example.com, port: 8388, cipher: aes-128-gcm, password: p}
  - {name: "香港 01 75.8GB📊 11天⏳ (2)", type: vless, server: hk2.example.com, port: 443, uuid: v}
''';
      expect(renamedNodes(old, updated), {
        '香港 01 75.9GB📊 12天⏳': '香港 01 75.8GB📊 11天⏳',
        '香港 02 75.9GB📊 12天⏳': '香港 02 75.8GB📊 11天⏳',
        '日本 72.5%📊 20261028⏳': '日本 71.0%📊 20261028⏳',
        '美国 398.22GB📊 26Days⏳': '美国 397.10GB📊 25Days⏳',
        '香港 01 75.9GB📊 12天⏳ (2)': '香港 01 75.8GB📊 11天⏳ (2)',
      });
    });

    test('同一个 443 的节点内容也变了（主控给全部节点加了字段）：按去掉尾缀的名字认', () {
      const old = '''
proxies:
  - {name: "香港 01 75.9GB📊 12天⏳", type: vless, server: hk.example.com, port: 443, uuid: u, servername: a.example.com}
  - {name: "香港 02 75.9GB📊 12天⏳", type: vless, server: hk.example.com, port: 443, uuid: u, servername: b.example.com}
''';
      const updated = '''
proxies:
  - {name: "香港 01 75.8GB📊 11天⏳", type: vless, server: hk.example.com, port: 443, uuid: u, servername: a.example.com, udp: true}
  - {name: "香港 02 75.8GB📊 11天⏳", type: vless, server: hk.example.com, port: 443, uuid: u, servername: b.example.com, udp: true}
''';
      expect(renamedNodes(old, updated), {
        '香港 01 75.9GB📊 12天⏳': '香港 01 75.8GB📊 11天⏳',
        '香港 02 75.9GB📊 12天⏳': '香港 02 75.8GB📊 11天⏳',
      });
    });

    test('同一个 443、内容完全一样的几个：整份只差名字时按位置认，名单一变就不认', () {
      const old = '''
proxies:
  - {name: "香港 75.9GB📊", type: vless, server: hk.example.com, port: 443, uuid: u}
  - {name: "香港 12.0GB📊", type: vless, server: hk.example.com, port: 443, uuid: u}
''';
      const renamedOnly = '''
proxies:
  - {name: "香港 75.8GB📊", type: vless, server: hk.example.com, port: 443, uuid: u}
  - {name: "香港 11.9GB📊", type: vless, server: hk.example.com, port: 443, uuid: u}
''';
      expect(renamedNodes(old, renamedOnly), {'香港 75.9GB📊': '香港 75.8GB📊', '香港 12.0GB📊': '香港 11.9GB📊'});
      const grown = '''
proxies:
  - {name: 新节点, type: ss, server: new.example.com, port: 1, cipher: aes-128-gcm, password: p}
  - {name: "香港 75.8GB📊", type: vless, server: hk.example.com, port: 443, uuid: u}
  - {name: "香港 11.9GB📊", type: vless, server: hk.example.com, port: 443, uuid: u}
''';
      expect(renamedNodes(old, grown), isEmpty);
      // 去掉尾缀后的名字分得清（重名的 (n) 留着）时照样认得出
      const numbered = '''
proxies:
  - {name: "香港 75.9GB📊", type: vless, server: hk.example.com, port: 443, uuid: u}
  - {name: "香港 75.9GB📊 (2)", type: vless, server: hk.example.com, port: 443, uuid: u}
''';
      const numberedGrown = '''
proxies:
  - {name: 新节点, type: ss, server: new.example.com, port: 1, cipher: aes-128-gcm, password: p}
  - {name: "香港 75.8GB📊", type: vless, server: hk.example.com, port: 443, uuid: u}
  - {name: "香港 75.8GB📊 (2)", type: vless, server: hk.example.com, port: 443, uuid: u}
''';
      expect(renamedNodes(numbered, numberedGrown), {
        '香港 75.9GB📊': '香港 75.8GB📊',
        '香港 75.9GB📊 (2)': '香港 75.8GB📊 (2)',
      });
    });

    test('增删节点错位：不按位置误迁', () {
      const old = '''
proxies:
  - {name: "香港 01 75.9GB📊", type: vless, server: hk.example.com, port: 443, uuid: u, servername: a.example.com}
  - {name: "香港 02 75.9GB📊", type: vless, server: hk.example.com, port: 443, uuid: u, servername: b.example.com}
''';
      // 去掉了 01、末尾加了 03：节点数没变，按位置对应的话 01 会被迁到 02 上
      const shifted = '''
proxies:
  - {name: "香港 02 75.8GB📊", type: vless, server: hk.example.com, port: 443, uuid: u, servername: b.example.com}
  - {name: "香港 03 75.8GB📊", type: vless, server: hk.example.com, port: 443, uuid: u, servername: c.example.com}
''';
      expect(renamedNodes(old, shifted), {'香港 02 75.9GB📊': '香港 02 75.8GB📊'});
    });

    test('dialer-proxy 指向改了名的节点：按位置比，不受被指向节点改名影响', () {
      const old = '''
proxies:
  - {name: "入口 75.9GB📊", type: ss, server: entry.example.com, port: 1, cipher: aes-128-gcm, password: p}
  - {name: "落地 75.9GB📊 12天⏳", type: trojan, server: land.example.com, port: 443, password: p, dialer-proxy: "入口 75.9GB📊"}
  - {name: "落地 12.0GB📊 3天⏳", type: trojan, server: land.example.com, port: 443, password: p, dialer-proxy: 中转}
''';
      const updated = '''
proxies:
  - {name: "入口 75.8GB📊", type: ss, server: entry.example.com, port: 1, cipher: aes-128-gcm, password: p}
  - {name: "落地 75.8GB📊 11天⏳", type: trojan, server: land.example.com, port: 443, password: p, dialer-proxy: "入口 75.8GB📊"}
  - {name: "落地 11.9GB📊 2天⏳", type: trojan, server: land.example.com, port: 443, password: p, dialer-proxy: 中转}
  - {name: 新节点, type: ss, server: new.example.com, port: 1, cipher: aes-128-gcm, password: p}
''';
      expect(renamedNodes(old, updated), {
        '入口 75.9GB📊': '入口 75.8GB📊',
        '落地 75.9GB📊 12天⏳': '落地 75.8GB📊 11天⏳',
        '落地 12.0GB📊 3天⏳': '落地 11.9GB📊 2天⏳',
      });
    });

    test('单射：两个旧名对到同一个新名时都不认（only 只筛结果，不放过冲突）', () {
      // 「日本」按内容像「香港 75.8」，「香港 75.9」按名字像它：分不清，宁可都不迁
      const old = '''
proxies:
  - {name: "日本 75.9GB📊", type: ss, server: jp.example.com, port: 1, cipher: aes-128-gcm, password: a}
  - {name: "香港 75.9GB📊", type: ss, server: jp.example.com, port: 1, cipher: aes-128-gcm, password: b}
''';
      const updated = '''
proxies:
  - {name: "香港 75.8GB📊", type: ss, server: jp.example.com, port: 1, cipher: aes-128-gcm, password: a}
  - {name: 其它, type: ss, server: jp.example.com, port: 1, cipher: aes-128-gcm, password: c}
''';
      expect(renamedNodes(old, updated), isEmpty);
      expect(renamedNodes(old, updated, only: {'香港 75.9GB📊'}), isEmpty);
    });
  });

  test('当前成员没变、自动组、新出现的组：都不动保存的选择', () {
    expect(
      syncSelectionsFromCore(
        previous: [
          _group('代理', '香港', ['香港', '东京']),
          _group('自动', '香港', ['香港', '东京'], type: GroupType.URLTest),
        ],
        current: [
          _group('代理', '香港', ['香港', '东京']),
          _group('自动', '东京', ['香港', '东京'], type: GroupType.URLTest),
          _group('新组', '东京', ['香港', '东京']),
        ],
        saved: {'代理': '香港'},
      ),
      isNull,
    );
  });
}
