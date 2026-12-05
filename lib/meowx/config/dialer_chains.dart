import 'dart:convert';

import 'package:crypto/crypto.dart';

typedef DialerMap = Map<String, dynamic>;
typedef DialerTarget = ({
  String profile,
  String name,
  bool group,
  String? provider,
});

const dialerOff = 'off';
const _builtins = {
  'DIRECT',
  'REJECT',
  'REJECT-DROP',
  'PASS',
  'PASS-RULE',
  'COMPATIBLE',
};

extension DialerKey on DialerTarget {
  String get key => jsonEncode([profile, name, group, provider]);
  String alias(String home) =>
      'MX-Dialer-${sha256.convert(utf8.encode(jsonEncode([home, key]))).toString().substring(0, 24)}';
}

DialerTarget? parseDialer(String? key) {
  if (key == null || key == dialerOff) return null;
  try {
    final data = jsonDecode(key);
    if (data case [
      String profile,
      String name,
      bool group,
      final String? provider,
    ]) {
      return (profile: profile, name: name, group: group, provider: provider);
    }
  } on FormatException {
    /* An unreadable binding must not select a different node. */
  }
  return null;
}

List<DialerMap> dialerRows(dynamic rows) => rows is List
    ? [for (final row in rows.whereType<Map>()) Map<String, dynamic>.from(row)]
    : [];
List<String> _names(dynamic values) =>
    values is List ? values.whereType<String>().toList() : [];
bool supportsDialerType(String? type) => !{
  'direct',
  'reject',
  'reject-drop',
  'pass',
  'dns',
  'tailscale',
  'unavailable',
}.contains(type?.toLowerCase());
bool canEditDialer(DialerMap row) =>
    !_builtins.contains(row['name']) &&
    supportsDialerType(row['type']?.toString());

class DialerIssue implements Exception {
  final String message;
  const DialerIssue(this.message);
  @override
  String toString() => message;
}

bool Function(String, dynamic) _memberFilter(DialerMap cfg) {
  List<RegExp> expressions(String key) => (cfg[key] as String? ?? '')
      .split(String.fromCharCode(96))
      .where((p) => p.isNotEmpty)
      .map((p) {
        final flags = RegExp(r'^\(\?([ims]+)\)').firstMatch(p);
        final mode = flags?.group(1) ?? '';
        return RegExp(
          p.substring(flags?.end ?? 0),
          caseSensitive: !mode.contains('i'),
          multiLine: mode.contains('m'),
          dotAll: mode.contains('s'),
        );
      })
      .toList();
  final include = expressions('filter'),
      exclude = expressions('exclude-filter');
  final types = (cfg['exclude-type'] as String? ?? '')
      .toLowerCase()
      .split('|')
      .map((s) => s.trim())
      .toSet();
  return (name, type) {
    final kind = type?.toString().toLowerCase();
    return (include.isEmpty || include.any((re) => re.hasMatch(name))) &&
        !exclude.any((re) => re.hasMatch(name)) &&
        !types.contains(kind) &&
        !(kind == 'ss' && types.contains('shadowsocks'));
  };
}

class DialerProfile {
  final String id, label;
  final Map<String, String> overrides, selected;
  final entries = <DialerTarget, DialerMap>{};
  final named = <String, DialerTarget>{};
  final byProvider = <String, List<DialerTarget>>{};
  final missing = <String>{};
  final bool rust;

