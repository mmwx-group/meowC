// Windows 的系统代理例外在内核选路之前生效。只从用户明示的清单派生，
// 不跟踪代理组的当前选择，也不把域名解析成可能被其他服务共用的 IP。
import '../../enum/enum.dart';
import '../../models/models.dart';
import '../state/overrides.dart';
import 'mesh_config.dart';

// 只列下载服务。共享 CDN 按完整主机名匹配，避免影响商店、登录和社区。
const _steamDownloads = [
  '+.steamcontent.com',
  'steampipe.akamaized.net',
  'steampipe-kr.akamaized.net',
  'dl.steam.clngaa.com',
  'st.dl.bscstorage.net',
  'st.dl.eccdnx.com',
  'st.dl.pinyuncloud.com',
];

final _numeric = RegExp(r'^[0-9.]+$');

bool _active(MeowSettings settings, ClashConfig config) =>
    settings.directBypassKernel && config.mode != Mode.global;

List<String> _addresses(MeowSettings settings, ClashConfig config) {
  final dns = config.dns;
  return normalizeRouteExcludes(
    settings.bypassCidrs.map(normalizeCidr).nonNulls,
    protected: [dns.fakeIpRange, dns.effectiveFakeIpRangeV6(ipv6Enabled: true)],
  );
}

/// 启动和热更新共用。保持原订阅的排除项独立，关闭或切到全局时可立即恢复。
List<String> windowsTunExcludes(
  List<String> profile,
  MeowSettings settings,
  ClashConfig config,
) {
  if (!_active(settings, config) || !config.tun.enable) return profile;
  return [...profile, ..._addresses(settings, config)];
}

/// 仅合并运行时例外。原设置保留顺序和内容，新增项按 Windows 主机名忽略大小写去重。
List<String> windowsProxyBypass(
  List<String> manual,
  MeowSettings settings,
  ClashConfig config,
  List<String> meshRoutes,
) {
  if (!_active(settings, config)) return manual;
  final result = [...manual];
  final seen = manual.map((s) => s.trim().toLowerCase()).toSet();
  void add(String host) {
    if (seen.add(host)) result.add(host);
  }

  // 系统代理不识别任意 CIDR；只加能精确表示的 IPv4 单机地址。
  final mesh = meshRoutes.map(Ipv4Cidr.parse).nonNulls.toList();
  for (final route in _addresses(settings, config)) {
    if (!route.endsWith('/32') || route.contains(':')) continue;
    final ip = route.split('/').first;
    final address = parseIpv4(ip)!;
    if (!mesh.any((range) => range.contains(address))) add(ip);
  }

  // TUN 仍会接管域名解析后的连接，不能通过系统例外保证这类连接真正直连。
  if (config.tun.enable) return result;
  final protected = <String>{
    if (settings.mesh.enabled)
      settings.mesh.magicDns.isEmpty
          ? meshDefaultMagicDns
          : settings.mesh.magicDns.toLowerCase(),
    for (final key in settings.dnsHijack.keys)
      if (normalizeDomain(key) case final String d)
        d.replaceFirst(RegExp(r'^[+*]\.'), ''),
  };
  for (final raw in [
    ...settings.bypassDomains,
    if (settings.steamDownloadBypass) ..._steamDownloads,
  ]) {
    final domain = normalizeDomain(raw);
    if (domain == null) continue;
    final suffix = domain.startsWith('+.');
    final subdomains = suffix || domain.startsWith('*.');
    final host = subdomains ? domain.substring(2) : domain;
    // 跳过全匹配、内部通配、裸顶级域后缀和数字地址，避免扩大原规则范围。
    if (host.contains('*') || !host.contains('.') || _numeric.hasMatch(host)) {
      continue;
    }
    if (protected.any(
      (p) =>
          host == p ||
          host.endsWith('.$p') ||
          (subdomains && p.endsWith('.$host')),
    )) {
      continue;
    }
    if (suffix || !subdomains) add(host);
    if (subdomains) add('*.$host');
  }
  return result;
}
