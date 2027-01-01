import 'dart:async';
import 'dart:io';

import 'package:bett_box/common/common.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:bett_box/state.dart';
import 'package:collection/collection.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../config/mesh_config.dart';
import '../config/mesh_whitelist.dart';
import '../panel/account.dart';
import '../panel/client.dart';
import '../panel/mesh.dart';
import 'mesh_whitelist.dart';
import 'meow_settings.dart';
import 'status.dart';
import 'tailscale_status.dart';

export '../config/mesh_config.dart' show NetworkingMode, meshOutboundName, meshNarrowBypass, meshTunRoutes;
export '../panel/mesh.dart' show MeshDevice, MeshSite, MeshDeviceRelayFlag, MeshServer, meshAccessScopeText, meshDeviceLimitText;
export 'tailscale_status.dart' show TsStatus, TsPeer, meshShortName;

/// 喵窝的运行时数据（不落盘）。生成运行配置的 `patchRawConfig` 在 globalState 里跑、拿不到 Riverpod，经这里取。
///
/// - 入网 key：一次性、10 分钟过期，只在内存里；这台设备登记成功（状态文件里有了设备编号）就丢掉，
///   之后生成的配置不再带它（设备密钥已在状态目录里）。
/// - 本机 IPv4：判断站点网段和当前所在网络重叠（重叠的这次不接入，本地优先）。
/// 安卓的服务 isolate（磁贴 / 开机快速启动）里这些都是空的：不带 key、不判重叠，登记过的设备照常上线。
class MeshRuntime {
  /// 主控签的 key 10 分钟过期，留一分钟余量
  static const keyTtl = Duration(minutes: 9);

  String? _authKey;
  DateTime? _authKeyAt;

  String? get authKey {
    final at = _authKeyAt;
    if (_authKey == null || at == null || DateTime.now().difference(at) >= keyTtl) return null;
    return _authKey;
  }

  void setAuthKey(String? key) {
    _authKey = key;
    _authKeyAt = key == null ? null : DateTime.now();
  }

  List<String> localIPv4s = const [];

  /// 这个平台有没有「允许喵窝里的设备访问这台电脑」：只 Windows / Linux（安卓不显示也不生效）。
  /// 单测里一律当没有（CI 在 Linux 上跑，同 hasDesktopWindowControls 的做法），要测的用例自己改它
  bool acceptInboundSupported =
      (Platform.isWindows || Platform.isLinux) && !Platform.environment.containsKey('FLUTTER_TEST');

  /// 当前订阅（去掉之前）里的 Tailscale 组网节点名：「组网」页据此判断 Tailscale 那一项可不可选
  final subscriptionNodes = ValueNotifier<List<String>>(const []);

  /// 每生成一份带喵窝节点的运行配置（当前订阅）加一：内核的 tailscale 出站是懒启动的（第一次有连接才连控制服务器），
  /// MeshController 据此在配置生效后「叫醒」它一次，设备才会上线、别的设备才连得进来
  final epoch = ValueNotifier<int>(0);

  /// 当前订阅里经喵窝拨号的白名单节点名（`_mmwx-mesh`，应用配置时记下的）：节点格据此画「喵窝」小标
  final whitelistNodes = ValueNotifier<List<String>>(const []);

  /// [whitelistNodes] 各自的 server（喵窝地址）：小标的气泡按它在内核状态里找这台服务器
  Map<String, String> whitelistServers = const {};

  /// 当前订阅里有没有白名单节点（不管这次是经喵窝还是被拿掉）：on / off 变了而订阅不是本主控的（拉不到新版本）时，
  /// 据此决定要不要按新状态重新生成运行配置
  bool hasWhitelistNodes = false;

  MeshInjection? injection(MeowSettings meow) {
    final m = meow.mesh;
    if (!m.enabled || m.controlUrl.isEmpty) return null;
    return MeshInjection(
      controlUrl: m.controlUrl,
      hostname: meshEffectiveHostname(
        custom: m.customHostname,
        auto: m.hostname.isEmpty ? meshHostname('', fallback: _fallbackHostname) : m.hostname,
      ),
      magicDns: m.magicDns,
      sites: meshActiveSites(m.routes, localIPv4s),
      authKey: authKey,
      acceptInbound: meshAcceptInboundOn(m, supported: acceptInboundSupported),
    );
  }
}

String get _fallbackHostname => 'meowx-${_osName.toLowerCase()}';

/// 报给主控的系统名（设备列表里显示）
String get _osName => Platform.isAndroid
    ? 'Android'
    : Platform.isLinux
        ? 'Linux'
        : 'Windows';

final meshRuntime = MeshRuntime();

/// `patchRawConfig`（lib/state.dart）末尾调：按「组网」改写运行配置——去掉订阅里的组网节点（喵窝开着 / 选了关闭时）、
/// 注入喵窝节点与它的 priority-rules。返回改写后的订阅规则。[current] = 生成的是当前订阅（不是导出 / 预览别的档）。
List<dynamic> applyNetworkingToConfig(
  Map<String, dynamic> rawConfig,
  List<dynamic> rules,
  MeowSettings meow, {
  required bool current,
}) {
  final mesh = meshRuntime.injection(meow);
  final patch = applyMeowNetworking(rawConfig, rules, stripTailscale: stripsSubscriptionTailscale(meow), mesh: mesh);
  // 白名单节点（`_mmwx-mesh`）：喵窝开着（且这份配置里注入了「喵窝」出站）就经它拨号，否则拿掉
  final whitelist = applyMeshWhitelist(rawConfig, patch.rules, on: mesh != null && meshWhitelistOn(meow));
  if (current) {
    if (!listEquals(meshRuntime.subscriptionNodes.value, patch.subscriptionTailscaleNodes)) {
      meshRuntime.subscriptionNodes.value = patch.subscriptionTailscaleNodes;
    }
    meshRuntime.hasWhitelistNodes = whitelist.viaMesh.isNotEmpty || whitelist.removed.isNotEmpty;
    meshRuntime.whitelistServers = whitelist.viaMeshServers;
    if (!listEquals(meshRuntime.whitelistNodes.value, whitelist.viaMesh)) {
      meshRuntime.whitelistNodes.value = whitelist.viaMesh;
    }
    if (mesh != null) meshRuntime.epoch.value++;
  }
  if (patch.removed.isNotEmpty) commonPrint.log('组网：运行配置去掉了节点 ${patch.removed.join(', ')}');
  if (whitelist.removed.isNotEmpty) commonPrint.log('喵窝：没开喵窝，运行配置去掉了白名单节点 ${whitelist.removed.join(', ')}');
  if (whitelist.viaMesh.isNotEmpty) commonPrint.log('喵窝：${whitelist.viaMesh.length} 个白名单节点经喵窝拨号');
  return whitelist.rules;
}

/// 当前订阅里经喵窝拨号的白名单节点名（节点格的「喵窝」小标）。
final meshWhitelistNodesProvider = Provider<Set<String>>((ref) {
  void changed() => ref.invalidateSelf();
  meshRuntime.whitelistNodes.addListener(changed);
  ref.onDispose(() => meshRuntime.whitelistNodes.removeListener(changed));
  return meshRuntime.whitelistNodes.value.toSet();
});