  DialerProfile(
    this.id,
    this.label,
    DialerMap raw, {
    this.overrides = const {},
    this.selected = const {},
    Map<String, List<DialerMap>> providerMembers = const {},
    this.rust = false,
  }) {
    void addTop(DialerMap row, bool group) {
      final name = row['name'];
      if (name is! String || name.isEmpty) return;
      final ref = (
        profile: id,
        name: name,
        group: group,
        provider: null as String?,
      );
      entries[ref] = row;
      named[name] = ref;
    }

    for (final row in dialerRows(raw['proxies'])) {
      addTop(row, false);
    }
    for (final row in dialerRows(raw['proxy-groups'])) {
      addTop(row, true);
    }
    final providers = raw['proxy-providers'];
    if (providers is! Map) return;
    final keys = providers.keys.whereType<String>().toList()..sort();
    for (final key in keys) {
      final value = providers[key];
      if (value is! Map) continue;
      final members = byProvider[key] = [];
      for (final entry in providerMembers[key] ?? const <DialerMap>[]) {
        final original = entry['original'], row = entry['config'];
        if (original is! String || row is! Map || row['name'] is! String) {
          continue;
        }
        final name = row['name'] as String;
        var shown = name;
        for (
          var i = 1;
          rust && (named.containsKey(shown) || _builtins.contains(shown));
          i++
        ) {
          shown = '$name ($key)${i == 1 ? '' : ' $i'}';
        }
        final ref = (profile: id, name: original, group: false, provider: key);
        entries[ref] = {...Map<String, dynamic>.from(row), 'name': shown};
        named.putIfAbsent(shown, () => ref);
        members.add(ref);
      }
      if (members.isEmpty) missing.add(key);
    }
  }

  String display(DialerTarget ref) =>
      entries[ref]?['name'] as String? ?? ref.name;
  Iterable<DialerTarget> get exits =>
      entries.keys.where((r) => !r.group && canEditDialer(entries[r]!));
  DialerTarget member(String name) =>
      named[name] ?? (throw DialerIssue('「$label」缺少成员「$name」'));
  Iterable<DialerTarget> dynamicTop(DialerMap group) {
    final top = entries.keys
        .where((r) => !r.group && r.provider == null)
        .toList();
    if (!rust) top.sort((a, b) => a.name.compareTo(b.name));
    final accepts = _memberFilter(group);
    return top.where((r) => accepts(r.name, entries[r]!['type']));
  }

  // References retain their provider identity even if two providers use the same name.
  List<Object> members(DialerMap group) {
    final result = <Object>{};
    for (final name in _names(group['proxies'])) {
      result.add(_builtins.contains(name) ? name : member(name));
    }
    if (group['include-all'] == true || group['include-all-proxies'] == true) {
      result.addAll(dynamicTop(group));
    }
    final use =
        group['include-all'] == true || group['include-all-providers'] == true
        ? byProvider.keys
        : _names(group['use']);
    final accepts = _memberFilter(group);
    for (final provider in use) {
      if (!byProvider.containsKey(provider) || missing.contains(provider)) {
        throw DialerIssue('请先更新「$label」的节点集「$provider」');
      }
      for (final r in byProvider[provider]!) {
        if (accepts(display(r), entries[r]!['type'])) result.add(r);
      }
    }
    if (result.isEmpty) throw DialerIssue('「${group['name']}」没有可用成员');
    return result.toList();
  }
}

class DialerPreview {
  final String? via;
  final Map<DialerTarget, DialerMap> imported;
  const DialerPreview(this.via, this.imported);
}

class DialerCatalog {
  final Map<String, DialerProfile> profiles;
  DialerCatalog(Iterable<DialerProfile> profiles)
    : profiles = {for (final p in profiles) p.id: p};

  Set<DialerTarget> cyclicFronts(DialerTarget exit) {
    final parents = <DialerTarget, List<DialerTarget>>{};
    for (final p in profiles.values) {
      for (final entry in p.entries.entries) {
        final r = entry.key, row = entry.value;
        if (r.group) {
          try {
            for (final member in p.members(row).whereType<DialerTarget>()) {
              (parents[member] ??= []).add(r);
            }
            final fallback = p.named[row['empty-fallback']];
            if (fallback != null) (parents[fallback] ??= []).add(r);
          } on Exception {
            /* Incomplete groups report the reason in the editor. */
          }
        } else {
          final binding = p.overrides[r.key];
          final next = binding == null
              ? p.named[row['dialer-proxy']]
              : parseDialer(binding);
          if (next != null) (parents[next] ??= []).add(r);
        }
      }
    }
    final reached = {exit}, pending = [exit];
    while (pending.isNotEmpty) {
      for (final parent
          in parents[pending.removeLast()] ?? const <DialerTarget>[]) {
        if (reached.add(parent)) pending.add(parent);
      }
    }
    return reached;
  }

