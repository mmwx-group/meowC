import 'dart:convert';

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

  group('订阅换内容后按节点标识认回原来选的', () {
    /// 订阅从 [before] 换成 [after] 后保存的选择；[ids] 是之前存下的标识
    ({SelectedMap selectedMap, Map<String, String> nodeIds}) resolve(
      String before,
      String after,
      SelectedMap saved, {
      Map<String, String> ids = const {},
    }) => resolveSelections(previousYaml: before, updatedYaml: after, saved: saved, savedIds: ids);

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
  - {name: 自动选择, type: url-test, proxies: [东京]}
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
- {name: 自动选择, type: url-test, proxies: [新节点]}
rules: [MATCH,代理]
''';

    test('改了名：按标识换成新名字、记忆跟着改；共用入口的按凭据分得清；没变的、代理组、空串不动', () {
      final result = resolve(before, after, {
        '代理': '香港 398.22GB📊 26Days⏳',
        '甲': '同机房 A',
        '乙': '同机房 B',
        '流媒体': '东京',
        '兜底': '自动选择',
        '直连': 'DIRECT',
        '自动': '',
      });
      expect(result.selectedMap, {
        '代理': '香港 397.10GB📊 25Days⏳',
        '甲': '同机房 甲',
        '乙': '同机房 乙',
        '流媒体': '东京',
        '兜底': '自动选择',
        '直连': 'DIRECT',
        '自动': '',
      });
      // 只记选中的节点，代理组 / 内置出站不记
      expect(result.nodeIds.keys.toSet(), {'香港 397.10GB📊 25Days⏳', '同机房 甲', '同机房 乙', '东京'});
      expect(result.nodeIds['香港 397.10GB📊 25Days⏳'], 'trojan|hk.example.com|443');
      expect(result.nodeIds['同机房 甲'], startsWith('vless|dup.example.com|443|k'));
      expect(result.nodeIds['东京'], 'ss|jp.example.com|8388');
    });

    test('名字优先：旧名在新订阅里还在（换给了别的节点）就是它，标识按新的记', () {
      const swapped = '''
proxies:
  - {name: 东京, type: trojan, server: hk.example.com, port: 443, password: p}
  - {name: "香港 398.22GB📊 26Days⏳", type: ss, server: jp.example.com, port: 8388, cipher: aes-128-gcm, password: p}
''';
      final result = resolve(before, swapped, {'代理': '东京'}, ids: {'东京': 'ss|jp.example.com|8388'});
      expect(result.selectedMap, {'代理': '东京'});
      expect(result.nodeIds, {'东京': 'trojan|hk.example.com|443'});
    });

    test('记住的节点下架：原样留着、不写成第一个成员，标识留着；回来（又改了名）时认回', () {
      final gone = resolve(before, after, {'代理': '要下线的'});
      expect(gone.selectedMap, {'代理': '要下线的'});
      expect(gone.nodeIds, {'要下线的': 'ss|gone.example.com|1'});
      // 下一次更新：旧订阅里已经没有它，用存下的标识
      const back = '''
proxies:
- {name: 新节点, type: trojan, server: new.example.com, port: 443, password: p}
- {name: "回来了 12天⏳", type: ss, server: gone.example.com, port: 1, cipher: aes-128-gcm, password: p}
''';
      final returned = resolve(after, back, gone.selectedMap, ids: gone.nodeIds);
      expect(returned.selectedMap, {'代理': '回来了 12天⏳'});
      expect(returned.nodeIds, {'回来了 12天⏳': 'ss|gone.example.com|1'});
      // 没回来的话再更新几次也一直留着
      final still = resolve(after, after.replaceAll('新节点', '另一个'), gone.selectedMap, ids: gone.nodeIds);
      expect(still.selectedMap, {'代理': '要下线的'});
      expect(still.nodeIds, gone.nodeIds);
    });

    test('旧数据只有名字没有标识：按换内容之前的订阅补记，第一次改名就认得回来', () {
      final result = resolve(before, after, {'代理': '香港 398.22GB📊 26Days⏳'});
      expect(result.selectedMap, {'代理': '香港 397.10GB📊 25Days⏳'});
      expect(result.nodeIds, {'香港 397.10GB📊 25Days⏳': 'trojan|hk.example.com|443'});
      // 名字没变的：补记上标识
      expect(resolve(before, after, {'代理': '东京'}).nodeIds, {'东京': 'ss|jp.example.com|8388'});
      // 名字已不在旧订阅里、也没存过标识：认不出，原样留着
      expect(resolve(before, after, {'代理': '早就没了'}).selectedMap, {'代理': '早就没了'});
    });

    test('之前存的标识属于一个后来成了代理组的名字：作废，不按它认', () {
      const groupNamed = '''
proxies:
  - {name: x, type: ss, server: a.example.com, port: 1, cipher: aes-128-gcm, password: p}
proxy-groups:
  - {name: 香港, type: select, proxies: [x]}
''';
      const renamed = '''
proxies:
  - {name: "香港 12天⏳", type: trojan, server: hk.example.com, port: 443, password: p}
''';
      final result = resolve(groupNamed, renamed, {'代理': '香港'}, ids: {'香港': 'trojan|hk.example.com|443'});
      expect(result.selectedMap, {'代理': '香港'});
      expect(result.nodeIds, isEmpty);
    });

    test('主控真实格式：同一个 443 靠 SNI 分流（凭据也相同）的不认、保持原样；其余按标识认回', () {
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
      final result = resolve(old, updated, {
        'a': '香港 01 75.9GB📊 12天⏳',
        'b': '香港 02 75.9GB📊 12天⏳',
        'c': '日本 72.5%📊 20261028⏳',
        'd': '美国 398.22GB📊 26Days⏳',
        'e': '香港 01 75.9GB📊 12天⏳ (2)',
      });
      expect(result.selectedMap, {
        'a': '香港 01 75.9GB📊 12天⏳',
        'b': '香港 02 75.9GB📊 12天⏳',
        'c': '日本 71.0%📊 20261028⏳',
        'd': '美国 397.10GB📊 25Days⏳',
        'e': '香港 01 75.8GB📊 11天⏳ (2)',
      });
    });

    test('同一个 443 靠凭据区分的几个：改名、增删、顺序变了都按凭据认回各自的', () {
      const old = '''
proxies:
  - {name: "香港 01 75.9GB📊", type: vless, server: hk.example.com, port: 443, uuid: u1, servername: a.example.com}
  - {name: "香港 02 75.9GB📊", type: vless, server: hk.example.com, port: 443, uuid: u2, servername: b.example.com}
''';
      // 去掉了 01、末尾加了 03、名字也变了
      const shifted = '''
proxies:
  - {name: "香港 02 75.8GB📊", type: vless, server: hk.example.com, port: 443, uuid: u2, servername: b.example.com}
  - {name: "香港 03 75.8GB📊", type: vless, server: hk.example.com, port: 443, uuid: u3, servername: c.example.com}
''';
      final result = resolve(old, shifted, {'a': '香港 01 75.9GB📊', 'b': '香港 02 75.9GB📊'});
      // 01 下架：不被迁到别的节点上
      expect(result.selectedMap, {'a': '香港 01 75.9GB📊', 'b': '香港 02 75.8GB📊'});
    });

    test('内容完全一样的几个（凭据也相同）：改了名不认，保持原样', () {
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
      final result = resolve(old, renamedOnly, {'代理': '香港 75.9GB📊'});
      expect(result.selectedMap, {'代理': '香港 75.9GB📊'});
      expect(result.nodeIds, {'香港 75.9GB📊': 'vless|hk.example.com|443|香港 75.9GB📊'});
    });

    test('解析不了的订阅：选择原样留着', () {
      expect(resolve(before, 'not: [yaml', {'代理': '东京'}).selectedMap, {'代理': '东京'});
      expect(resolve('rules: []', after, {'代理': '东京'}).selectedMap, {'代理': '东京'});
      expect(resolve(before, 'proxies: [', {'代理': '香港 398.22GB📊 26Days⏳'}).selectedMap, {
        '代理': '香港 398.22GB📊 26Days⏳',
      });
    });

    test('按订阅分开：两份订阅里同名的组各记各的，互不影响', () {
      final a = Profile.normal(label: 'a').copyWith(selectedMap: {'节点选择': '香港 398.22GB📊 26Days⏳'});
      final b = Profile.normal(label: 'b').copyWith(selectedMap: {'节点选择': '东京'});
      final ra = resolve(before, after, a.selectedMap, ids: a.selectedNodeIds);
      final rb = resolve(before, after, b.selectedMap, ids: b.selectedNodeIds);
      expect(ra.selectedMap, {'节点选择': '香港 397.10GB📊 25Days⏳'});
      expect(rb.selectedMap, {'节点选择': '东京'});
    });

    test('标识随订阅档落盘：编码往返不丢；旧数据没有这个键时为空', () {
      final profile = Profile.normal(label: 'a').copyWith(
        selectedMap: {'代理': '东京'},
        selectedNodeIds: {'东京': 'ss|jp.example.com|8388'},
      );
      final json = profile.toJson();
      expect(json['meow-selected-node-ids'], {'东京': 'ss|jp.example.com|8388'});
      expect(Profile.fromJson(jsonDecode(jsonEncode(json)) as Map<String, Object?>), profile);
      final legacy = Map<String, Object?>.from(jsonDecode(jsonEncode(json)) as Map)..remove('meow-selected-node-ids');
      expect(Profile.fromJson(legacy).selectedNodeIds, isEmpty);
      expect(Profile.fromJson(legacy).selectedMap, {'代理': '东京'});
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
