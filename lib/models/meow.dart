// ignore_for_file: invalid_annotation_target
// （freezed 构造参数上的 @JsonKey 是给生成代码用的，同 lib/models 下其它模型文件）
import 'package:freezed_annotation/freezed_annotation.dart';

part 'generated/meow.freezed.dart';
part 'generated/meow.g.dart';

/// DNS 模式：跟随订阅 / 强制 redir-host / 强制 fake-ip（只改 dns.enhanced-mode，生效模式变了才重载）。
enum MeowDnsMode {
  follow,
  @JsonValue('redir-host')
  redirHost,
  @JsonValue('fake-ip')
  fakeIp;

  String get label => switch (this) {
    MeowDnsMode.follow => '跟随订阅',
    MeowDnsMode.redirHost => 'Redir-Host',
    MeowDnsMode.fakeIp => 'Fake-IP',
  };
}

/// 测速方式三档（与 iOS 端设置项一致）。
enum LatencyMode {
  /// HTTPS 延迟（去掉握手的 unified 口径，阈值 100 / 200）
  url,

  /// 真连接延迟（含 TCP + TLS 握手的完整往返，阈值 500 / 1000：2026-10-29 从 300 / 600 放宽，工单 #1429，同 iOS）
  urlFull,

  /// TCPing（只连节点入口端口，阈值 100 / 200）
  tcping;

  String get label => switch (this) {
    LatencyMode.url => 'HTTPS 延迟',
    LatencyMode.urlFull => '真连接延迟',
    LatencyMode.tcping => 'TCPing',
  };

  /// （良好上限, 一般上限）
  (int, int) get thresholds => switch (this) {
    LatencyMode.url => (100, 200),
    LatencyMode.urlFull => (500, 1000),
    LatencyMode.tcping => (100, 200),
  };

  /// 传给核心 asyncTestDelay 的 mode 字段
  String get wireName => switch (this) {
    LatencyMode.url => 'url',
    LatencyMode.urlFull => 'url-full',
    LatencyMode.tcping => 'tcping',
  };
}

/// 节点卡片三档（同 iOS）：紧凑 3 列 / 标准 2 列 / 大 1 列。手机（窄屏）上没有紧凑档：尺寸选择里不列，
/// 存着紧凑的按标准显示（2026-12-13，见 lib/meowx/pages/proxies/node_grid.dart 的 `shownCardSize`）；宽屏三档都有。
enum NodeCardSize {
  compact,
  standard,
  large;

  String get label => switch (this) {
    NodeCardSize.compact => '紧凑',
    NodeCardSize.standard => '标准',
    NodeCardSize.large => '大',
  };
}

/// 首页上可以关掉的卡片（连接主卡恒在）。隐藏的卡记在 `MeowSettings.homeHiddenCards`（存 name）。
/// 列表顺序 = 「首页卡片」设置里的顺序；[apps] 只在 Android 手机 / 平板上有（Windows 没有分应用代理）；
/// [mesh] 只在喵窝可用（管理员账号或已经开着）时才列出来（2026-11-17 加：以前喵窝卡没法隐藏）。
enum HomeCard {
  download,
  upload,
  chart,
  mesh,
  apps,
  proxied,
  direct,
  memory,
  dns,
  ip;

  String get label => switch (this) {
    HomeCard.download => '下载',
    HomeCard.upload => '上传',
    HomeCard.chart => '网速图',
    HomeCard.mesh => '喵窝',
    HomeCard.apps => '代理应用',
    HomeCard.proxied => '代理连接',
    HomeCard.direct => '直连连接',
    HomeCard.memory => '内存',
    HomeCard.dns => 'DNS 模式',
    HomeCard.ip => '出口 IP',
  };
}

/// 手机端代理页布局：列表 = 可折叠的组卡；单组 = 顶部一个组按钮点开选组，下面只显示这一组的节点。宽屏恒为两栏，不受它影响。
/// 单组以前叫「标签」（横向组标签 + 左右滑动换组），取值仍是 tabs，沿用存下的偏好。
/// 节点的画法：清单（一行一个，M3 分段清单）/ 网格（格子）。
enum NodeView {
  list,
  grid;