  DialerPreview preview(DialerTarget exit, String? choice) {
    final home = profiles[exit.profile];
    if (home == null || !home.entries.containsKey(exit)) {
      throw const DialerIssue('出口已移除，请返回节点列表');
    }
    final imported = <DialerTarget, DialerMap>{};
    final finished = <DialerTarget, String>{};
    final visiting = <DialerTarget>[];
    final hops = <DialerTarget, int>{};
    String? via;
    String visit(DialerTarget r) {
      if (finished[r] case final String name) return name;
      if (visiting.contains(r)) {
        throw DialerIssue(
          '形成循环：${[...visiting.skipWhile((v) => v != r), r].map((e) => e.name).join(' → ')}',
        );
      }
      if (visiting.length >= 64) throw const DialerIssue('链路嵌套过深');
      final source = profiles[r.profile];
      final row = source?.entries[r];
      if (source == null || row == null) {
        throw DialerIssue('找不到「${r.name}」，请更新来源订阅或重新选择');
      }
      final clone = r.profile != home.id || (r.provider != null && r != exit);
      final name = clone ? r.alias(home.id) : source.display(r);
      if (clone &&
          (home.named.containsKey(name) ||
              r.group && home.byProvider.containsKey(name))) {
        throw DialerIssue('「${r.name}」与目标订阅的内部名称冲突');
      }
      visiting.add(r);
      var depth = 0;
      String member(Object v) {
        if (v is String) return v;
        final child = v as DialerTarget, name = visit(child);
        final path = (hops[child] ?? 0) + (r.group ? 0 : 1);
        if (path > depth) depth = path;
        return name;
      }

      final out = {...row, 'name': name};
      if (r.group) {
        final members = source.members(row);
        final selected = source.selected[source.display(r)];
        if (clone && row['type'] == 'select' && selected != null) {
          final idx = members.indexWhere(
            (m) => m is String
                ? m == selected
                : source.display(m as DialerTarget) == selected,
          );
          if (idx > 0) members.insert(0, members.removeAt(idx));
        }
        final resolved = members.map(member).toList();
        if (clone) {
          for (final k in const [
            'use',
            'include-all',
            'include-all-proxies',
            'include-all-providers',
            'filter',
            'exclude-filter',
            'exclude-type',
          ]) {
            out.remove(k);
          }
          out['proxies'] = resolved;
          out['hidden'] = true;
        }
        final fallback = row['empty-fallback'];
        if (fallback is String &&
            fallback.isNotEmpty &&
            !_builtins.contains(fallback)) {
          out['empty-fallback'] = member(source.member(fallback));
        }
      } else {
        final binding = r == exit ? choice : source.overrides[r.key];
        String? target;
        final native = row['dialer-proxy'];
        if (binding == null && native is String && native.isNotEmpty) {
          target = _builtins.contains(native)
              ? native
              : member(source.member(native));
        } else if (binding != null && binding != dialerOff) {
          final next = parseDialer(binding);
          if (next == null) throw const DialerIssue('前置记录无法读取，请重新选择');
          target = member(next);
        }
        if (r != exit && r.profile != home.id && row['type'] == 'tailscale') {
          throw const DialerIssue('组网节点需要来源订阅的路由，无法跨订阅使用');
        }
        if (target != null && !supportsDialerType(row['type']?.toString())) {
          throw DialerIssue('「${r.name}」的协议不支持前置代理');
        }
        if (target == null) {
          out.remove('dialer-proxy');
        } else {
          out['dialer-proxy'] = target;
        }
        if (r == exit) via = target;
      }
      if (home.rust && depth > 16) {
        throw const DialerIssue('链路超过内核支持的 16 级前置代理');
      }
      hops[r] = depth;
      visiting.removeLast();
      if (clone) imported[r] = out;
      return finished[r] = name;
    }

    visit(exit);
    return DialerPreview(via, imported);
  }

