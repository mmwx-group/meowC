import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../../state.dart';
import '../config/dialer_chains.dart';
import '../config/dialer_profiles.dart';
import 'status.dart';

Future<DialerCatalog> readDialerEditor() => loadDialerCatalog(
  globalState.config.profiles,
  globalState.getProfileConfig,
);

final dialerBadgesProvider = Provider.autoDispose<Map<String, String>>((ref) {
  final binding = ref.watch(
    currentProfileProvider.select((p) => p?.dialerOverrides),
  );
  final id = ref.watch(currentProfileIdProvider);
  if (id == null) return const {};
  final raw = ref.watch(currentRawConfigProvider);
  final badges = <String, String>{};
  for (final row in dialerRows(raw['proxies'])) {
    if (row['name'] case final String name) {
      final native = row['dialer-proxy'];
      if (native is String && native.isNotEmpty) badges[name] = native;
    }
  }
  final providerDefs = raw['proxy-providers'];
  final remoteProvider =
      binding?.values.any((key) {
        final front = parseDialer(key);
        return front != null && front.profile != id && front.provider != null;
      }) ??
      false;
  final catalog = remoteProvider
      ? ref.watch(_providerProfiles(null)).value
      : providerDefs is Map && providerDefs.isNotEmpty
      ? ref.watch(_providerProfiles(id)).value
      : null;
  final profile = catalog?.profiles[id];
  if (profile != null) {
    for (final r in profile.exits.where((r) => r.provider != null)) {
      final native = profile.entries[r]?['dialer-proxy'];
      if (native is String &&
          native.isNotEmpty &&
          profile.named[profile.display(r)] == r) {
        badges[profile.display(r)] = native;
      }
    }
  }
  if (binding != null && binding.isNotEmpty) {
    for (final entry in binding.entries) {
      final exit = parseDialer(entry.key);
      if (exit == null) continue;
      final title = profile?.display(exit) ?? exit.name;
      final front = parseDialer(entry.value);
      if (front == null) {
        badges.remove(title);
      } else {
        badges[title] =
            catalog?.profiles[front.profile]?.display(front) ?? front.name;
      }
    }
  }
  return badges;
});

final _providerProfiles = FutureProvider.autoDispose
    .family<DialerCatalog, String?>((ref, id) async {
      // Node selections change frequently. Only subscription and provider content invalidates names.
      ref.watch(
        profilesProvider.select(
          (ps) => Object.hashAll(
            ps
                .where((p) => id == null || id == p.id)
                .map(
                  (p) => Object.hash(p.id, p.lastUpdateDate, p.ageSecretKey),
                ),
          ),
        ),
      );
      ref.watch(
        providersProvider.select(
          (ps) =>
              Object.hashAll(ps.map((p) => Object.hash(p.name, p.updateAt))),
        ),
      );
      final profiles = globalState.config.profiles.where(
        (p) => id == null || id == p.id,
      );
      return loadDialerCatalog(profiles, globalState.getProfileConfig);
    });
