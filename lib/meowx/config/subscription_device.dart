import 'dart:convert';

const deviceKeyHeader = 'X-MeowX-Device-Key';
const devicePlatformHeader = 'X-MeowX-Device-Platform';

// 主控可以部署在反代前缀下。安装标识按源存储，请求和每一跳还须匹配已登录的路径前缀。
final _subscriptionPath = RegExp(
  r'/(?:x/[^/]+|api/(?:clash/subscribe|user/package-subscribe|subscribe))/?$',
);

String? _prefix(Uri uri) {
  final match = _subscriptionPath.firstMatch(uri.path);
  return match == null ? null : uri.path.substring(0, match.start);
}

bool isManualDeviceLink(Uri uri) =>
    uri.path
        .replaceFirst(RegExp(r'/+$'), '')
        .endsWith('/api/user/device-subscribe') ||
    uri.queryParametersAll.keys.any(
      (key) => key.toLowerCase() == 'device_token',
    );

/// 身份只属于登录过的主控源。外部订阅即使同名、带实时通道地址或形似主控路径也不可信。
String? subscriptionDeviceOrigin(String url, String? panel) {
  final raw = panel?.trim() ?? '';
  final base = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
  final target = Uri.tryParse(url);
  if (base == null ||
      !base.isScheme('https') ||
      base.host.isEmpty ||
      base.userInfo.isNotEmpty ||
      base.hasQuery ||
      base.hasFragment ||
      raw.contains('\\') ||
      target == null ||
      !target.isScheme('https') ||
      target.host.isEmpty ||
      target.userInfo.isNotEmpty ||
      target.hasFragment ||
      url.contains('\\') ||
      target.origin != base.origin ||
      _prefix(target) != base.path.replaceFirst(RegExp(r'/+$'), '')) {
    return null;
  }
  if (isManualDeviceLink(target)) return null;
  if (RegExp(r'%(?:2f|5c)', caseSensitive: false).hasMatch(target.path)) {
    return null;
  }
  return base.origin;
}

class SubscriptionDeviceException implements Exception {
  const SubscriptionDeviceException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 合并并发刷新。密钥从系统安全存储读取，订阅文件、偏好和运行日志中均不留副本。
class SubscriptionDevices {
  SubscriptionDevices(this.readOrCreate, this.platform);
  final Future<String> Function(String origin) readOrCreate;
  final String platform;
  final _pending = <String, Future<String>>{};

  Future<Map<String, String>?> headers(
    String url,
    String? panel,
    Map<String, String>? existing,
  ) async {
    final clean = existing == null ? null : Map<String, String>.of(existing);
    clean?.removeWhere((k, _) => isDeviceHeader(k));
    final target = Uri.tryParse(url);
    if (target != null &&
        isManualDeviceLink(target) &&
        (!target.isScheme('https') ||
            target.host.isEmpty ||
            target.userInfo.isNotEmpty ||
            target.hasFragment ||
            target.queryParametersAll.keys.any(
              (k) => k.toLowerCase() == 'token',
            ))) {
      throw const SubscriptionDeviceException(
        '设备专属订阅必须使用有效的 HTTPS 地址，不能混用完整订阅令牌。',
      );
    }
    final origin = subscriptionDeviceOrigin(url, panel);
    if (origin == null ||
        !const {'android', 'windows', 'linux'}.contains(platform)) {
      return clean;
    }
    try {
      final key = await (_pending[origin] ??=
          Future.sync(() => readOrCreate(origin)).whenComplete(() {
            _pending.remove(origin);
          }));
      if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(key) ||
          base64Url.encode(base64Url.decode('$key=')).replaceAll('=', '') !=
              key) {
        throw const FormatException();
      }
      return {...?clean, deviceKeyHeader: key, devicePlatformHeader: platform};
    } catch (_) {
      throw const SubscriptionDeviceException(
        '无法访问本机订阅设备凭据，请解锁系统密钥库后重试。已保留原配置。',
      );
    }
  }
}

bool isDeviceHeader(String key) => const {
  'x-meowx-device-key',
  'x-meowx-device-platform',
  'x-meowx-device-id',
}.contains(key.toLowerCase());

/// 避免自动跳转把安装凭据交给第三方或设备专属链接。
Uri deviceRedirect(Uri current, String? location) {
  final next =
      location == null || location.contains('\\') || isManualDeviceLink(current)
      ? null
      : Uri.tryParse(location);
  final prefix = _prefix(current);
  if (next != null && prefix != null) {
    final resolved = current.resolveUri(next);
    if (subscriptionDeviceOrigin(
          resolved.toString(),
          '${current.origin}$prefix',
        ) !=
        null) {
      return resolved;
    }
  }
  throw const SubscriptionDeviceException('主控订阅跳转地址不受信任，已保留原配置。');
}
