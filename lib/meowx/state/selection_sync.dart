import 'dart:convert';

import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/meowx/panel/node_match.dart';
import 'package:bett_box/models/models.dart';
import 'package:yaml/yaml.dart';

/// 内核报告的手选组当前成员与保存的选择对账：返回要保存的新映射，没有变化返回 null。
///
/// 手选组的「当前成员」变了，有两种来历：
/// - 用户换了选择（或别处替他换了）：写回保存的选择。
/// - 保存的那个节点这会儿不在这个组里了（订阅更新后改了名、被去掉），内核只能落到第一个成员上：
///   不写回。以前这里一律写回，原来的选择就被第一个成员永久盖掉，节点回来后也选不回去——
///   订阅每更新一次、节点名变一次，各组就都落回默认的那个节点。
SelectedMap? syncSelectionsFromCore({
  required List<Group> previous,
  required List<Group> current,
  required SelectedMap saved,
}) {
  SelectedMap? next;
  for (final group in current) {
    if (group.type != GroupType.Selector) continue;
    final before = previous.getGroup(group.name);
    if (before == null || before.now == group.now) continue;
    final remembered = saved[group.name];
    if (remembered == group.realNow) continue;
    final rememberedGone =
        remembered != null && remembered.isNotEmpty && !group.all.any((proxy) => proxy.name == remembered);
    if (rememberedGone) continue;
    (next ??= SelectedMap.from(saved))[group.name] = group.realNow;
  }
  return next;
}

/// 订阅更新前后，哪些节点只是改了名字：旧名 → 新名。
///
/// 主控开了「节点名称追加流量与有效期」时，节点名形如「香港 01 75.9GB📊 12天⏳」（外部订阅同步写成
/// 「 398.22GB📊 26Days⏳」，两段都可能缺，重名时再追加「 (2)」），用量每跨 0.1GB、每过一天名字就变；
/// 选择是按名字记的，不认回来的话每更新一次订阅，手选组就回到第一个成员。
///
/// 只看 [only] 里的旧名（保存的选择用到的节点；不给就看全部），而且只看新订阅里已经没有的旧名——
/// 旧名还在的一律不改。依次试下面几步，每一步都要求两边**唯一**：
/// 1. 整份只差名字：两边节点数相同、逐个位置的指纹都相同 → 按位置对应（同一个 443 靠 SNI 分流、
///    内容完全一样的几个节点也认得出）；
/// 2. 指纹在两边各只有一个 → 对应；
/// 3. （类型, 服务器, 端口）在两边各只有一个 → 对应（见 [NodeMatchKey]）；
/// 4. 同一（类型, 服务器, 端口）的几个节点里，去掉流量 / 有效期尾缀后的名字（[baseNodeName]）在两边
///    各只有一个 → 对应。
///
/// 还是不唯一就不认（宁可回到第一个成员，也不选成别的节点）；不单按顺序对应（增删节点会错位）。
/// 结果是单射：几个旧名对到同一个新名时全部丢掉——这一条按新订阅里没了的全部旧名查，[only] 只筛结果，
/// 所以一个旧名认不认得出与保存的选择里还有哪些节点无关。指纹 = 节点去掉 name、键排序后的 JSON，
/// dialer-proxy 指向本订阅里的节点时换成 `#下标`。解析失败返回空表。
/// 两份 YAML 可能有几 MB，调用方应放到后台 isolate 里跑。
Map<String, String> renamedNodes(String oldYaml, String newYaml, {Iterable<String>? only}) {
  final before = _SubscriptionNodes.parse(oldYaml), after = _SubscriptionNodes.parse(newYaml);
  if (before.nodes.isEmpty || after.nodes.isEmpty) return const {};
  // 要找新名字的旧节点（下标）：在旧订阅里名字唯一、新订阅里已经没有这个名字
  final pending = [
    for (var i = 0; i < before.nodes.length; i++)
      if (before.nameCount[before.nodes[i].name] == 1 && !after.nameCount.containsKey(before.nodes[i].name)) i,
  ];
  final wanted = only?.toSet();
  if (wanted != null && !pending.any((i) => wanted.contains(before.nodes[i].name))) return const {};
  final onlyNamesDiffer = _onlyNamesDiffer(before, after);
  final candidates = <String, String>{};
  for (final i in pending) {
    final j = onlyNamesDiffer ? i : _counterpart(before, after, i);
    if (j == null) continue;
    final newName = after.nodes[j].name;
    if (after.nameCount[newName] == 1) candidates[before.nodes[i].name] = newName;
  }
  // 单射：几个旧名对到同一个新名时分不清谁才是它，全部丢掉
  final claims = <String, int>{};
  for (final newName in candidates.values) {
    claims[newName] = (claims[newName] ?? 0) + 1;
  }
  return {
    for (final entry in candidates.entries)
      if (claims[entry.value] == 1 && (wanted == null || wanted.contains(entry.key))) entry.key: entry.value,
  };
}

/// 第 1 步：两边节点数相同、逐个位置的指纹都相同
bool _onlyNamesDiffer(_SubscriptionNodes before, _SubscriptionNodes after) {
  if (before.nodes.length != after.nodes.length) return false;
  for (var i = 0; i < before.nodes.length; i++) {
    if (before.nodes[i].fingerprint != after.nodes[i].fingerprint) return false;
  }
  return true;
}