/// B2 的 on（拉本主控订阅带 `X-MeowX-Mesh: on`、白名单节点经喵窝拨号）：登录着、在喵窝名单里、喵窝开着、开关开着。
final meshWhitelistOnProvider = Provider<bool>((ref) => ref.watch(meowSettingProvider.select(meshWhitelistOn)));

/// 「白名单节点经喵窝连线」开关显不显示：只给喵窝名单里的账号（没登录 / not_admin 不显示）。
final meshWhitelistSwitchVisibleProvider = Provider<bool>(
  (ref) => ref.watch(meowSettingProvider.select((s) => s.account.token.isNotEmpty && meshListedAccount(s.mesh.panelReason))),
);

/// 「允许喵窝里的设备访问这台电脑」开关显不显示：只 Windows / Linux。
final meshAcceptInboundSupportedProvider = Provider<bool>((ref) => meshRuntime.acceptInboundSupported);

/// 当前订阅里的 Tailscale 组网节点名（应用配置时记下的）。
final subscriptionTailscaleNodesProvider = Provider<List<String>>((ref) {
  void changed() => ref.invalidateSelf();
  meshRuntime.subscriptionNodes.addListener(changed);
  ref.onDispose(() => meshRuntime.subscriptionNodes.removeListener(changed));
  return meshRuntime.subscriptionNodes.value;
});

/// 本机当前的 IPv4（判断站点网段重叠用，MeshController 在网络变化时更新）。
final meshLocalIPv4sProvider = StateProvider<List<String>>((ref) => const []);

/// 喵窝开着时要进 TUN 的网段（设备地址段 + 这次接入的站点网段）：Bettbox 的 updateParams 据此调整 TUN 路由
/// （安卓「绕过私有网络」时补进路由、桌面从排除的私网段里挖掉），站点网段才进得了隧道。
final meshTunRoutesProvider = Provider<List<String>>(
  (ref) => meshTunRoutes(ref.watch(meowSettingProvider.select((s) => s.mesh)), ref.watch(meshLocalIPv4sProvider)),
);

/// 按喵窝网段调整 TUN 路由（Bettbox 的 updateParams 用；生成运行配置时 applyMeowNetworking 对 tun 段做同样的事）。
Tun meshAdjustTun(Tun tun, List<String> meshRoutes) {
  if (meshRoutes.isEmpty) return tun;
  final r = meshAdjustRoutes(tun.routeAddress, tun.routeExcludeAddress, meshRoutes);
  return tun.copyWith(routeAddress: r.routeAddress, routeExcludeAddress: r.routeExclude);
}

/// 现在「组网」选的是哪个。
final networkingModeProvider = Provider<NetworkingMode>((ref) {
  final s = ref.watch(meowSettingProvider.select((s) => (s.mesh.enabled, s.tailscaleNodes)));
  final has = ref.watch(subscriptionTailscaleNodesProvider).isNotEmpty;
  if (s.$1) return NetworkingMode.mesh;
  if (has && s.$2) return NetworkingMode.tailscale;
  return NetworkingMode.off;
});

enum MeshAvailability {
  /// 还没问过主控（没登录 / 刚启动）
  unknown,
  available,
  notAdmin,

  /// 主控没开喵窝 / 还在启动（带主控给的说明）
  unavailable,
}

MeshAvailability meshAvailabilityOf(String? reason) => switch (reason) {
  null => MeshAvailability.unknown,
  '' => MeshAvailability.available,
  'not_admin' => MeshAvailability.notAdmin,
  _ => MeshAvailability.unavailable,
};

/// 主控不可用原因码 → 给人看的话（主控给了说明就用它）。
String meshReasonText(String reason, String message) {
  if (message.isNotEmpty) return message;
  return switch (reason) {
    'disabled' => '主控没有开启喵窝',
    'starting' => '主控的喵窝正在启动',
    'not_admin' => '喵窝没有对这个账号开放，请联系管理员',
    _ => '主控暂不可用（$reason）',
  };
}

/// 喵窝此刻在哪一步（首页卡片 / 「组网」页的状态行）。
enum MeshPhase {
  off,

  /// 开着、但代理没在跑：连上之后入网
  idle,

  /// 正在向主控申请入网 key
  enrolling,

  /// 拿到 key、等这台设备在控制服务器上登记
  joining,

  /// 登记过了、主控还没看到它在线
  connecting,
  connected,
  failed,

  /// 问不到主控：不知道本机在不在线
  unreachable,
}

// 主控站点只接受 /16 到 /30 的私网。拒绝设备 IP、默认路由及未认领的公网段。
String? _siteRoute(String raw) {
  final cidr = Ipv4Cidr.parse(raw);
  if (cidr == null || cidr.prefix < 16 || cidr.prefix > 30) return null;
  const ranges = [Ipv4Cidr(0x0a000000, 8), Ipv4Cidr(0xac100000, 12), Ipv4Cidr(0xc0a80000, 16)];
  return ranges.any((r) => r.covers(cidr)) ? cidr.toString() : null;
}

class MeshState {
  const MeshState({
    this.availability = MeshAvailability.unknown,
    this.message = '',
    this.magicDns = '',
    this.devices = const [],
    this.sites = const [],
    this.joinedAdmin = '',
    this.deviceRelay,
    this.sharedDevices = const [],
    this.accessScope = '',
    this.deviceLimit,
    this.servers = const [],
    this.devicesComplete = false,
    this.devicesAt,
    this.stateNodeId,
    this.stateNodeIdAt,
    this.busy = false,
    this.enrolling = false,
    this.error,
    this.panelError,
    this.engine,
  });

  final MeshAvailability availability;

  /// 不可用时主控的说明
  final String message;

  /// 主控 `mesh/status` 回的 MagicDNS 后缀（喵窝没开时也有：「设备名」的预览用）
  final String magicDns;
  final List<MeshDevice> devices;
  final List<MeshSite> sites;

  /// 加入了哪位管理员的喵窝（主控 `mesh/status` 的 joined_admin；空 = 独立喵窝 / 老主控）
  final String joinedAdmin;

  /// 主控的设备中继开关（`mesh/status` 的 device_relay）：null = 老主控 / 还没问到，不报路径、不显示任何中继界面；
  /// enabled 为 false 时只报 / 显示路径，不显示中继开关与标签
  final MeshDeviceRelayFlag? deviceRelay;

  /// 中继相关界面（标签、设置页）要不要显示
  bool get deviceRelayEnabled => deviceRelay?.enabled == true;

  /// 同网络里别人的设备（主控 `mesh/devices` 的 shared_devices）：只读显示，不算进「我的设备」与在线台数
  final List<MeshDevice> sharedDevices;

  /// 仅共享设备的已批准网段。sites 权限的路由器没有设备 IP，也可以接入。
  Map<String, MeshDevice> get sharedRoutes {
    if (accessScope != 'sites' && accessScope != 'full') return const {};
    return {
      for (final d in sharedDevices)
        for (final raw in d.routes)
          ?_siteRoute(raw): d,
    };
  }