  String get label => switch (this) {
    NodeView.list => '清单',
    NodeView.grid => '网格',
  };
}

enum ProxyLayout {
  list,
  tabs;

  String get label => switch (this) {
    ProxyLayout.list => '列表',
    ProxyLayout.tabs => '单组',
  };
}

/// 主题风格：经典（实色控件）/ 液态玻璃（浮在内容上面的控件层换成玻璃，内容卡片仍是实色，照 iOS 26 官方 App）。
/// 缺省经典：老用户升级后样子不变。界面与取色在 `lib/meowx/theme/`。
enum MeowThemeStyle {
  classic,
  glass;

  String get label => switch (this) {
    MeowThemeStyle.classic => '经典',
    MeowThemeStyle.glass => '液态玻璃',
  };
}

/// 液态玻璃主题的底色样式：单色 = 「底色」（cardColor）取同色相的柔和渐层；渐变 = 两种颜色的斜向渐变（左上 → 右下）。
enum MeowBgStyle {
  solid,
  gradient;

  String get label => switch (this) {
    MeowBgStyle.solid => '单色',
    MeowBgStyle.gradient => '渐变',
  };
}

/// 液态玻璃主题的背景：平涂 = 只有底色（单色的轻渐层 / 渐变）；光斑 = 斜向渐变上几团大光斑（缺省）；插画 = 品牌插画压一层底色。
/// 内容卡片在光斑 / 插画上透出磨砂后的背景（见 `lib/meowx/theme/backdrop.dart`）。
enum MeowBgPattern {
  flat,
  blobs,
  art;

  String get label => switch (this) {
    MeowBgPattern.flat => '平涂',
    MeowBgPattern.blobs => '光斑',
    MeowBgPattern.art => '插画',
  };
}

/// 液态玻璃的样式（照 iOS 26.1 系统设置的同名选项）：透明 = 高透；着色 = 更厚、更不透明、对比度更高。只在液态玻璃下生效。
enum MeowGlassTint {
  clear,
  tinted;

  String get label => switch (this) {
    MeowGlassTint.clear => '透明',
    MeowGlassTint.tinted => '着色',
  };
}

/// 本地规则（原「自定义规则」）的动作：直连 / 代理 / 拒绝。「代理」缺省跟随订阅的主代理组（兜底 MATCH 指向的组，推断见
/// `lib/meowx/state/custom_rules.dart resolveMainProxyGroup`），也可以指定一个代理组（[MeowCustomRule.group]），与 iOS / macOS 同一口径。
enum MeowRuleAction {
  direct,
  proxy,
  reject;

  String get label => switch (this) {
    MeowRuleAction.direct => '直连',
    MeowRuleAction.proxy => '代理',
    MeowRuleAction.reject => '拒绝',
  };
}

/// 自定义规则的匹配方式：域名精确（DOMAIN）/ 后缀含子域名（DOMAIN-SUFFIX）/ 单个 IP（IP-CIDR /32、/128，no-resolve）。
enum MeowRuleMatch {
  domain,
  suffix,
  ip;

  String get label => switch (this) {
    MeowRuleMatch.domain => '仅此域名',
    MeowRuleMatch.suffix => '含子域名',
    MeowRuleMatch.ip => 'IP',
  };
}

/// 用户自己加的分流规则（「我的 › 设置 › 本地规则」与动态页连接详情里加的；规格 MeowX 仓库 Design/local-rules.md）。
/// [value] 是规范化后的域名（小写、不带协议头 / 路径 / 端口）或 IP；列表顺序即优先级（先写的先匹配）。
/// [group]：指定走哪个代理组，null = 跟随主代理组；只对「代理」有意义（别的动作不带，建规则一律走
/// `lib/meowx/state/custom_rules.dart localRule`）。旧数据没有这个键；不带组的不写这个键。
@freezed
abstract class MeowCustomRule with _$MeowCustomRule {
  const factory MeowCustomRule({
    @Default('') String value,
    @JsonKey(unknownEnumValue: MeowRuleMatch.suffix)
    @Default(MeowRuleMatch.suffix)
    MeowRuleMatch match,
    @JsonKey(unknownEnumValue: MeowRuleAction.direct)
    @Default(MeowRuleAction.direct)
    MeowRuleAction action,
    @JsonKey(includeIfNull: false) String? group,
  }) = _MeowCustomRule;

