import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/meowx/state/node_identity.dart';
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

/// 订阅文件换内容（更新 / 导入 / 编辑）之后，保存的选择怎么跟着走。与 MeowX（Swift）`AppGroup.resolvedSelection` 同一套规则。
///
/// 选择记忆按订阅分开（Bettbox 本来就存在每个订阅档的 `Profile.selectedMap` 里）；记住的节点另存一份标识
/// （`Profile.selectedNodeIds`：节点名 → [nodeIdentities] 的标识），按组逐个看保存的名字：
/// - 还是新订阅里的节点 / 代理组：就是它（名字优先），节点的标识按新订阅补记；
/// - 名字不在了、而它的标识对得上新订阅里的某个节点：那个节点改名了（主控把流量 / 到期写在节点名里，天天变），
///   换成新名字；
/// - 其余（内置出站、来自 proxy-providers、没有标识、节点真下架了）：原样留着，不把第一个成员写成用户的选择——
///   节点回来了（哪怕又改了名）还认原来选的；内核那边只对组里有的名字生效（core/meow_select.go）。
///
/// 标识从**换内容之前**那份订阅里取：选择是在那份订阅下做的，名字在里面就按它算——升级前只记了名字的选择，
/// 第一次改名就认得回来。名字已不在旧订阅里时用之前存下的标识。
///
/// 两份 YAML 可能有几 MB，调用方应放到后台 isolate 里跑。解析失败时那一份按没有节点算（选择原样留着）。
({SelectedMap selectedMap, Map<String, String> nodeIds}) resolveSelections({
  required String previousYaml,
  required String updatedYaml,
  required SelectedMap saved,
  required Map<String, String> savedIds,
}) {
  final before = _SubscriptionNames.parse(previousYaml), after = _SubscriptionNames.parse(updatedYaml);
  // 新订阅里的标识 → 节点名（标识在一份订阅里唯一，见 nodeIdentities）
  final byIdentity = {for (final entry in after.identities.entries) entry.value: entry.key};
  final selectedMap = <String, String>{};
  final nodeIds = <String, String>{};
  saved.forEach((group, name) {
    selectedMap[group] = name;
    if (name.isEmpty) return;
    final current = after.identities[name];
    if (current != null) {
      nodeIds[name] = current;
      return;
    }
    if (after.groups.contains(name)) return;
    // 旧订阅里是代理组的，之前存的标识作废（那是更早选这个名字的节点时留下的）
    final known = before.identities[name] ?? (before.groups.contains(name) ? null : savedIds[name]);
    if (known == null) return;
    final renamed = byIdentity[known];
    if (renamed != null) {
      selectedMap[group] = renamed;
      nodeIds[renamed] = known;
    } else {
      nodeIds[name] = known;
    }
  });
  return (selectedMap: selectedMap, nodeIds: nodeIds);
}

/// 一份订阅里的节点标识与代理组名字
class _SubscriptionNames {
  const _SubscriptionNames(this.identities, this.groups);

  factory _SubscriptionNames.parse(String yaml) {
    final proxies = _section(yaml, 'proxies'), groups = _section(yaml, 'proxy-groups');
    return _SubscriptionNames(
      nodeIdentities([for (final proxy in proxies) if (proxy is Map) proxy]),
      {for (final group in groups) if (group is Map && group['name'] != null) group['name'].toString()},
    );
  }

  final Map<String, String> identities;
  final Set<String> groups;
}

/// 只取顶层的 `<key>:` 这一段来解析，不去解析整份配置（规则可能有几万行）。没有或解析不了时为空。
List<dynamic> _section(String yaml, String key) {
  final start = RegExp('^${RegExp.escape(key)}\\s*:', multiLine: true).firstMatch(yaml);
  if (start == null) return const [];
  // 下一个顶层键：行首不是空白、不是 `-`、不是注释
  final next = RegExp(r'^[^\s#-]', multiLine: true).firstMatch(yaml.substring(start.end));
  final text = next == null ? yaml.substring(start.start) : yaml.substring(start.start, start.end + next.start);
  try {
    final parsed = loadYaml(text);
    final list = parsed is Map ? parsed[key] : null;
    return list is List ? list : const [];
  } catch (_) {
    return const [];
  }
}