  /// 注册应答只有自己的站点，不能用它覆盖已经从设备列表取得的共享网段。
  List<String> siteRoutes({List<MeshSite>? own}) {
    final routes = {
      for (final site in own ?? sites)
        ?_siteRoute(site.advertised),
      ...sharedRoutes.keys,
    };
    return routes.toList()..sort();
  }

  /// 访问范围（主控 `mesh/status` 的 access_scope：servers / sites / full；旧主控没有 = 空，不显示）
  final String accessScope;

  /// 设备上限（0 = 不限；旧主控没有 = null，不显示）
  final int? deviceLimit;

  /// （预留）可经喵窝连接的服务器（status 的 servers；没有 = 空，不显示）
  final List<MeshServer> servers;

  /// 设备列表是主控完整给出的（Headscale 出错时主控只回一部分，不能据此判断「这台设备被删了」）
  final bool devicesComplete;
  final DateTime? devicesAt;

  /// 状态目录里这台设备在控制服务器上的编号（= 主控设备 ID）；没登记过为 null
  final int? stateNodeId;

  /// [stateNodeId] 变成现在这个值的时刻
  final DateTime? stateNodeIdAt;
  final bool busy;
  final bool enrolling;

  /// 最近一次出错（打开 / 入网 / 退出）
  final String? error;

  /// 问主控失败（主控重启、App 自己的请求按订阅规则走到了连不上主控的节点上）：这时不知道本机在不在线，
  /// 不当成喵窝失败（喵窝本身多半照常通）
  final String? panelError;

  /// 内核里喵窝节点的状态（本机状态 / 地址、各对端直连还是中继）；拿不到（代理没在跑、旧内核）为 null，
  /// 这时退回主控设备列表判断
  final TsStatus? engine;

  /// 本机这台（状态文件里的编号，拿不到时用上次记下的）
  MeshDevice? selfDevice(int? fallbackId) {
    final id = stateNodeId ?? fallbackId;
    if (id == null) return null;
    for (final d in devices) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// 除本机外在线的「我的设备」数（同网络里别人的设备 [sharedDevices] 不算）；主控设备列表还没拿到时退回内核里的在线对端数
  int onlineOthers(int? fallbackId) {
    final self = selfDevice(fallbackId);
    if (devices.isEmpty && engine != null) return engine!.peers.where((p) => p.online).length;
    return devices.where((d) => d.online && d.id != self?.id).length;
  }

  /// 本机在喵窝里的地址：内核说的优先，拿不到用主控设备列表里本机那一条
  String selfAddress(int? fallbackId) {
    final fromEngine = engine?.self?.addresses.where((a) => !a.contains(':')).firstOrNull;
    return fromEngine ?? selfDevice(fallbackId)?.ipv4 ?? '';
  }

  /// 主控设备列表里这台在内核看来走直连还是中继（本机、拿不到内核状态、对端不在 netmap 里时为 null）
  TsPeer? pathOf(MeshDevice device) => engine?.peerFor(id: device.id, ip: device.ipv4);

  /// 状态文件里的设备在主控里已经没有了（被删了）：要重新入网。要设备列表是在看到这个编号 5 秒以后、完整拿到的才算，
  /// 免得刚登记、列表还是旧的时候误判（误判会让主控删掉刚登记的设备）
  bool get stateNodeDeleted {
    final id = stateNodeId, at = devicesAt, since = stateNodeIdAt;
    if (id == null || at == null || since == null || !devicesComplete) return false;
    if (at.difference(since) < const Duration(seconds: 5)) return false;
    return !devices.any((d) => d.id == id);
  }

  MeshState copyWith({
    MeshAvailability? availability,
    String? message,
    String? magicDns,
    List<MeshDevice>? devices,
    List<MeshSite>? sites,
    String? joinedAdmin,
    MeshDeviceRelayFlag? deviceRelay,
    bool clearDeviceRelay = false,
    List<MeshDevice>? sharedDevices,
    String? accessScope,
    int? deviceLimit,
    bool clearDeviceLimit = false,
    List<MeshServer>? servers,
    bool? devicesComplete,
    DateTime? devicesAt,
    int? stateNodeId,
    bool clearStateNodeId = false,
    DateTime? stateNodeIdAt,
    bool? busy,
    bool? enrolling,
    String? error,
    bool clearError = false,
    String? panelError,
    bool clearPanelError = false,
    TsStatus? engine,
    bool clearEngine = false,
  }) => MeshState(
    availability: availability ?? this.availability,
    message: message ?? this.message,
    magicDns: magicDns ?? this.magicDns,
    devices: devices ?? this.devices,
    sites: sites ?? this.sites,
    joinedAdmin: joinedAdmin ?? this.joinedAdmin,
    deviceRelay: clearDeviceRelay ? null : (deviceRelay ?? this.deviceRelay),
    sharedDevices: sharedDevices ?? this.sharedDevices,
    accessScope: accessScope ?? this.accessScope,
    deviceLimit: clearDeviceLimit ? null : (deviceLimit ?? this.deviceLimit),
    servers: servers ?? this.servers,
    devicesComplete: devicesComplete ?? this.devicesComplete,
    devicesAt: devicesAt ?? this.devicesAt,
    stateNodeId: clearStateNodeId ? null : (stateNodeId ?? this.stateNodeId),
    stateNodeIdAt: clearStateNodeId ? null : (stateNodeIdAt ?? this.stateNodeIdAt),
    busy: busy ?? this.busy,
    enrolling: enrolling ?? this.enrolling,
    error: clearError ? null : (error ?? this.error),
    panelError: clearPanelError ? null : (panelError ?? this.panelError),
    engine: clearEngine ? null : (engine ?? this.engine),
  );
}

/// 喵窝的阶段：只看开关、代理在不在跑与主控 / 状态文件的情况。
MeshPhase meshPhase({required bool enabled, required bool running, required MeshState state, int? fallbackId}) {
  if (!enabled) return MeshPhase.off;
  if (!running) return MeshPhase.idle;
  if (state.enrolling) return MeshPhase.enrolling;
  // 内核的真实状态优先；拿不到时退回主控设备列表与状态文件
  final engine = state.engine;
  if (engine != null) {
    if (engine.running) return MeshPhase.connected;
    if (state.error != null) return MeshPhase.failed;
    if (engine.needsLogin) return MeshPhase.joining;
    return MeshPhase.connecting;
  }
  final self = state.selfDevice(fallbackId);
  if (self != null && self.online) return MeshPhase.connected;
  if (state.error != null) return MeshPhase.failed;
  if (state.panelError != null && state.stateNodeId != null) return MeshPhase.unreachable;
  if (state.stateNodeId == null) return MeshPhase.joining;
  return MeshPhase.connecting;
}

/// 一行状态（首页卡片、「我的」里「组网」行的行尾）。
String meshPhaseText(MeshPhase phase, MeshState state, {int? fallbackId}) => switch (phase) {
  MeshPhase.off => state.availability == MeshAvailability.unavailable
      ? (state.message.isEmpty ? '主控没有开启喵窝' : state.message)
      : '关闭',
  MeshPhase.idle => '已打开 · 连接后入网',
  MeshPhase.enrolling => '正在向主控申请入网…',
  MeshPhase.joining => '正在入网…',
  MeshPhase.connecting => '连接中…',
  MeshPhase.connected => switch (state.onlineOthers(fallbackId)) {
    0 => '已连接',
    final n => '已连接 · $n 台在线',
  },
  MeshPhase.failed => '失败：${state.error}',
  MeshPhase.unreachable => '已入网 · 问不到主控，状态未知',
};

/// 喵窝（Design/meshnet.md §8）：问主控能不能用（只给管理员）、开关、入网、设备与站点、退出。
///
/// - 开关 = `MeowSettings.mesh`（控制地址 + MagicDNS 后缀 + 站点网段，不含密钥），生成运行配置时注入「喵窝」节点；
///   开 / 关、站点网段变了都要重新应用配置（代理在跑时）。
/// - 入网 key：这台设备还没登记（状态目录里没有设备编号）或在主控被删了时，经加密通道现签一把一次性 key，
///   放进下一份运行配置；登记成功就丢。登记过的设备重连只靠状态目录里的设备密钥。
/// - 内核的 tailscale 出站懒启动：每份带喵窝的配置生效后叫醒它一次（问一次它的状态，内核会先启动它），设备才上线。
/// - 状态：「已连接」与各设备直连 / 中继看内核的真实状态（核心 meowTailscaleStatus）；拿不到时（旧内核）退回主控设备列表
///   里本机在不在线，本机编号从 tsnet 的状态文件读。只在页面 / 首页卡片看得见、App 在前台时问（[tick]），不在后台定时联网。
class MeshController extends Notifier<MeshState> {
  /// 配置生效、旧节点被回收（内核按 GC 关掉过期的出站）之后再叫醒，免得新旧两个节点同时拿着同一份设备密钥上线
  static const _wakeDelay = Duration(seconds: 5);