  factory MeowCustomRule.fromJson(Map<String, Object?> json) =>
      _$MeowCustomRuleFromJson(json);
}

/// Wi-Fi 智能开关的动作。断开 = 暂停代理（VPN 服务留着、通知栏显示已挂起），连接 = 恢复被规则暂停的代理；
/// 用户自己关掉的代理不会被规则打开。规则逻辑在 `lib/meowx/state/wifi_switch.dart`。
enum MeowWifiAction {
  ignore,
  connect,
  disconnect;

  String get label => switch (this) {
    MeowWifiAction.ignore => '不变',
    MeowWifiAction.connect => '连接代理',
    MeowWifiAction.disconnect => '断开代理',
  };
}

/// 一条 Wi-Fi 规则：连上名字是 [ssid] 的 Wi-Fi 时执行 [action]（名字区分大小写，与系统里显示的一致）。
@freezed
abstract class MeowWifiRule with _$MeowWifiRule {
  const factory MeowWifiRule({
    @Default('') String ssid,
    @JsonKey(unknownEnumValue: MeowWifiAction.disconnect)
    @Default(MeowWifiAction.disconnect)
    MeowWifiAction action,
  }) = _MeowWifiRule;

  factory MeowWifiRule.fromJson(Map<String, Object?> json) =>
      _$MeowWifiRuleFromJson(json);
}

/// 本地代理（HTTP/SOCKS5 混合端口）设置。
@freezed
abstract class MeowLocalProxy with _$MeowLocalProxy {
  const factory MeowLocalProxy({
    @Default(false) bool enabled,
    @Default(7890) int port,
    @Default(false) bool allowLan,
    @Default('') String username,
    @Default('') String password,
  }) = _MeowLocalProxy;

  factory MeowLocalProxy.fromJson(Map<String, Object?> json) =>
      _$MeowLocalProxyFromJson(json);
}

/// 妙妙屋X 主控账户。
@freezed
abstract class MeowAccount with _$MeowAccount {
  const factory MeowAccount({
    @Default('') String host,
    @Default('') String token,
    @Default('') String nickname,
    @Default('') String avatarUrl,
  }) = _MeowAccount;

  factory MeowAccount.fromJson(Map<String, Object?> json) =>
      _$MeowAccountFromJson(json);
}

/// po0 加白接口的版本（规格：MeowX 仓库 `Design/po0-v2-clients.md`）：v1 = 上报地址 + token，v2 = serviceId + token。
enum Po0Version { v1, v2 }

/// 用户在客户端里自己添加的 po0 服务器（本机偏好，退出登录不清）。
/// [address] 是规范化后的 `host[:port]`（见 `normalizePo0Address`），[token] 是 trim 后的原文（可带 `@槽位`）。
/// token 在界面 / 日志里一律用 `maskPo0Token` 的脱敏写法。
/// [note] 是用户写的备注（去掉首尾空白、最多 40 个字符，空串 = 没有备注），只存本机、不进上报；有备注时列表标题用它。
/// [version] 没有（老数据）= v1；v2 用 [serviceId]（正整数）、不用 [address]。当前版本用不到的那一个也留着，切回来不用重填。
@freezed
abstract class Po0CustomServer with _$Po0CustomServer {
  const factory Po0CustomServer({
    @Default('') String address,
    @Default('') String token,
    @Default('') String note,
    @JsonKey(includeIfNull: false, unknownEnumValue: JsonKey.nullForUndefinedEnumValue) Po0Version? version,
    @JsonKey(name: 'service_id', includeIfNull: false) int? serviceId,
  }) = _Po0CustomServer;