  // Only the working runtime document is changed. A broken branch rejects its own traffic.
  Map<DialerTarget, String> apply(DialerMap raw, String id) {
    final home = profiles[id]!;
    final nodes = dialerRows(raw['proxies']),
        groups = dialerRows(raw['proxy-groups']);
    final top = {for (final n in nodes) n['name']: n};
    final imported = <DialerTarget, DialerMap>{},
        issues = <DialerTarget, String>{};
    final providerDefs = Map<String, dynamic>.from(
      raw['proxy-providers'] as Map? ?? {},
    );
    for (final e in home.overrides.entries) {
      final exit = parseDialer(e.key);
      if (exit == null || exit.profile != id || exit.group) continue;
      if (exit.provider == null && !top.containsKey(exit.name)) continue;
      String? via;
      try {
        final plan = preview(exit, e.value);
        imported.addAll(plan.imported);
        via = plan.via;
      } on DialerIssue catch (err) {
        via = 'REJECT';
        issues[exit] = err.message;
      } on FormatException {
        via = 'REJECT';
        issues[exit] = '来源订阅的过滤规则无法解析';
      }
      final provider = exit.provider;
      if (provider == null) {
        final row = top[exit.name]!;
        if (via == null) {
          row.remove('dialer-proxy');
        } else {
          row['dialer-proxy'] = via;
        }
      } else if (providerDefs[provider] case final Map original) {
        final cfg = Map<String, dynamic>.from(original);
        if (home.rust) {
          cfg['x-meowx-dialers'] = {
            ...?cfg['x-meowx-dialers'] as Map?,
            exit.name: via ?? '',
          };
        } else {
          final override = Map<String, dynamic>.from(
            cfg['override'] as Map? ?? {},
          );
          override['x-meowx-dialers'] = {
            ...?override['x-meowx-dialers'] as Map?,
            exit.name: via ?? '',
          };
          cfg['override'] = override;
        }
        providerDefs[provider] = cfg;
      }
    }
    if (imported.isNotEmpty) {
      for (final group in groups) {
        // Freeze only the implicit top-level membership before adding private aliases.
        if (group['include-all'] == true ||
            group['include-all-proxies'] == true) {
          group['proxies'] = {
            ..._names(group['proxies']),
            ...home.dynamicTop(group).map((r) => r.name),
          }.toList();
          if (group.remove('include-all') == true) {
            group['include-all-providers'] = true;
          }
          group.remove('include-all-proxies');
          if ((group['proxies'] as List).isEmpty &&
              (group['include-all-providers'] != true ||
                  home.byProvider.isEmpty) &&
              _names(group['use']).isEmpty) {
            group['proxies'] = [
              home.rust ? 'REJECT' : group['empty-fallback'] ?? 'COMPATIBLE',
            ];
          }
        }
      }
      if (!groups.any((g) => g['name'] == 'GLOBAL')) {
        groups.add({
          'name': 'GLOBAL',
          'type': 'select',
          'proxies': {
            if (home.rust && groups.isNotEmpty) groups.first['name'],
            'DIRECT',
            'REJECT',
            ...top.keys.whereType<String>(),
            ...groups.map((g) => g['name']),
          }.toList(),
          if (home.rust && home.byProvider.isNotEmpty)
            'include-all-providers': true,
        });
      }
      for (final e in imported.entries) {
        (e.key.group ? groups : nodes).add(e.value);
      }
    }
    raw['proxies'] = nodes;
    raw['proxy-groups'] = groups;
    if (providerDefs.isNotEmpty) raw['proxy-providers'] = providerDefs;
    return issues;
  }
}