  DateTime? _lastEnrollAt;
  DateTime? _statusAt;
  DateTime? _statusTriedAt;
  DateTime? _devicesTriedAt;
  Future<void>? _refreshing;
  Timer? _wakeTimer;
  Timer? _fastTimer;
  DateTime? _fastUntil;
  Timer? _localDebounce;
  Timer? _vpnRestart;
  Timer? _refetchTimer;
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  /// 主控回 429 / 503 之后到这个时刻之前不自动问主控（[tick] / 自动入网）；连续失败次数决定退避多久（[meshBackoff]）
  DateTime? _backoffUntil;
  int _backoffFailures = 0;

  bool get _inBackoff => _backoffUntil != null && DateTime.now().isBefore(_backoffUntil!);

  MeowMesh get _mesh => ref.read(meowSettingProvider).mesh;
  bool get _running => ref.read(isRunningProvider);
  String get _token => ref.read(meowSettingProvider).account.token;

  void _updateMesh(MeowMesh Function(MeowMesh m) f) {
    final notifier = ref.read(meowSettingProvider.notifier);
    final before = ref.read(meowSettingProvider);
    final after = f(before.mesh);
    if (after != before.mesh) notifier.updateState((s) => s.copyWith(mesh: after));
  }

  @override
  MeshState build() {
    final m = ref.read(meowSettingProvider).mesh;
    ref.listen<bool>(isRunningProvider, (prev, next) {
      if (next && prev != true) {
        unawaited(_refreshLocal());
        _scheduleWake();
      }
    });
    ref.listen<String>(meowSettingProvider.select((s) => s.account.token), (prev, next) {
      if (next.isNotEmpty && next != prev && ref.read(initProvider)) unawaited(refresh());
    });
    ref.listen<bool>(initProvider, (prev, next) {
      if (next && prev != true && _token.isNotEmpty) unawaited(refresh());
    });
    ref.listen<bool>(meowSettingProvider.select((s) => s.mesh.enabled), (_, on) => _syncWatchers(on));
    // 安卓 VPN 的路由只在建立时定一次：喵窝要进隧道的网段变了（开 / 关、站点网段变了、换网后接入的站点变了），
    // 只重新应用配置不够，要重连 VPN（同 MeowX 开关喵窝时重连）。以前先连上再开喵窝，「绕过私有网络」排除的
    // 10.0.0.0/8 这类站点网段一直没进路由，站点里的设备（如 10.10.1.1）打不开
    ref.listen<List<String>>(meshTunRoutesProvider, (prev, next) {
      if (prev == null || listEquals(prev, next) || !Platform.isAndroid) return;
      _restartVpnLater(next);
    });
    // 白名单节点经喵窝连线（B2）：on / off 变了（开关喵窝、切组网、拨开关、登录态变了）就重拉当前在用的本主控订阅，
    // 让主控按新状态给喵窝版 / 公网版节点
    ref.listen<bool>(meshWhitelistOnProvider, (prev, next) {
      if (prev == null || prev == next) return;
      _refetchLater(next);
    });
    meshRuntime.epoch.addListener(_scheduleWake);
    ref.onDispose(() {
      meshRuntime.epoch.removeListener(_scheduleWake);
      _refetchTimer?.cancel();
      _wakeTimer?.cancel();
      _fastTimer?.cancel();
      _localDebounce?.cancel();
      _vpnRestart?.cancel();
      unawaited(_connSub?.cancel());
    });
    Future.microtask(() => _syncWatchers(_mesh.enabled));
    return MeshState(availability: meshAvailabilityOf(m.panelReason), message: m.panelMessage);
  }

  // ---------------------------------------------------------------------------------------------------------------
  // 主控

  /// 问主控能不能用，能用就顺带拉设备与站点（开着时把控制地址 / 站点网段写回设置）。并发调用合成一次。
  Future<void> refresh() => _demo ? Future.value() : (_refreshing ??= _refresh().whenComplete(() => _refreshing = null));

  /// 截图示例（只 debug，见 mesh_demo.dart）：之后不再问主控
  bool _demo = false;

  void showDemo(MeshState demo) {
    _demo = true;
    state = demo;
  }

  Future<void> _refresh() async {
    _statusTriedAt = DateTime.now();
    final token = _token;
    final client = ref.read(panelClientProvider);
    if (token.isEmpty || client == null) {
      state = state.copyWith(availability: MeshAvailability.unknown);
      return;
    }
    final MeshPanelStatus status;
    try {
      status = await client.meshStatus(token);
    } catch (e) {
      commonPrint.log('喵窝：问主控失败 $e');
      if (!_currentPanel(client, token)) return;
      final text = await _onApiError(e, client, token, recheck: false);
      state = state.copyWith(panelError: text);
      return;
    }
    if (!_currentPanel(client, token)) return;
    _apiOk();
    if (!_applyStatus(status)) return;
    final before = _mesh;
    _updateMesh(
      (m) => m.copyWith(
        panelReason: '',
        panelMessage: '',
        controlUrl: m.enabled && status.controlUrl.isNotEmpty ? status.controlUrl : m.controlUrl,
        magicDns: m.enabled ? status.magicDns : m.magicDns,
      ),
    );
    final changed = before.enabled && (_mesh.controlUrl != before.controlUrl || _mesh.magicDns != before.magicDns);
    await _refreshDevices(client, token, reapplyIfChanged: changed);
  }