  factory Po0CustomServer.fromJson(Map<String, Object?> json) =>
      _$Po0CustomServerFromJson(json);
}

/// 主控下发的一台 po0 服务器在本机的修改（各端统一规格：MeowX 仓库 `Design/po0-panel-override.md`）。本机偏好，退出登录不清，
/// 不回写主控。字段都可以没有（null = 跟随主控）：[address] 是规范化后的 `host[:port]`（见 `normalizePo0Address`）；
/// [token] 是 `pgnfw_…`、**不带** `@槽位`；[slot] 0–99 = 用这个槽位、-1 = 不带槽位（主控给了而用户要去掉）；
/// [enabled] 为 false = 这一台不报、不加直连规则；[version] / [serviceId] 是接口版本与 v2 的 serviceId。落盘时没有的字段不写。
@freezed
abstract class Po0PanelOverride with _$Po0PanelOverride {
  const factory Po0PanelOverride({
    @JsonKey(includeIfNull: false) String? address,
    @JsonKey(includeIfNull: false) String? token,
    @JsonKey(includeIfNull: false) int? slot,
    @JsonKey(includeIfNull: false) bool? enabled,
    @JsonKey(includeIfNull: false, unknownEnumValue: JsonKey.nullForUndefinedEnumValue) Po0Version? version,
    @JsonKey(name: 'service_id', includeIfNull: false) int? serviceId,
  }) = _Po0PanelOverride;

  factory Po0PanelOverride.fromJson(Map<String, Object?> json) =>
      _$Po0PanelOverrideFromJson(json);
}

/// AkileCDN 白名单里的一个节点（五端同一份规格：MeowX 仓库 `Design/akile-whitelist.md`）。本机偏好，退出登录不清。
/// 上报只用 [ruleId]；[name] / [label] 只用来显示（订阅改名不影响上报），[port] 是选节点时订阅里的端口（= 查规则用的
/// listen_port）。落盘的键名与 iOS / macOS 的 App Group 写法相同：`{name, port, rule_id, label}`。
@freezed
abstract class MeowAkileNode with _$MeowAkileNode {
  const factory MeowAkileNode({
    @Default('') String name,
    @Default(0) int port,
    @JsonKey(name: 'rule_id') @Default(0) int ruleId,
    @Default('') String label,
  }) = _MeowAkileNode;

  factory MeowAkileNode.fromJson(Map<String, Object?> json) => _$MeowAkileNodeFromJson(json);
}

/// 喵窝（主控内置的组网，设计 MeowX 仓库 `Design/meshnet.md` §8）的本机设置：开关、主控 `mesh/status` 给的控制地址与
/// MagicDNS 后缀、本账号的站点网段（OpenWrt 开放的局域网，原样或映射段）、本机的设备名与它在主控里的编号。
/// 入网 key **不落盘**（只在内存里，见 `lib/meowx/state/mesh.dart`）。生成运行配置时按它注入「喵窝」节点与最前面的规则。
@freezed
abstract class MeowMesh with _$MeowMesh {
  const factory MeowMesh({
    @Default(false) bool enabled,

    /// 控制地址：用主控 `mesh/status` 回的 `control_url`（主控套了 CDN 时是不经 CDN 的独立控制入口 / 中继地址，不是主控网址）
    @Default('') String controlUrl,

    /// MagicDNS 后缀（如 meowx.internal）：这个后缀的域名交给喵窝
    @Default('') String magicDns,

    /// 本账号站点在喵窝里用的网段（主控 `mesh/devices` 的 sites[].advertised）
    @Default([]) List<String> routes,

    /// 入网时报给控制服务器的设备名（规范化过的，见 `meshHostname`）
    @Default('') String hostname,

    /// 用户自定义的设备名（规范化过的；空 = 用自动名：安卓机型 / 计算机名）。本机偏好，退出登录 / 退出喵窝都不清。
    /// 非空时入网与组网设备启动都用它（[hostname] 跟着写成它）
    @Default('') String customHostname,

    /// 这台设备在主控里的编号：重新入网时带给主控（`previous_node_id`），主控先删掉旧的
    int? nodeId,

    /// 上次问主控的回答：null = 没问过 / 已退出登录；'' = 可用；not_admin / disabled / starting / 其它原因码。
    /// 启动时先按它决定显不显示「喵窝」（只给管理员），不用等主控答复
    String? panelReason,

    /// 上次主控给的不可用说明（disabled / starting 时显示）
    @Default('') String panelMessage,

    /// 「白名单节点经喵窝连线」（缺省开，老配置没有这个键也算开）：开着且喵窝开着时，拉本主控订阅带 `X-MeowX-Mesh: on`，
    /// 订阅里的白名单节点（`_mmwx-mesh`）经喵窝拨号。本机偏好，退出登录不清（见 lib/meowx/config/mesh_whitelist.dart）
    @Default(true) bool whitelistViaMesh,

    /// 「允许喵窝里的设备访问这台电脑」（缺省关，只在 Windows / Linux 生效）：开着时注入的喵窝节点带 `accept-inbound`，
    /// 内核把别的设备发到本机喵窝地址的连接转到本机物理网卡地址的同一端口（不转到 127.0.0.1）。本机偏好，退出登录不清
    @Default(false) bool acceptInbound,
  }) = _MeowMesh;

