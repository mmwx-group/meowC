import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 节点名 → 标识（组选择记忆认改了名的节点用它）。与 MeowX（Swift）`OutboundManager.nodeIdentities` 逐字一致。
///
/// 主控套餐订阅的节点名带流量 / 到期尾缀、天天变，按「类型|服务器|端口」认（端口范围写法照原样，如 `2090-2099`）。
/// 撞了的（几个节点共用一个入口：中转 / 套餐入口常见一个服务器端口下挂一串节点、只靠各自的 uuid / password / psk 区分）
/// 再带上凭据摘要 `|k<8 位十六进制>`：凭据 SHA-256 的前 4 字节。标识会落盘（`Profile.selectedNodeIds`），不放明文。
/// 凭据也一样（同端口靠 SNI 分流之类）才带名字 `|<节点名>`——这样的节点改名后认不回来。标识唯一的节点不带后缀。
///
/// [proxies] 是订阅 `proxies:` 里的条目（clash 的 proxy 映射），没有名字的跳过。
Map<String, String> nodeIdentities(Iterable<Map<dynamic, dynamic>> proxies) {
  final nodes = <(String, String, String?)>[]; // (名字, 类型|服务器|端口, 凭据摘要)
  for (final proxy in proxies) {
    final name = _text(proxy['name']);
    if (name == null) continue;
    nodes.add((name, _baseKey(proxy), _credentialDigest(proxy)));
  }
  final baseCounts = <String, int>{};
  for (final (_, base, _) in nodes) {
    baseCounts[base] = (baseCounts[base] ?? 0) + 1;
  }
  // 同名的取第一个（与 Swift 的 uniquingKeysWith 一致）
  final withCredential = <String, String>{};
  for (final (name, base, digest) in nodes) {
    if ((baseCounts[base] ?? 0) > 1 && digest != null) withCredential.putIfAbsent(name, () => '$base|k$digest');
  }
  final credentialCounts = <String, int>{};
  for (final key in withCredential.values) {
    credentialCounts[key] = (credentialCounts[key] ?? 0) + 1;
  }
  final identities = <String, String>{};
  for (final (name, base, _) in nodes) {
    final key = withCredential[name];
    if ((baseCounts[base] ?? 0) <= 1) {
      identities[name] = base;
    } else if (key != null && credentialCounts[key] == 1) {
      identities[name] = key;
    } else {
      identities[name] = '$base|$name';
    }
  }
  return identities;
}

/// 「类型|服务器|端口」：类型、服务器小写；有 `port-range` 时用它，否则 `port`（没写为 0）
String _baseKey(Map<dynamic, dynamic> proxy) {
  final type = (_text(proxy['type']) ?? '').toLowerCase();
  final server = (_text(proxy['server']) ?? '').toLowerCase();
  final range = _text(proxy['port-range']);
  final port = range ?? '${_port(proxy['port'])}';
  return '$type|$server|$port';
}

int _port(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString().trim() ?? '') ?? 0;
}

/// 凭据字段（各协议区分用户的那几个）依序用 U+001F 连起来的 SHA-256 前 4 字节；一个都没写时为 null。
/// 顺序与 Swift 相同：uuid、password、psk、id、username、private-key、pre-shared-key（旧写法 preshared-key）、auth-key。
String? _credentialDigest(Map<dynamic, dynamic> proxy) {
  final fields = [
    _text(proxy['uuid']),
    _text(proxy['password']),
    _text(proxy['psk']),
    _text(proxy['id']),
    _text(proxy['username']),
    _text(proxy['private-key']),
    _text(proxy['pre-shared-key']) ?? _text(proxy['preshared-key']),
    _text(proxy['auth-key']),
  ];
  if (!fields.any((field) => field != null && field.isNotEmpty)) return null;
  final joined = fields.map((field) => field ?? '').join('\u001F');
  final bytes = sha256.convert(utf8.encode(joined)).bytes.take(4);
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// 标量写成字符串（YAML 里没加引号的数字 / 布尔也算，Swift 那边的 YAML 解码同样把它们当字符串）；映射、列表不算
String? _text(Object? value) {
  if (value == null || value is Map || value is List) return null;
  return value.toString();
}