  /// 把 status 的回答写进状态。不可用（不在名单 / 主控关了 / 启动中）时清掉设备、站点与共享设备，返回 false。
  bool _applyStatus(MeshPanelStatus status) {
    _statusAt = DateTime.now();
    final accessChanged = status.accessScope != state.accessScope || status.joinedAdmin != state.joinedAdmin;
    final revoke = accessChanged && (_lastStatus != null || status.accessScope == 'servers');
    _lastStatus = status;
    if (revoke || !status.available) {
      _deviceRequest++;
      state = state.copyWith(sharedDevices: const []);
      final remaining = status.available ? state.siteRoutes() : const <String>[];
      if (status.reason != 'starting' && !listEquals(remaining, _mesh.routes)) {
        _updateMesh((m) => m.copyWith(routes: remaining));
        if (_mesh.enabled) _reapplyLater('喵窝访问范围变化');
      }
    }
    state = state.copyWith(
      clearPanelError: true,
      accessScope: status.accessScope,
      deviceLimit: status.deviceLimit,
      clearDeviceLimit: status.deviceLimit == null,
      servers: status.servers,
    );
    if (!status.available) {
      state = state.copyWith(
        availability: meshAvailabilityOf(status.reason),
        message: meshReasonText(status.reason, status.message),
        devices: const [],
        sites: const [],
        joinedAdmin: '',
        clearDeviceRelay: true,
        sharedDevices: const [],
        servers: const [],
        devicesComplete: false,
      );
      _updateMesh((m) => m.copyWith(panelReason: status.reason, panelMessage: status.message));
      return false;
    }
    state = state.copyWith(
      availability: MeshAvailability.available,
      message: '',
      magicDns: status.magicDns,
      joinedAdmin: status.joinedAdmin,
      deviceRelay: status.deviceRelay,
      clearDeviceRelay: status.deviceRelay == null,
    );
    return true;
  }

  /// 主控回过一次正常应答：退避清零
  void _apiOk() {
    _backoffUntil = null;
    _backoffFailures = 0;
  }

  /// 喵窝管理接口出错之后的处理（规格 A4），返回给人看的话：
  /// 401 走登录续期；403 / 409 重查 status（[recheck] = 出错的不是 status 本身）；429 / 503 退避；
  /// 502 只提示、保留本机设备身份与现有状态。
  Future<String> _onApiError(Object e, PanelClient client, String token, {bool recheck = true}) async {
    switch (meshErrorAction(e)) {
      case MeshErrorAction.relogin:
        if (_token == token) ref.read(accountActionsProvider).sessionExpired();
      case MeshErrorAction.recheck || MeshErrorAction.conflict:
        if (recheck) await _recheckStatus(client, token);
      case MeshErrorAction.backoff:
        _backoffFailures++;
        final wait = meshBackoff(_backoffFailures);
        _backoffUntil = DateTime.now().add(wait);
        commonPrint.log('喵窝：主控忙（${(e as MeshApiException).status}），${wait.inSeconds} 秒后再试');
      case MeshErrorAction.unreachable || MeshErrorAction.other:
        break;
    }
    return meshErrorText(e, reason: _lastStatus?.reason, deviceLimit: state.deviceLimit);
  }

  /// 只重查 status（403 / 409 之后：多半已被移出名单或主控关了喵窝），不再拉设备，免得 403 一直重查
  Future<void> _recheckStatus(PanelClient client, String token) async {
    try {
      final status = await client.meshStatus(token);
      if (!_currentPanel(client, token)) return;
      _apiOk();
      _applyStatus(status);
      if (status.available) _updateMesh((m) => m.copyWith(panelReason: '', panelMessage: ''));
    } catch (e) {
      commonPrint.log('喵窝：重查主控状态失败 $e');
    }
  }

  MeshPanelStatus? _lastStatus;
  int _deviceRequest = 0;

  bool _currentPanel(PanelClient client, String token) => _token == token && ref.read(panelClientProvider) == client;

  Future<void> _refreshDevices(PanelClient client, String token, {bool reapplyIfChanged = false}) async {
    final request = ++_deviceRequest;
    _devicesTriedAt = DateTime.now();
    final MeshDeviceList list;
    try {
      list = await client.meshDevices(token);
    } catch (e) {
      commonPrint.log('喵窝：拉设备列表失败 $e');
      if (request != _deviceRequest || !_currentPanel(client, token)) return;
      final text = await _onApiError(e, client, token);
      state = state.copyWith(panelError: text);
      return;
    }
    if (request != _deviceRequest || !_currentPanel(client, token)) return;
    _apiOk();
    // 共享设备按本次应答整份替换：管理员收紧访问范围后，旧条目要消失
    state = state.copyWith(
      clearPanelError: true,
      devices: list.devices,
      sites: list.sites,
      sharedDevices: list.sharedDevices,
      devicesComplete: list.complete,
      devicesAt: DateTime.now(),
    );
    var changed = reapplyIfChanged;
    if (_mesh.enabled && list.complete) {
      final routes = state.siteRoutes();
      if (!listEquals(routes, _mesh.routes)) {
        _updateMesh((m) => m.copyWith(routes: routes));
        changed = true;
      }
    }
    final self = state.selfDevice(null);
    if (self != null && self.id != _mesh.nodeId) _updateMesh((m) => m.copyWith(nodeId: self.id));
    if (changed && _mesh.enabled) _reapplyLater('控制地址 / 站点网段有变化');
  }

  /// 页面 / 首页卡片看得见时定期调：读状态文件；离上次问主控超过 [devicesEvery] 就再问一次；该入网就入网。
  /// App 在后台时不问主控。
  Future<void> tick({Duration devicesEvery = const Duration(seconds: 30)}) async {
    if (_demo) return;
    await _readStateFile();
    await _pollEngine();
    final foreground = WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (!foreground || _token.isEmpty || _inBackoff) return;
    final now = DateTime.now();
    final at = state.devicesAt;
    final statusStale = _statusAt == null || now.difference(_statusAt!) > const Duration(minutes: 5);
    // 问失败了（主控重启、网络切换中）隔 10 秒再问，别跟着页面 / 加速的节拍每秒打主控
    bool cooled(DateTime? tried) => tried == null || now.difference(tried) >= const Duration(seconds: 10);
    if (statusStale || state.availability != MeshAvailability.available) {
      if (cooled(_statusTriedAt)) await refresh();
    } else if ((at == null || now.difference(at) >= devicesEvery) && cooled(_devicesTriedAt)) {
      final client = ref.read(panelClientProvider);
      if (client != null) await _refreshDevices(client, _token);
    }
    await _maybeEnroll();
  }

  // ---------------------------------------------------------------------------------------------------------------
  // 开关

