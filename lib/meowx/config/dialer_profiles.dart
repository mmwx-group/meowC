import 'dart:io';

import 'package:path/path.dart' as paths;
import '../../clash/clash.dart';

import '../../common/path.dart';
import '../../models/profile.dart';
import 'dialer_chains.dart';

const _rust = false;

Set<String> dialerSourceIds(Iterable<Profile> profiles, String destination) {
  final byId = {for (final p in profiles) p.id: p};
  final ids = {destination}, todo = [destination];
  while (todo.isNotEmpty) {
    for (final v
        in byId[todo.removeLast()]?.dialerOverrides.values ??
            const <String>[]) {
      final target = parseDialer(v);
      if (target != null && ids.add(target.profile)) todo.add(target.profile);
    }
  }
  return ids;
}

Future<List<DialerMap>> _readProvider(
  String? path,
  String name,
  DialerMap cfg,
) async {
  var canonical = '';
  if (path != null) {
    final root = await Directory(
      await appPath.homeDirPath,
    ).resolveSymbolicLinks();
    final file = File(paths.isAbsolute(path) ? path : paths.join(root, path));
    if (await file.exists()) {
      canonical = await file.resolveSymbolicLinks();
      if (!paths.isWithin(root, canonical)) return [];
    }
  }
  if (canonical.isEmpty && cfg['payload'] is! List) return [];
  final local = clashLibHandler;
  final dynamic result;
  if (local != null) {
    result = await local.readConfigPath(
      canonical,
      providerName: name,
      provider: cfg,
    );
  } else {
    final response = await clashCore.clashInterface.getConfig(
      canonical,
      providerName: name,
      provider: cfg,
    );
    result = response.data;
  }
  return result is Map ? dialerRows(result['members']) : [];
}

Future<DialerCatalog> loadDialerCatalog(
  Iterable<Profile> profiles,
  Future<DialerMap> Function(String) read, {
  String? destination,
  DialerMap? working,
}) async {
  final ids = destination == null
      ? null
      : dialerSourceIds(profiles, destination);
  final result = <DialerProfile>[];
  for (final p in profiles.where((p) => ids == null || ids.contains(p.id))) {
    DialerMap raw = {};
    try {
      raw = p.id == destination && working != null ? working : await read(p.id);
    } catch (_) {
      /* Keep the subscription visible. Missing dependencies reject at runtime. */
    }
    final cache = <String, List<DialerMap>>{};
    final providers = raw['proxy-providers'];
    if (providers is Map) {
      for (final entry in providers.entries) {
        final name = entry.key, value = entry.value;
        if (name is! String || value is! Map) continue;
        final cfg = Map<String, dynamic>.from(value);
        try {
          final path = cfg['type'] == 'http' && cfg['url'] is String
              ? await appPath.getProvidersFilePath(
                  p.id,
                  'proxies',
                  cfg['url'] as String,
                )
              : cfg['type'] == 'file'
              ? cfg['path'] as String?
              : null;
          cache[name] = await _readProvider(path, name, cfg);
        } catch (_) {
          cache[name] = [];
        }
      }
    }
    result.add(
      DialerProfile(
        p.id,
        p.label ?? '订阅',
        raw,
        overrides: p.dialerOverrides,
        selected: p.selectedMap,
        providerMembers: cache,
        rust: _rust,
      ),
    );
  }
  return DialerCatalog(result);
}
