import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bett_box/common/common.dart';
import 'package:bett_box/meowx/config/mesh_config.dart';
import 'package:bett_box/models/models.dart';

/// 当前配置里 `tun.route-exclude-address` 写的网段，生成运行配置（patchRawConfig）时记下；运行中更新 TUN 参数
/// （updateParams）也要带上，否则会被 App 自己那份清单盖掉。
final currentRouteExcludes = ValueNotifier<List<String>>(const []);

void captureRouteExcludes(List<String> excludes) {
  if (!listEquals(currentRouteExcludes.value, excludes)) currentRouteExcludes.value = excludes;
}

final routeExcludesProvider = Provider<List<String>>((ref) {
  void changed() => ref.invalidateSelf();
  currentRouteExcludes.addListener(changed);
  ref.onDispose(() => currentRouteExcludes.removeListener(changed));
  return currentRouteExcludes.value;
});

/// 把配置里写的排除网段并进 App「绕过私有网络」那份（安卓的 VPN 没有排除，从要进隧道的网段里减掉）。
Tun withRouteExcludes(Tun tun, List<String> excludes) {
  if (excludes.isEmpty) return tun;
  if (system.isAndroid) return tun.copyWith(routeAddress: subtractRoutes(tun.routeAddress, excludes));
  return tun.copyWith(routeExcludeAddress: {...tun.routeExcludeAddress, ...excludes}.toList());
}