  /// 打开 / 关掉。开：主控得说可用；这台设备没登记过（或在主控被删了）就先要一把入网 key，再写设置。
  /// 关：删设置（设备留在主控里，再打开直接上线）。[apply] = 代理在跑时重新应用配置（「组网」切换时调用方自己统一应用一次）。
  /// 返回是否已经是想要的状态。
  Future<bool> setEnabled(bool on, {bool apply = true}) async {
    if (state.busy) return false;
    if (on == _mesh.enabled) return true;
    state = state.copyWith(busy: true, clearError: true);
    try {
      if (on) {
        await refresh();
        if (state.availability != MeshAvailability.available) {
          state = state.copyWith(error: state.availability == MeshAvailability.unavailable ? state.message : (state.error ?? '主控没有开放喵窝'));
          return false;
        }
        final status = _lastStatus;
        await _readStateFile();
        // 喵窝关着、节点不在跑，状态文件不会正好在这时更新：设备列表完整、里面没有它就是被删了
        final stale = state.stateNodeId != null && state.devicesComplete && !state.devices.any((d) => d.id == state.stateNodeId);
        final previous = stale ? state.stateNodeId : _mesh.nodeId;
        if (stale) {
          // 设备在主控里已经删了（退出过喵窝 / 管理员删的）：状态目录里的设备密钥没用了，清掉重新入网（喵窝关着，节点早已不在）
          await _deleteStateDir();
          state = state.copyWith(clearStateNodeId: true);
        }
        final hostname = await _joinHostname();
        if (state.stateNodeId == null && meshRuntime.authKey == null) {
          final ok = await _enroll(hostname: hostname, previous: previous, force: true);
          if (!ok) return false;
        }
        _updateMesh(
          (m) => m.copyWith(
            enabled: true,
            hostname: hostname,
            controlUrl: (status?.controlUrl ?? '').isNotEmpty ? status!.controlUrl : m.controlUrl,
            magicDns: status?.magicDns ?? m.magicDns,
            routes: state.siteRoutes(),
          ),
        );
        if (_mesh.controlUrl.isEmpty) {
          _updateMesh((m) => m.copyWith(enabled: false));
          state = state.copyWith(error: '主控没有给出控制地址');
          return false;
        }
        commonPrint.log('喵窝：打开（${state.sites.length} 个站点）');
        unawaited(_refreshLocal());
      } else {
        _updateMesh((m) => m.copyWith(enabled: false));
        meshRuntime.setAuthKey(null);
        commonPrint.log('喵窝：关闭');
      }
      if (apply) await _apply();
      return true;
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  /// 切换「组网」：先把两边的开关写好，代理在跑时只重新应用一次配置。切到喵窝失败（主控不可用、入网失败）时原样不动。
  Future<bool> setMode(NetworkingMode mode) async {
    final meow = ref.read(meowSettingProvider);
    if (mode == ref.read(networkingModeProvider)) return true;
    final previousTs = meow.tailscaleNodes;
    void setTs(bool on) => ref.read(meowSettingProvider.notifier).updateState((s) => s.copyWith(tailscaleNodes: on));
    switch (mode) {
      case NetworkingMode.mesh:
        setTs(false);
        if (!await setEnabled(true, apply: false)) {
          setTs(previousTs);
          return false;
        }
      case NetworkingMode.tailscale:
        if (_mesh.enabled && !await setEnabled(false, apply: false)) return false;
        setTs(true);
      case NetworkingMode.off:
        if (_mesh.enabled && !await setEnabled(false, apply: false)) return false;
        setTs(false);
    }
    commonPrint.log('组网切到 ${mode.name}');
    await _apply();
    return true;
  }

  /// 退出喵窝：从主控删掉这台设备，再关掉开关（下次打开是新设备，重新入网）。
  Future<void> leave() async {
    if (state.busy) return;
    final id = state.stateNodeId ?? _mesh.nodeId ?? state.selfDevice(null)?.id;
    final client = ref.read(panelClientProvider);
    if (id != null && client != null && _token.isNotEmpty) {
      state = state.copyWith(busy: true, clearError: true);
      try {
        await client.meshDeleteDevice(_token, id);
        commonPrint.log('喵窝：已从主控删除这台设备（$id）');
      } catch (e) {
        // 设备已经不在了照样往下走；别的错（连不上主控）停在这里，让用户重试
        final gone = (e is MeshApiException && e.status == 404) || _message(e).contains('不存在');
        if (!gone) {
          final text = await _onApiError(e, client, _token);
          state = state.copyWith(busy: false, error: text);
          return;
        }
      }
      state = state.copyWith(busy: false);
    }
    _updateMesh((m) => m.copyWith(nodeId: null));
    // 喵窝开着时由「组网」统一切到关闭（订阅组网节点也保持关），只重新应用一次
    await setMode(NetworkingMode.off);
    await refresh();
  }

  /// 退出登录：喵窝跟着账号走，关掉（设备留在主控里，换回这个账号再打开直接上线）。
  void accountLoggedOut() {
    meshRuntime.setAuthKey(null);
    final wasOn = _mesh.enabled;
    state = const MeshState();
    _statusAt = null;
    _lastStatus = null;
    _deviceRequest++;
    _updateMesh((m) => m.copyWith(enabled: false, routes: const [], panelReason: null, panelMessage: ''));
    if (wasOn) _reapplyLater('退出登录，关掉喵窝');
  }

  // ---------------------------------------------------------------------------------------------------------------
  // 设备名

  /// 改设备名：规范化后为空返回错误文字、不保存；留空 = 恢复自动名。没开喵窝也能先设好（下次入网用它）。
  /// 喵窝开着时重新应用配置：内核按新配置重建喵窝节点（旧的随即回收），新节点启动时把新名字作为 Hostname
  /// 报给控制服务器——Headscale 只要这台设备的名字不是管理员在主控里手动改的，就跟着改（撞名自动加 -1、-2），
  /// 不用调主控的改名接口。返回 null = 保存好了（或没变）。
  Future<String?> setCustomHostname(String input) async {
    final parsed = parseMeshCustomHostname(input);
    if (parsed.error != null) return parsed.error;
    final before = _mesh;
    if (parsed.name == before.customHostname) return null;
    final effective = meshEffectiveHostname(custom: parsed.name, auto: await deviceHostname());
    // 开着时 hostname（生成运行配置用的）跟着改；关着时等下次打开 / 入网再定
    _updateMesh((m) => m.copyWith(customHostname: parsed.name, hostname: before.enabled ? effective : m.hostname));
    commonPrint.log('喵窝：设备名改为 $effective${parsed.name.isEmpty ? '（自动）' : ''}');
    if (before.enabled && effective != before.hostname) await _apply();
    return null;
  }

  // ---------------------------------------------------------------------------------------------------------------
  // 允许喵窝里的设备访问这台电脑

  /// 拨「允许喵窝里的设备访问这台电脑」（只 Windows / Linux 有这个开关）。没开喵窝也能先设好；
  /// 喵窝开着时重新应用配置：内核按新配置重建喵窝节点（带 / 不带 `accept-inbound`），同改设备名。
  Future<void> setAcceptInbound(bool on) async {
    final before = _mesh;
    if (on == before.acceptInbound) return;
    _updateMesh((m) => m.copyWith(acceptInbound: on));
    commonPrint.log('喵窝：${on ? '允许' : '不再允许'}别的设备访问这台电脑');
    if (before.enabled && meshRuntime.acceptInboundSupported) await _apply();
  }

  /// 入网 / 打开时用的设备名：自定义的优先，没有就用自动名
  Future<String> _joinHostname() async =>
      meshEffectiveHostname(custom: _mesh.customHostname, auto: await deviceHostname());

  // ---------------------------------------------------------------------------------------------------------------
  // 入网与叫醒

  /// 开着、代理在跑、这台设备还没登记（或在主控被删了）、手上也没有 key：要一把，并重新应用配置
  Future<void> _maybeEnroll() async {
    if (!_mesh.enabled || _mesh.controlUrl.isEmpty || !_running || state.busy || _inBackoff) return;
    if (meshRuntime.authKey != null) return;
    final int? previous;
    final since = _needsLoginSince;
    if (state.engine != null) {
      // 内核说要登录（没登记过、在主控被删了）且持续了 5 秒（刚启动时可能一闪而过）：要 key
      if (since == null || DateTime.now().difference(since) < const Duration(seconds: 5)) return;
      previous = state.stateNodeId ?? _mesh.nodeId;
    } else {
      // 拿不到内核状态（旧内核）：按状态文件与主控设备列表判断
      final deleted = state.stateNodeDeleted;
      if (state.stateNodeId != null && !deleted) return;
      previous = deleted ? state.stateNodeId : _mesh.nodeId;
    }
    final ok = await _enroll(hostname: await _joinHostname(), previous: previous);
    if (ok) await _apply();
  }

  /// 问一次内核里喵窝节点的状态（节点喵窝小标的气泡打开时）
  Future<void> pollEngine() => _demo ? Future.value() : _pollEngine();

  /// 内核从什么时候起一直说要登录（[_maybeEnroll] 用）
  DateTime? _needsLoginSince;

  /// 问内核里喵窝节点的状态（本机状态 / 地址、各对端直连还是中继）。没启动的会先启动——配置生效后也拿它叫醒节点。
  /// 喵窝关着、代理没在跑时不问（清掉旧的）。
  Future<void> _pollEngine({Duration timeout = const Duration(seconds: 5)}) async {
    if (!_mesh.enabled || !_running) {
      if (state.engine != null) state = state.copyWith(clearEngine: true);
      _needsLoginSince = null;
      return;
    }
    final r = await fetchTailscaleStatus(meshOutboundName, timeout: timeout);
    final st = r.status;
    if (st == null) {
      // 旧内核 / 配置里还没有喵窝节点：退回主控设备列表判断
      if (state.engine != null) state = state.copyWith(clearEngine: true);
      if (r.error != null) commonPrint.log('喵窝：取内核状态失败 ${r.error}');
      return;
    }
    if (st.needsLogin) {
      _needsLoginSince ??= DateTime.now();
    } else {
      _needsLoginSince = null;
    }
    state = state.copyWith(engine: st, clearError: st.running && state.error != null);
    final id = st.self?.id;
    if (st.running) {
      // 登记成功：key 用过了，之后的配置不再带它
      if (meshRuntime.authKey != null) {
        meshRuntime.setAuthKey(null);
        commonPrint.log('喵窝：这台设备已上线（${id ?? '-'}）');
      }
      if (id != null && id != _mesh.nodeId) _updateMesh((m) => m.copyWith(nodeId: id));
    }
  }

  /// 向主控要一把一次性入网 key（自动的 30 秒内最多一次，用户点的 10 秒；主控那边每个账号每分钟限 5 次）
  Future<bool> _enroll({required String hostname, int? previous, bool force = false}) async {
    if (state.enrolling) return false;
    final last = _lastEnrollAt;
    if (last != null && DateTime.now().difference(last) < Duration(seconds: force ? 10 : 30)) return false;
    final client = ref.read(panelClientProvider);
    final token = _token;
    if (client == null || token.isEmpty) return false;
    _lastEnrollAt = DateTime.now();
    state = state.copyWith(enrolling: true, clearError: true);
    try {
      final r = await client.meshEnroll(
        token,
        hostname: hostname,
        os: _osName,
        version: _appVersion,
        previousNodeId: previous,
      );
      if (!_currentPanel(client, token) || _lastStatus?.available != true) return false;
      meshRuntime.setAuthKey(r.authKey);
      _updateMesh(
        (m) => m.copyWith(
          hostname: hostname,
          controlUrl: r.controlUrl.isNotEmpty ? r.controlUrl : m.controlUrl,
          magicDns: r.magicDns.isNotEmpty ? r.magicDns : m.magicDns,
          routes: r.sites.isEmpty ? m.routes : state.siteRoutes(own: r.sites),
        ),
      );
      if (r.sites.isNotEmpty) state = state.copyWith(sites: r.sites);
      commonPrint.log('喵窝：已申请入网 key');
      _startFast();
      return true;
    } catch (e) {
      commonPrint.log('喵窝：申请入网失败 $e');
      final text = await _onApiError(e, client, token);
      state = state.copyWith(error: text);
      return false;
    } finally {
      state = state.copyWith(enrolling: false);
    }
  }

  /// 重新应用配置。代理没在跑时也要应用：Bettbox 点连接时只在订阅档改过时才重新生成配置，
  /// 不应用的话下次连接用的还是打开喵窝之前的那份（没有喵窝节点）
  Future<void> _apply() async {
    try {
      await globalState.appController.applyProfile(silence: true);
    } catch (e) {
      commonPrint.log('喵窝：重新应用配置失败 $e');
    }
    if (_running) _startFast();
  }

  /// 安卓：隧道网段变了时重连 VPN（合并成一次；没在跑、没开 VPN 时不动，下次连接自然带上新路由）
  void _restartVpnLater(List<String> routes) {
    _vpnRestart?.cancel();
    _vpnRestart = Timer(const Duration(seconds: 2), () {
      if (!ref.read(isRunningProvider) || !ref.read(vpnSettingProvider).enable) return;
      commonPrint.log('喵窝：隧道网段变了（${routes.isEmpty ? '无' : routes.join(', ')}），重连 VPN');
      unawaited(
        globalState.appController.restartCore().catchError((Object e) {
          commonPrint.log('喵窝：重连 VPN 失败 $e');
        }),
      );
    });
  }

  /// 设置变了、要重新生成配置（合并成一次；App 还没初始化完时不动，初始化时自己会生成）
  void _reapplyLater(String why) {
    if (!ref.read(initProvider)) return;
    commonPrint.log('喵窝：$why，重新应用配置');
    globalState.appController.applyProfileDebounce(silence: true);
  }

  /// 白名单节点经喵窝连线的 on / off 变了：合并成一次（切组网时几项设置会连着改），重拉当前在用的本主控订阅
  void _refetchLater(bool on) {
    _refetchTimer?.cancel();
    _refetchTimer = Timer(const Duration(seconds: 2), () => unawaited(_refetchPanelSubscription(on)));
  }

  Future<void> _refetchPanelSubscription(bool on) async {
    if (!ref.read(initProvider)) return;
    final id = ref.read(currentProfileIdProvider);
    final profile = ref.read(profilesProvider).firstWhereOrNull((p) => p.id == id);
    final own = profile != null &&
        profile.url.isNotEmpty &&
        isOwnPanelProfile(profile.id, profile.url, ref.read(meowSettingProvider).account.host);
    if (!own) {
      // 不是本主控的订阅（主控不认这个头）：里面有白名单节点时按新状态重新生成运行配置（经喵窝 / 拿掉）
      if (meshRuntime.hasWhitelistNodes) _reapplyLater('白名单节点经喵窝${on ? '打开' : '关闭'}');
      return;
    }
    commonPrint.log('喵窝：白名单节点经喵窝${on ? '打开' : '关闭'}，重拉当前订阅「${profile.label ?? profile.id}」');
    try {
      await globalState.appController.updateProfile(profile);
    } catch (e) {
      // 拉不到也按新状态重新生成运行配置（白名单节点的去留跟着变，见 applyMeshWhitelist）
      commonPrint.log('喵窝：重拉订阅失败 $e');
      _reapplyLater('重拉订阅失败，按新的喵窝状态重新生成配置');
    }
  }

  void _scheduleWake() {
    if (!_mesh.enabled) return;
    _wakeTimer?.cancel();
    _wakeTimer = Timer(_wakeDelay, () => unawaited(_wake()));
  }

  Future<void> _wake() async {
    if (!_mesh.enabled || !_running) return;
    await _pollEngine(timeout: const Duration(seconds: 10));
    commonPrint.log('喵窝：叫醒节点（${state.engine?.state ?? '拿不到内核状态'}）');
    _startFast();
  }

  /// 打开 / 入网 / 重新应用之后的 90 秒里每 3 秒看一次状态文件与主控（捕捉登记成功、上线），之后停
  void _startFast() {
    _fastUntil = DateTime.now().add(const Duration(seconds: 90));
    _fastTimer ??= Timer.periodic(const Duration(seconds: 3), (_) {
      final until = _fastUntil;
      if (until == null || DateTime.now().isAfter(until) || !_mesh.enabled) {
        _fastTimer?.cancel();
        _fastTimer = null;
        return;
      }
      unawaited(tick(devicesEvery: const Duration(seconds: 6)));
    });
  }

  // ---------------------------------------------------------------------------------------------------------------
  // 状态文件与本机网络

  Future<String> _stateDirPath() async => p.join(await appPath.homeDirPath, meshStateDir);

  Future<void> _readStateFile() async {
    int? id;
    try {
      final f = File(p.join(await _stateDirPath(), meshStateFile));
      if (await f.exists()) id = meshNodeIdFromState(await f.readAsString());
    } catch (_) {}
    if (id == state.stateNodeId) return;
    state = id == null ? state.copyWith(clearStateNodeId: true) : state.copyWith(stateNodeId: id, stateNodeIdAt: DateTime.now());
    if (id != null) {
      // 登记成功：key 用过了，之后的配置不再带它；记下编号（重新入网时让主控删掉旧的）
      if (meshRuntime.authKey != null) {
        meshRuntime.setAuthKey(null);
        commonPrint.log('喵窝：这台设备已登记（$id）');
      }
      if (id != _mesh.nodeId) _updateMesh((m) => m.copyWith(nodeId: id));
    }
  }

  Future<void> _deleteStateDir() async {
    try {
      final dir = Directory(await _stateDirPath());
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      commonPrint.log('喵窝：清理状态目录失败 $e');
    }
  }

  void _syncWatchers(bool on) {
    if (!on) {
      unawaited(_connSub?.cancel());
      _connSub = null;
      return;
    }
    unawaited(_refreshLocal());
    try {
      _connSub ??= Connectivity().onConnectivityChanged.listen(
        (_) {
          _localDebounce?.cancel();
          _localDebounce = Timer(const Duration(seconds: 3), () => unawaited(_refreshLocal()));
        },
        onError: (Object e) => commonPrint.log('喵窝：网络变化监听出错 $e'),
      );
    } catch (e) {
      commonPrint.log('喵窝：监听网络变化失败 $e');
    }
  }

  static bool _virtualInterface(String name) {
    final n = name.toLowerCase();
    return const ['tun', 'vpn', 'tap', 'ppp', 'meowx', 'wintun', 'tailscale', 'utun', 'wg'].any(n.contains);
  }

  /// 本机物理网卡的 IPv4（不含隧道 / 虚拟网卡、喵窝与 fake-ip 地址）。站点网段和它们重叠的这次不接入；变了就重新应用配置
  Future<void> _refreshLocal() async {
    if (!_mesh.enabled) return;
    final List<String> ips;
    try {
      final list = await NetworkInterface.list(includeLoopback: false, type: InternetAddressType.IPv4);
      final mesh = Ipv4Cidr.parse(meshDeviceCidr)!, fake = Ipv4Cidr.parse('198.18.0.0/15')!;
      ips = [
        for (final iface in list)
          if (!_virtualInterface(iface.name))
            for (final a in iface.addresses)
              if (parseIpv4(a.address) case final v? when !mesh.contains(v) && !fake.contains(v)) a.address,
      ]..sort();
    } catch (e) {
      commonPrint.log('喵窝：读本机网卡失败 $e');
      return;
    }
    if (listEquals(ips, meshRuntime.localIPv4s)) return;
    final before = meshActiveSites(_mesh.routes, meshRuntime.localIPv4s);
    meshRuntime.localIPv4s = ips;
    ref.read(meshLocalIPv4sProvider.notifier).state = ips;
    final after = meshActiveSites(_mesh.routes, ips);
    if (!listEquals(before, after)) _reapplyLater('接入的站点网段变了（${after.join(', ')}）');
  }

  // ---------------------------------------------------------------------------------------------------------------

  static String get _appVersion {
    try {
      return globalState.packageInfo.version;
    } catch (_) {
      return '';
    }
  }

  /// 自动设备名：安卓取机型、Windows / Linux 取计算机名，规范化后报给控制服务器（用户没自定义时）
  static Future<String> deviceHostname() async {
    var raw = '';
    try {
      if (Platform.isAndroid) {
        raw = (await DeviceInfoPlugin().androidInfo).model;
      } else {
        raw = Platform.localHostname;
      }
    } catch (_) {}
    return meshHostname(raw, fallback: _fallbackHostname);
  }

  static String _message(Object e) => e is PanelException ? e.message : e.toString();
}

final meshProvider = NotifierProvider<MeshController, MeshState>(MeshController.new);

/// 自动设备名（「组网」页「设备名」在没自定义时显示它）。单测里覆盖掉，免得去读设备信息。
final meshAutoHostnameProvider = FutureProvider<String>((ref) => MeshController.deviceHostname());

/// 「组网」里显不显示喵窝：登录的是管理员（主控说过可用 / 没开），或者已经开着。
final meshVisibleProvider = Provider<bool>((ref) {
  final availability = ref.watch(meshProvider.select((s) => s.availability));
  final s = ref.watch(meowSettingProvider.select((s) => (s.mesh.enabled, s.account.token.isNotEmpty)));
  return s.$1 || (s.$2 && (availability == MeshAvailability.available || availability == MeshAvailability.unavailable));
});

/// 「组网」入口要不要列出：喵窝可见，或订阅里有组网节点，或现在开着一个。
final networkingEntryVisibleProvider = Provider<bool>(
  (ref) =>
      ref.watch(meshVisibleProvider) ||
      ref.watch(subscriptionTailscaleNodesProvider).isNotEmpty ||
      ref.watch(networkingModeProvider) != NetworkingMode.off,
);