  factory MeowMesh.fromJson(Map<String, Object?> json) => _$MeowMeshFromJson(json);
}

/// MeowX 壳自己的设置（挂在 Config.meow 上，随 Bettbox 的偏好一起落盘）。
@freezed
abstract class MeowSettings with _$MeowSettings {
  const factory MeowSettings({
    @Default(MeowDnsMode.follow) MeowDnsMode dnsMode,
    @Default(LatencyMode.url) LatencyMode latencyMode,

    /// IPv6：覆盖顶层 ipv6 + dns.ipv6（默认开，否则 mihomo 拨不了 v6 节点服务器、不解析 AAAA；
    /// 盖过「高级 · 内核配置」里那两个开关。iOS / Mac 的自研引擎不受此开关影响，v6 节点一直能拨）
    @Default(true) bool ipv6,
    @JsonKey(unknownEnumValue: NodeCardSize.standard)
    @Default(NodeCardSize.standard)
    NodeCardSize nodeCardSize,
    /// 2026-11 改版换了键名（旧键 proxyLayout 缺省「列表」）：所有人升级后先看到新的单组布局（组 chip + 节点清单），想要旧的再切
    @JsonKey(name: 'proxyLayoutV2', unknownEnumValue: ProxyLayout.tabs)
    @Default(ProxyLayout.tabs)
    ProxyLayout proxyLayout,

    /// 节点画成清单（分段清单，缺省）还是网格（格子大小看 [nodeCardSize]）
    @JsonKey(unknownEnumValue: NodeView.list)
    @Default(NodeView.list)
    NodeView nodeView,

    /// 节点页的小标（节点格 + 组卡当前节点后面的）：解锁 / 回程 / 转发链入口各自可以关掉（「节点视图」里，同 iOS；缺省全开）。
    /// 只管节点页显不显示，数据照常拉；喵窝小标没有开关
    @Default(true) bool nodeBadgeUnlock,
    @Default(true) bool nodeBadgeRoute,
    @Default(true) bool nodeBadgeEntry,

    /// 当前的 mode=direct 是切到内置直连档时自动设的（不是用户手选）：离开直连档时据此恢复 rule
    @Default(false) bool autoDirectMode,

    /// 首页关掉的卡片（HomeCard.name）；网速图默认不显示（Windows 上折线恒在，不受此影响）
    @Default(['chart']) List<String> homeHiddenCards,

    /// 订阅同步间隔（小时），0 = 手动
    @Default(24) int syncIntervalHours,

    /// 主控通知：主控更新了订阅、切换了节点入口时发一条系统通知（规格 MeowX 仓库 Design/panel-notices.md；缺省开，退出登录不清）
    @Default(true) bool panelNotices,

    /// 推送服务直连（关闭「代理推送服务」= true：FCM / GMS / APNs 走 DIRECT）
    @Default(false) bool pushDirect,

    /// DNS 劫持：域名 → IPv4
    @Default({}) Map<String, String> dnsHijack,

    /// 绕过代理：域名与 CIDR
    @Default([]) List<String> bypassDomains,
    @Default([]) List<String> bypassCidrs,

    /// Windows 接管时把显式绕过项交给系统。单独保存 Steam 偏好，关掉总开关后不再应用。
    @Default(false) bool directBypassKernel,
    @Default(false) bool steamDownloadBypass,

    /// 本地规则（原「自定义规则」，键名沿用）：经前置规则插在全部订阅规则之前（排在主控直连 / po0 直连 / 绕过代理 / 推送直连之后），只在规则模式生效
    @Default([]) List<MeowCustomRule> customRules,
    @Default(MeowLocalProxy()) MeowLocalProxy localProxy,
    @Default(MeowAccount()) MeowAccount account,

    /// po0 客户端 IP 加白：打开后才拉主控的 po0 列表、连同 [po0Custom] 定时 / 网络变化时上报本机出口 IP
    @Default(false) bool po0Enabled,

    /// 用户自己添加的 po0 服务器：追加在主控下发的之后，没登录也报（仍以 [po0Enabled] 为准）
    @Default([]) List<Po0CustomServer> po0Custom,

    /// 最近一次 po0 服务器（主控的 + 自己添加的）的主机（IP 已规范化、域名小写，去重）：开关打开时据此在规则最前加 DIRECT。
    /// 落盘是为了启动 / 磁贴快速启动（服务 isolate 里没有 Reporter）时规则也在。
    /// 以前只存 IP、键名是 po0DirectIps：沿用这个键，旧数据原样读成主机
    @JsonKey(name: 'po0DirectIps') @Default([]) List<String> po0DirectHosts,

    /// 主控下发的 po0 服务器在本机的修改：键 = `<主控主机名>#<server_id>`（见 `po0PanelKey`）。本机偏好，退出登录不清；
    /// 主控不再下发的那台，覆盖留着不删、只是不显示
    @Default({}) Map<String, Po0PanelOverride> po0PanelOverrides,

    /// GGY（咕咕云）客户端 IP 加白：打开后定时 / 网络变化时直连打开 [ggyTokens] 各自的白名单分享链接。
    /// 本机偏好，退出登录不清，没登录也报
    @Default(false) bool ggyEnabled,

    /// GGY 白名单分享链接里的 token（规范化后的原文，去重，最多 20 个）；界面 / 日志里一律用 `maskGgyToken` 的脱敏写法
    @Default([]) List<String> ggyTokens,

    /// GGY token 的备注：token → 备注（去掉首尾空白、最多 40 个字符），只存本机、不进上报；删 token 时一起删
    @Default({}) Map<String, String> ggyTokenNotes,

    /// AkileCDN 白名单：打开后启动 / 网络变化 / 回前台 / 每 10 分钟查本机直连出口 IPv4，写进 [akileNodes] 各条规则的
    /// 入口白名单（定时那一轮 IP 没变就不写）。本机偏好，退出登录不清，没登录也报
    @Default(false) bool akileEnabled,

    /// AkileCDN 开放接口的 API Key（`ak_` 开头，规范化后的原文）；界面 / 日志里一律用 `maskAkileKey` 的脱敏写法
    @Default('') String akileKey,

    /// 要加白的节点（按规则去重，最多 20 个）
    @Default([]) List<MeowAkileNode> akileNodes,

    /// 已做过「TUN 栈 mips → mixed」的一次性回退（之后用户在高级里手选 mips 不会被改回去）
    @Default(false) bool tunStackMipsReverted,

    /// 旧版外观（2026-11 改成 Material 3 Expressive 以后不再使用，字段留着兼容老配置）：主题风格、液态玻璃样式、
    /// 卡片颜色、启动卡片颜色、底色样式与渐变两色、背景、磨砂强度、插画图片。存的是枚举名，认不出的值回到缺省
    @JsonKey(unknownEnumValue: MeowThemeStyle.classic)
    @Default(MeowThemeStyle.classic)
    MeowThemeStyle themeStyle,
    @JsonKey(unknownEnumValue: MeowGlassTint.clear)
    @Default(MeowGlassTint.clear)
    MeowGlassTint glassTint,

    /// 内容卡片的颜色（ARGB，缺省白）：两种主题都生效；深色下不直接用，取它的色相压成深色卡（见 `lib/meowx/theme/tokens.dart`）
    @Default(0xFFFFFFFF) int cardColor,

    /// 启动卡片（首页连接主卡）的颜色（ARGB，缺省樱粉 #F7CDDB）：电源键的填充色跟着它的色相走；深色下取色相压成深色
    @Default(0xFFF7CDDB) int heroColor,

    /// 主题色（ARGB，缺省品牌玫瑰 #B02E63）：Material 3 色板的种子，整套颜色由它生成（见 `lib/meowx/theme/m3.dart`）
    @Default(0xFFB02E63) int accentColor,

    /// 跟随系统取色：安卓 12+ 用桌布生成的色板、Windows 用系统强调色；取不到时回到 [accentColor]
    @Default(false) bool followSystemColor,

    /// Wi-Fi 智能开关（只 Android）：总开关、按 SSID 的规则（从上往下第一条命中）、其它网络（别的 Wi-Fi / 蜂窝 / 有线）的动作
    @Default(false) bool wifiSwitchEnabled,
    @Default([]) List<MeowWifiRule> wifiRules,
    @JsonKey(unknownEnumValue: MeowWifiAction.connect)
    @Default(MeowWifiAction.connect)
    MeowWifiAction wifiOtherAction,
    /// 液态玻璃主题的底色样式（缺省单色 = 只看 [cardColor]，老配置没有这几项时照旧）；渐变的起始色 / 结束色（ARGB，缺省樱粉 → 薰衣草）。
    /// 经典主题不用；深色下不直接用，取色相压成深色（见 `lib/meowx/theme/tokens.dart`）
    @JsonKey(unknownEnumValue: MeowBgStyle.solid)
    @Default(MeowBgStyle.solid)
    MeowBgStyle bgStyle,
    @Default(0xFFF7CDDB) int bgGradientFrom,
    @Default(0xFFDED4F5) int bgGradientTo,

    /// 液态玻璃主题的背景（缺省光斑：新老用户切到液态玻璃都是它）与内容卡片的磨砂强度（0–1，缺省 0.5 =「适中」）。经典主题不用
    @JsonKey(unknownEnumValue: MeowBgPattern.blobs)
    @Default(MeowBgPattern.blobs)
    MeowBgPattern bgPattern,
    @Default(0.5) double glassFrost,

    /// 插画背景用自己选的图片：图片的编号（文件见 `lib/meowx/theme/glass_art.dart`，换图 = 换编号，背景按它重画）；
    /// null = 还没选（插画背景先按光斑画）。经典主题不用
    String? glassArtImage,

    /// 已做过「网速图默认隐藏」的一次性迁移（老配置存的是空列表，分不清是没动过还是手动全开；之后用户再打开就保留）
    @Default(false) bool homeChartMigrated,

    /// 喵窝（主控内置的组网）。与订阅里的 Tailscale 组网节点只能开一个（「组网」三选一，见 `lib/meowx/config/mesh_config.dart`）
    @Default(MeowMesh()) MeowMesh mesh,

    /// 订阅里的 Tailscale 组网节点启不启用（缺省开：老用户照旧）。喵窝开着时一律算关；关着时生成运行配置去掉这些节点
    @Default(true) bool tailscaleNodes,
  }) = _MeowSettings;

  factory MeowSettings.fromJson(Map<String, Object?> json) =>
      _$MeowSettingsFromJson(json);
}