/// 第 2–4 步：第 [i] 个旧节点在新订阅里是哪一个（下标），认不出返回 null
int? _counterpart(_SubscriptionNodes before, _SubscriptionNodes after, int i) {
  final node = before.nodes[i];
  final sameContent = _soleMatch(before.byFingerprint[node.fingerprint], after.byFingerprint[node.fingerprint]);
  if (sameContent != null) return sameContent;
  final key = node.key;
  if (key == null) return null;
  final base = (key, node.base);
  return _soleMatch(before.byKey[key], after.byKey[key]) ?? _soleMatch(before.byKeyAndBase[base], after.byKeyAndBase[base]);
}

/// 两边都恰好只有一个时，返回新订阅里那个节点的下标
int? _soleMatch(List<int>? before, List<int>? after) =>
    before != null && before.length == 1 && after != null && after.length == 1 ? after.single : null;

final _trafficSuffix = RegExp(r'\s+\d+(?:\.\d+)?(?:MB|GB|TB|%)📊');
final _expirySuffix = RegExp(r'\s+(?:\d+(?:天|Days)|\d{8})⏳');

/// 节点名去掉主控追加的流量（「 75.9GB📊」「 72.5%📊」）与有效期（「 12天⏳」「 26Days⏳」「 20261028⏳」）尾缀，
/// 重名时追加的「 (2)」留着：「香港 01 75.9GB📊 12天⏳ (2)」→「香港 01 (2)」。
String baseNodeName(String name) => name.replaceAll(_trafficSuffix, '').replaceAll(_expirySuffix, '');

class _Node {
  const _Node(this.name, this.fingerprint, this.key, this.base);

  final String name;
  final String fingerprint;
  final NodeMatchKey? key;
  final String base;
}

/// 一份订阅里的节点（`proxies:` 里带名字的条目，按出现顺序）与几张按下标的索引
class _SubscriptionNodes {
  _SubscriptionNodes(this.nodes) {
    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      nameCount[node.name] = (nameCount[node.name] ?? 0) + 1;
      byFingerprint.putIfAbsent(node.fingerprint, () => []).add(i);
      final key = node.key;
      if (key == null) continue;
      byKey.putIfAbsent(key, () => []).add(i);
      byKeyAndBase.putIfAbsent((key, node.base), () => []).add(i);
    }
  }

  factory _SubscriptionNodes.parse(String yaml) {
    Object? parsed;
    try {
      parsed = loadYaml(_proxiesSection(yaml));
    } catch (_) {
      return _SubscriptionNodes(const []);
    }
    final list = parsed is Map ? parsed['proxies'] : null;
    if (list is! List) return _SubscriptionNodes(const []);
    final named = <(String, Map<dynamic, dynamic>)>[];
    for (final node in list) {
      if (node is! Map) continue;
      final name = node['name'];
      if (name is String) named.add((name, node));
    }
    final position = <String, int>{};
    for (var i = 0; i < named.length; i++) {
      position.putIfAbsent(named[i].$1, () => i);
    }
    return _SubscriptionNodes([
      for (final (name, node) in named)
        _Node(name, _fingerprint(node, position), NodeMatchKey.ofProxy(node), baseNodeName(name)),
    ]);
  }

  final List<_Node> nodes;
  final nameCount = <String, int>{};
  final byFingerprint = <String, List<int>>{};
  final byKey = <NodeMatchKey, List<int>>{};
  final byKeyAndBase = <(NodeMatchKey, String), List<int>>{};
}

/// 节点去掉 name、键排序后的 JSON；dialer-proxy 指向本订阅里的节点时换成 `#下标`（被指向的节点改了名也不受影响）
String _fingerprint(Map<dynamic, dynamic> node, Map<String, int> position) {
  final fields = <String, Object?>{};
  for (final entry in node.entries) {
    final key = entry.key.toString();
    if (key == 'name') continue;
    final value = entry.value;
    final at = key == 'dialer-proxy' && value is String ? position[value] : null;
    fields[key] = at == null ? value : '#$at';
  }
  return jsonEncode(_canonical(fields));
}

/// 转成 JSON 能编码、键排好序的值（YAML 的键可能不是字符串，浮点可能是 .inf / .nan）
Object? _canonical(Object? value) {
  if (value is Map) {
    final fields = <String, Object?>{for (final entry in value.entries) entry.key.toString(): entry.value};
    final keys = fields.keys.toList()..sort();
    return <String, Object?>{for (final key in keys) key: _canonical(fields[key])};
  }
  if (value is List) return [for (final item in value) _canonical(item)];
  if (value is double) return value.isFinite ? value : value.toString();
  if (value == null || value is bool || value is num || value is String) return value;
  return value.toString();
}

/// 只取顶层的 `proxies:` 这一段来解析，不去解析整份配置（规则可能有几万行）。
String _proxiesSection(String yaml) {
  final start = RegExp(r'^proxies\s*:', multiLine: true).firstMatch(yaml);
  if (start == null) return '';
  // 下一个顶层键：行首不是空白、不是 `-`、不是注释
  final next = RegExp(r'^[^\s#-]', multiLine: true).firstMatch(yaml.substring(start.end));
  return next == null ? yaml.substring(start.start) : yaml.substring(start.start, start.end + next.start);
}

/// 把保存的选择里改了名的节点换成新名字；没有要换的返回 null
SelectedMap? remapSelections(SelectedMap saved, Map<String, String> renames) {
  if (renames.isEmpty) return null;
  SelectedMap? next;
  saved.forEach((group, node) {
    final renamed = renames[node];
    if (renamed != null) (next ??= SelectedMap.from(saved))[group] = renamed;
  });
  return next;
}
