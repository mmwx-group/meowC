// DO NOT EDIT. This is code generated via package:intl/generate_localized.dart
// This is a library that provides messages for a zh_CN locale. All the
// messages from the main program should be duplicated here with the same
// function name.

// Ignore issues from commonly used lints in this file.
// ignore_for_file:unnecessary_brace_in_string_interps, unnecessary_new
// ignore_for_file:prefer_single_quotes,comment_references, directives_ordering
// ignore_for_file:annotate_overrides,prefer_generic_function_type_aliases
// ignore_for_file:unused_import, file_names, avoid_escaping_inner_quotes
// ignore_for_file:unnecessary_string_interpolations, unnecessary_string_escapes

import 'package:intl/intl.dart';
import 'package:intl/message_lookup_by_library.dart';

final messages = new MessageLookup();

typedef String MessageIfAbsent(String messageStr, List<dynamic> args);

class MessageLookup extends MessageLookupByLibrary {
  String get localeName => 'zh_CN';

  static String m0(count) => "${Intl.plural(count, other: '天')}";

  static String m1(label) => "确定删除选中的${label}吗？";

  static String m2(label) => "确定删除当前${label}吗？";

  static String m3(label) => "${label}不能为空";

  static String m4(label) => "${label}当前已存在";

  static String m5(count) => "${Intl.plural(count, other: '小时')}";

  static String m6(count) => "${count}";

  static String m7(n) => "已添加（${n}）";

  static String m8(name) => "都已同步到「${name}」";

  static String m9(names) => "同时影响：${names}";

  static String m10(n) => "同步 ${n} 条到主控";

  static String m11(name) => "当前订阅「${name}」";

  static String m12(group) => "跟随主代理组（${group}）";

  static String m13(group) => "「${group}」不在当前订阅，暂不生效";

  static String m14(n) => "最多 ${n} 条";

  static String m15(group) => "改走主代理组（${group}）";

  static String m16(group) => "${group}（不在当前订阅）";

  static String m17(mode) => "当前是${mode}模式，本地规则不生效（只在规则模式下生效）。";

  static String m18(group) => "主控那份里没有「${group}」，跳过";

  static String m19(reason) => "跳过：${reason}";

  static String m20(n, name) => "${n} 条未同步 · 写进「${name}」";

  static String m21(group) => "代理（${group}）";

  static String m22(status) => "主控拒绝了这次请求（${status}）";

  static String m23(n) => "同步后主控上这组规则共 ${n} 条（别的设备传的保留）。";

  static String m24(value) => "「${value}」已经同步到主控，也从主控删掉吗？";

  static String m25(n) => "规则（${n}）";

  static String m26(n) => "新增 ${n}";

  static String m27(n) => "删除 ${n}";

  static String m28(n) => "跳过 ${n}";

  static String m29(name) => "同时写了模板 ${name}";

  static String m30(name) => "写进了模板 ${name}";

  static String m31(n) => "更新 ${n}";

  static String m32(n) =>
      "你是管理员，这份订阅关联了这个模板：用它的订阅都会带上这些规则（${n} 条指定的组模板里没有，不写进模板）";

  static String m33(name) => "模板 ${name}";

  static String m34(n) => "${n} 分钟前";

  static String m35(name) => "经中继服务器 ${name}";

  static String m36(name) => "经 ${name} 中继";

  static String m37(name) => "经 ${name} 中继（他人的）";

  static String m38(port) => "设备在路由器后面时，要在上级路由器上把 UDP ${port} 映射到这台设备";

  static String m39(n) => "另有 ${n} 个未识别的连接";

  static String m40(v) => "tailscale ${v}";

  static String m41(name) => "${name} 报的";

  static String m42(code) => "中继服务器区域 ${code}";

  static String m43(text) => "主控记录：${text}";

  static String m44(addr) => "对端地址 ${addr}";

  static String m45(addr) => "中继地址 ${addr}";

  static String m46(count) => "${Intl.plural(count, other: '分钟')}";

  static String m47(count) => "${Intl.plural(count, other: '月')}";

  static String m48(label) => "暂无${label}";

  static String m49(label) => "${label}必须为数字";

  static String m50(label) => "${label} 必须在 1024 到 49151 之间，0 为关闭";

  static String m51(statusCode) =>
      "配置导入失败，请检查网络状况或尝试重置订阅链接( HTTP错误代码: ${statusCode} )";

  static String m52(count) => "已选择 ${count} 项";

  static String m53(label) => "${label}必须为URL";

  static String m54(count) => "${Intl.plural(count, other: '年')}";

  final messages = _notInlinedMessages(_notInlinedMessages);
  static Map<String, Function> _notInlinedMessages(_) => <String, Function>{
    "about": MessageLookupByLibrary.simpleMessage("关于"),
    "accessControl": MessageLookupByLibrary.simpleMessage("访问控制"),
    "accessControlAllowDesc": MessageLookupByLibrary.simpleMessage(
      "只允许选中的应用进入 VPN",
    ),
    "accessControlDesc": MessageLookupByLibrary.simpleMessage("配置应用访问黑白名单"),
    "accessControlNotAllowDesc": MessageLookupByLibrary.simpleMessage(
      "选中的应用将被排除在 VPN 之外",
    ),
    "account": MessageLookupByLibrary.simpleMessage("账号"),
    "action": MessageLookupByLibrary.simpleMessage("操作"),
    "action_mode": MessageLookupByLibrary.simpleMessage("切换模式"),
    "action_proxy": MessageLookupByLibrary.simpleMessage("系统代理"),
    "action_start": MessageLookupByLibrary.simpleMessage("启动/停止"),
    "action_tun": MessageLookupByLibrary.simpleMessage("虚拟网卡"),
    "action_view": MessageLookupByLibrary.simpleMessage("显示/隐藏"),
    "activeGoroutines": MessageLookupByLibrary.simpleMessage("Goroutines"),
    "add": MessageLookupByLibrary.simpleMessage("添加"),
    "addProfile": MessageLookupByLibrary.simpleMessage("添加配置"),
    "addRule": MessageLookupByLibrary.simpleMessage("添加规则"),
    "addTunnel": MessageLookupByLibrary.simpleMessage("添加转发"),
    "addedOriginRules": MessageLookupByLibrary.simpleMessage("附加到原始规则"),
    "address": MessageLookupByLibrary.simpleMessage("地址"),
    "addressHelp": MessageLookupByLibrary.simpleMessage("WebDAV 服务器地址"),
    "addressTip": MessageLookupByLibrary.simpleMessage("请输入有效的 WebDAV 地址"),
    "adminAutoLaunch": MessageLookupByLibrary.simpleMessage("管理员自启动"),
    "adminAutoLaunchDesc": MessageLookupByLibrary.simpleMessage("使用管理员模式开机自启动"),
    "advancedSettings": MessageLookupByLibrary.simpleMessage("进阶设置"),
    "ageKeyGenerateTitle": MessageLookupByLibrary.simpleMessage("Age Key 生成"),
    "ageKeyPairGeneratedSuccess": MessageLookupByLibrary.simpleMessage(
      "已生成 X25519 密钥对，请妥善保存",
    ),
    "agePrivateKeyLabel": MessageLookupByLibrary.simpleMessage("Age 私钥"),
    "agePrivateKeyRequired": MessageLookupByLibrary.simpleMessage(
      "请先输入正确的 Age 私钥",
    ),
    "agePublicKeyLabel": MessageLookupByLibrary.simpleMessage("Age 公钥"),
    "ageSecretKeyInvalidValidationDesc": MessageLookupByLibrary.simpleMessage(
      "请输入有效的 Age 私钥（必须以 AGE-SECRET-KEY- 开头）",
    ),
    "ageSecretKeyOptional": MessageLookupByLibrary.simpleMessage("Age 私钥（可选）"),
    "ago": MessageLookupByLibrary.simpleMessage("前"),
    "agree": MessageLookupByLibrary.simpleMessage("同意"),
    "allApps": MessageLookupByLibrary.simpleMessage("所有应用"),
    "allocatedMemory": MessageLookupByLibrary.simpleMessage("已分配"),
    "allowBypass": MessageLookupByLibrary.simpleMessage("允许绕过VPN"),
    "allowBypassDesc": MessageLookupByLibrary.simpleMessage("开启后部分应用可绕过 VPN"),
    "allowLan": MessageLookupByLibrary.simpleMessage("局域网代理"),
    "allowLanDesc": MessageLookupByLibrary.simpleMessage("允许通过局域网访问代理"),
    "alreadyInWhitelist": MessageLookupByLibrary.simpleMessage("当前应用已在白名单内"),
    "alwaysShowTitleBar": MessageLookupByLibrary.simpleMessage("标题按钮"),
    "alwaysShowTitleBarDesc": MessageLookupByLibrary.simpleMessage(
      "始终显示右上角的标题栏按钮",
    ),
    "app": MessageLookupByLibrary.simpleMessage("应用"),
    "appAccessControl": MessageLookupByLibrary.simpleMessage("应用访问控制"),
    "appDesc": MessageLookupByLibrary.simpleMessage("处理应用相关设置"),
    "application": MessageLookupByLibrary.simpleMessage("应用程序"),
    "applicationDesc": MessageLookupByLibrary.simpleMessage("修改应用程序设置"),
    "authorized": MessageLookupByLibrary.simpleMessage("已授权"),
    "auto": MessageLookupByLibrary.simpleMessage("自动"),
    "autoCheckUpdate": MessageLookupByLibrary.simpleMessage("自动检查更新"),
    "autoCheckUpdateDesc": MessageLookupByLibrary.simpleMessage("应用启动时自动检查更新"),
    "autoCloseConnections": MessageLookupByLibrary.simpleMessage("自动关闭连接"),
    "autoCloseConnectionsDesc": MessageLookupByLibrary.simpleMessage(
      "切换节点后自动关闭连接",
    ),
    "autoLaunch": MessageLookupByLibrary.simpleMessage("开机启动"),
    "autoLaunchDesc": MessageLookupByLibrary.simpleMessage("跟随系统自启动"),
    "autoRun": MessageLookupByLibrary.simpleMessage("自动连接"),
    "autoRunDesc": MessageLookupByLibrary.simpleMessage("应用打开后自动连接"),
    "autoScroll": MessageLookupByLibrary.simpleMessage("自动滚动"),
    "autoSetSystemDns": MessageLookupByLibrary.simpleMessage("自动设置系统 DNS"),
    "autoUpdate": MessageLookupByLibrary.simpleMessage("自动更新"),
    "autoUpdateInterval": MessageLookupByLibrary.simpleMessage("自动更新间隔（分钟）"),
    "back": MessageLookupByLibrary.simpleMessage("返回"),
    "backup": MessageLookupByLibrary.simpleMessage("备份"),
    "backupAndRecovery": MessageLookupByLibrary.simpleMessage("备份与恢复"),
    "backupAndRecoveryDesc": MessageLookupByLibrary.simpleMessage(
      "通过 WebDAV 或本地同步数据",
    ),
    "backupSuccess": MessageLookupByLibrary.simpleMessage("备份成功"),
    "basicConfig": MessageLookupByLibrary.simpleMessage("内核配置"),
    "basicConfigDesc": MessageLookupByLibrary.simpleMessage("全局修改内核配置"),
    "batteryOptimization": MessageLookupByLibrary.simpleMessage("电池优化"),
    "batteryOptimizationDesc": MessageLookupByLibrary.simpleMessage(
      "请求安卓电池优化白名单权限",
    ),
    "bind": MessageLookupByLibrary.simpleMessage("绑定"),
    "blacklist": MessageLookupByLibrary.simpleMessage("黑名单"),
    "blacklistMode": MessageLookupByLibrary.simpleMessage("黑名单模式"),
    "blockComment": MessageLookupByLibrary.simpleMessage("注释"),
    "bypassDomain": MessageLookupByLibrary.simpleMessage("排除域名"),
    "bypassDomainDesc": MessageLookupByLibrary.simpleMessage("仅在系统代理启用时生效"),
    "bypassPrivateRoute": MessageLookupByLibrary.simpleMessage("绕过私有网络"),
    "bypassPrivateRouteDesc": MessageLookupByLibrary.simpleMessage(
      "自动绕过私有网络 IP 地址",
    ),
    "cacheAlgorithm": MessageLookupByLibrary.simpleMessage("缓存算法"),
    "cacheCorrupt": MessageLookupByLibrary.simpleMessage("缓存已损坏，是否清空？"),
    "cameraPermissionDenied": MessageLookupByLibrary.simpleMessage("相机权限被拒绝"),
    "cameraPermissionDesc": MessageLookupByLibrary.simpleMessage(
      "扫描二维码需要相机权限，请在设置中授予相机权限。",
    ),
    "cancel": MessageLookupByLibrary.simpleMessage("取消"),
    "cancelFilterSystemApp": MessageLookupByLibrary.simpleMessage("取消过滤系统应用"),
    "cancelSelectAll": MessageLookupByLibrary.simpleMessage("取消全选"),
    "categoryAi": MessageLookupByLibrary.simpleMessage("AI"),
    "categoryAll": MessageLookupByLibrary.simpleMessage("全部"),
    "categoryChina": MessageLookupByLibrary.simpleMessage("国内直连"),
    "categoryCrypto": MessageLookupByLibrary.simpleMessage("加密货币"),
    "categoryDeveloper": MessageLookupByLibrary.simpleMessage("开发者"),
    "categoryGaming": MessageLookupByLibrary.simpleMessage("游戏中心"),
    "categorySocial": MessageLookupByLibrary.simpleMessage("社区平台"),
    "categoryStreaming": MessageLookupByLibrary.simpleMessage("流媒体"),
    "checkError": MessageLookupByLibrary.simpleMessage("检测失败"),
    "checkFailed": MessageLookupByLibrary.simpleMessage("Timeout"),
    "checkOrAddProfile": MessageLookupByLibrary.simpleMessage("请先添加配置"),
    "checkUpdate": MessageLookupByLibrary.simpleMessage("检查更新"),
    "checkUpdateError": MessageLookupByLibrary.simpleMessage("当前应用已经是最新版了"),
    "checking": MessageLookupByLibrary.simpleMessage("检测中..."),
    "circle": MessageLookupByLibrary.simpleMessage("圆环流转"),
    "clear": MessageLookupByLibrary.simpleMessage("清空"),
    "clearCacheDesc": MessageLookupByLibrary.simpleMessage(
      "是否需要清理 FakeIP & DNS 缓存？",
    ),
    "clearCacheTitle": MessageLookupByLibrary.simpleMessage("清理缓存"),
    "clearData": MessageLookupByLibrary.simpleMessage("清除数据"),
    "clearDataTipDesc": MessageLookupByLibrary.simpleMessage(
      "此操作将会重置应用程序, 请注意备份, 确定要继续吗？",
    ),
    "clearDataTipTitle": MessageLookupByLibrary.simpleMessage("危险操作"),
    "clipboard": MessageLookupByLibrary.simpleMessage("剪切板"),
    "clipboardDesc": MessageLookupByLibrary.simpleMessage("自动获取剪切板订阅链接"),
    "clipboardExport": MessageLookupByLibrary.simpleMessage("导出剪贴板"),
    "clipboardImport": MessageLookupByLibrary.simpleMessage("剪贴板导入"),
    "close": MessageLookupByLibrary.simpleMessage("关闭"),
    "closeAll": MessageLookupByLibrary.simpleMessage("关闭全部"),
    "color": MessageLookupByLibrary.simpleMessage("颜色"),
    "colorSchemes": MessageLookupByLibrary.simpleMessage("配色方案"),
    "columns": MessageLookupByLibrary.simpleMessage("列数"),
    "compatible": MessageLookupByLibrary.simpleMessage("兼容模式"),
    "compatibleDesc": MessageLookupByLibrary.simpleMessage(
      "开启将失去部分应用能力，获得全量的 Clash 支持",
    ),
    "concurrencyLimit": MessageLookupByLibrary.simpleMessage("并发限制"),
    "concurrencyLimitDesc": MessageLookupByLibrary.simpleMessage("延迟测试的最大并发数量"),
    "confirm": MessageLookupByLibrary.simpleMessage("确定"),
    "connection": MessageLookupByLibrary.simpleMessage("活跃连接"),
    "connections": MessageLookupByLibrary.simpleMessage("连接"),
    "connectionsDesc": MessageLookupByLibrary.simpleMessage("查看当前连接数据"),
    "connectionsSort": MessageLookupByLibrary.simpleMessage("连接排序"),
    "connectivity": MessageLookupByLibrary.simpleMessage("连通性："),
    "contactMe": MessageLookupByLibrary.simpleMessage("联系我"),
    "content": MessageLookupByLibrary.simpleMessage("内容"),
    "contentScheme": MessageLookupByLibrary.simpleMessage("内容主题"),
    "continent": MessageLookupByLibrary.simpleMessage("大洲"),
    "controlSecret": MessageLookupByLibrary.simpleMessage("控制密码"),
    "controlSecretDesc": MessageLookupByLibrary.simpleMessage(
      "RESTful API 的访问密码",
    ),
    "copiedPackageName": MessageLookupByLibrary.simpleMessage("已复制包名"),
    "copiedToClipboard": MessageLookupByLibrary.simpleMessage("已复制到剪贴板"),
    "copy": MessageLookupByLibrary.simpleMessage("复制"),
    "copyEnvVar": MessageLookupByLibrary.simpleMessage("复制环境变量"),
    "copyLink": MessageLookupByLibrary.simpleMessage("复制链接"),
    "copySuccess": MessageLookupByLibrary.simpleMessage("复制成功"),
    "core": MessageLookupByLibrary.simpleMessage("内核"),
    "coreConnected": MessageLookupByLibrary.simpleMessage("已连接"),
    "coreInfo": MessageLookupByLibrary.simpleMessage("内核信息"),
    "coreStatus": MessageLookupByLibrary.simpleMessage("内核负载详情"),
    "coreSuspended": MessageLookupByLibrary.simpleMessage("已挂起"),
    "country": MessageLookupByLibrary.simpleMessage("区域"),
    "countryOrRegion": MessageLookupByLibrary.simpleMessage("国家 / 地区"),
    "crashTest": MessageLookupByLibrary.simpleMessage("崩溃测试"),
    "create": MessageLookupByLibrary.simpleMessage("创建"),
    "creationTime": MessageLookupByLibrary.simpleMessage("创建时间"),
    "custom": MessageLookupByLibrary.simpleMessage("自定义"),
    "customDashboardTitle": MessageLookupByLibrary.simpleMessage("个性化标题"),
    "customScriptOptions": MessageLookupByLibrary.simpleMessage("自定义规则开关"),
    "customUrl": MessageLookupByLibrary.simpleMessage("自定义URL"),
    "cut": MessageLookupByLibrary.simpleMessage("剪切"),
    "dark": MessageLookupByLibrary.simpleMessage("深色"),
    "darkIcon": MessageLookupByLibrary.simpleMessage("深色图标"),
    "darkIconDesc": MessageLookupByLibrary.simpleMessage("手动切换深色系桌面 APP 图标"),
    "dashboard": MessageLookupByLibrary.simpleMessage("首页"),
    "days": m0,
    "defaultNameserver": MessageLookupByLibrary.simpleMessage("默认域名服务器"),
    "defaultNameserverDesc": MessageLookupByLibrary.simpleMessage(
      "用于解析 DNS 服务器",
    ),
    "defaultSort": MessageLookupByLibrary.simpleMessage("按默认排序"),
    "defaultText": MessageLookupByLibrary.simpleMessage("默认"),
    "delay": MessageLookupByLibrary.simpleMessage("延迟"),
    "delayAnimation": MessageLookupByLibrary.simpleMessage("延迟动画"),
    "delayAnimationDesc": MessageLookupByLibrary.simpleMessage("自定义测试过程中的动画显示"),
    "delaySort": MessageLookupByLibrary.simpleMessage("按延迟排序"),
    "delete": MessageLookupByLibrary.simpleMessage("删除"),
    "deleteMultipTip": m1,
    "deleteTip": m2,
    "deleteTunnel": MessageLookupByLibrary.simpleMessage("删除转发"),
    "desc": MessageLookupByLibrary.simpleMessage(
      "Bettbox 基于强大灵活的 Mihomo (Clash.Meta) 代理内核，致力于更好的体验，我们的愿景: Connecting Open Source and AI，Accelerating Innovation",
    ),
    "destination": MessageLookupByLibrary.simpleMessage("目标地址"),
    "destinationGeoIP": MessageLookupByLibrary.simpleMessage("目标地理定位"),
    "destinationIPASN": MessageLookupByLibrary.simpleMessage("目标 IP ASN"),
    "details": MessageLookupByLibrary.simpleMessage("详情"),
    "detectionTip": MessageLookupByLibrary.simpleMessage("依赖第三方 API，仅供参考"),
    "developerMode": MessageLookupByLibrary.simpleMessage("开发者模式"),
    "developerModeEnableTip": MessageLookupByLibrary.simpleMessage("开发者模式已启用。"),
    "dialerIp4pConvert": MessageLookupByLibrary.simpleMessage("启用拨号 IP4P 地址转换"),
    "dialerIp4pConvertDesc": MessageLookupByLibrary.simpleMessage(
      "启用拨号器的 IP4P 地址转换功能",
    ),
    "direct": MessageLookupByLibrary.simpleMessage("直连"),
    "directNameserver": MessageLookupByLibrary.simpleMessage("直连域名服务器"),
    "directNameserverDesc": MessageLookupByLibrary.simpleMessage("用于解析直连出口的域名"),
    "directNameserverFollowPolicy": MessageLookupByLibrary.simpleMessage(
      "直连DNS遵循规则",
    ),
    "disableQuic": MessageLookupByLibrary.simpleMessage("禁用QUIC"),
    "disableQuicDesc": MessageLookupByLibrary.simpleMessage(
      "禁用 QUIC 以解决特定网络问题",
    ),
    "disclaimer": MessageLookupByLibrary.simpleMessage("免责声明"),
    "disclaimerDesc": MessageLookupByLibrary.simpleMessage(
      "本软件为开源免费软件，仅供学习交流等非商业性质的个人测试使用，代理服务商的行为均与本软件无关，同意声明代表您已完全知晓并确认了这一点，如不同意，请选择退出！",
    ),
    "discoverNewVersion": MessageLookupByLibrary.simpleMessage("发现新版本"),
    "discovery": MessageLookupByLibrary.simpleMessage("发现新版本"),
    "dnsDesc": MessageLookupByLibrary.simpleMessage("更新DNS相关设置"),
    "dnsHijack": MessageLookupByLibrary.simpleMessage("DNS 劫持"),
    "dnsHijackDesc": MessageLookupByLibrary.simpleMessage("将解析导入内部 DNS 模块"),
    "dnsMode": MessageLookupByLibrary.simpleMessage("DNS模式"),
    "doYouWantToPass": MessageLookupByLibrary.simpleMessage("是否要通过"),
    "domain": MessageLookupByLibrary.simpleMessage("组织 / 域名"),
    "doubleBounce": MessageLookupByLibrary.simpleMessage("双重弹奏"),
    "download": MessageLookupByLibrary.simpleMessage("下载"),
    "dozeSuspend": MessageLookupByLibrary.simpleMessage("休眠支持"),
    "dozeSuspendDesc": MessageLookupByLibrary.simpleMessage(
      "开启后同步系统 Doze 休眠模式",
    ),
    "edit": MessageLookupByLibrary.simpleMessage("编辑"),
    "editTunnel": MessageLookupByLibrary.simpleMessage("编辑转发"),
    "emptyTip": m3,
    "enableCrashReport": MessageLookupByLibrary.simpleMessage("应用崩溃分析"),
    "enableCrashReportDesc": MessageLookupByLibrary.simpleMessage(
      "必要时上传应用崩溃日志",
    ),
    "enableOverride": MessageLookupByLibrary.simpleMessage("启用覆写"),
    "enableTraySpeed": MessageLookupByLibrary.simpleMessage("网速显示"),
    "enableTraySpeedDesc": MessageLookupByLibrary.simpleMessage(
      "在菜单栏显示上传和下载速率",
    ),
    "endpointIndependentNat": MessageLookupByLibrary.simpleMessage("NAT增强"),
    "endpointIndependentNatConfirmDesc": MessageLookupByLibrary.simpleMessage(
      "启用 Endpoint-Independent NAT 功能，性能可能会略有下降，此功能仅建议您在必要且熟悉的情况下开启",
    ),
    "endpointIndependentNatDesc": MessageLookupByLibrary.simpleMessage(
      "优化 UDP/P2P 应用体验",
    ),
    "entries": MessageLookupByLibrary.simpleMessage("个条目"),
    "exclude": MessageLookupByLibrary.simpleMessage("后台隐藏"),
    "excludeChina": MessageLookupByLibrary.simpleMessage("排除国内"),
    "excludeChinaDesc": MessageLookupByLibrary.simpleMessage(
      "放行中国 QUIC 流量而非全部禁用",
    ),
    "excludeDesc": MessageLookupByLibrary.simpleMessage("从最近任务中隐藏应用"),
    "existsTip": m4,
    "exit": MessageLookupByLibrary.simpleMessage("退出"),
    "expand": MessageLookupByLibrary.simpleMessage("标准"),
    "experimental": MessageLookupByLibrary.simpleMessage("Experimental"),
    "experimentalDesc": MessageLookupByLibrary.simpleMessage("实验性配置请谨慎使用"),
    "expirationTime": MessageLookupByLibrary.simpleMessage("到期时间"),
    "expired": MessageLookupByLibrary.simpleMessage("已过期"),
    "export": MessageLookupByLibrary.simpleMessage("导出"),
    "exportFile": MessageLookupByLibrary.simpleMessage("导出文件"),
    "exportLogs": MessageLookupByLibrary.simpleMessage("导出日志"),
    "exportSuccess": MessageLookupByLibrary.simpleMessage("导出成功"),
    "expressiveScheme": MessageLookupByLibrary.simpleMessage("表现力"),
    "externalController": MessageLookupByLibrary.simpleMessage("外部控制"),
    "externalControllerDesc": MessageLookupByLibrary.simpleMessage(
      "通过在线端口控制内核",
    ),
    "externalLink": MessageLookupByLibrary.simpleMessage("外部链接"),
    "externalResources": MessageLookupByLibrary.simpleMessage("外部资源"),
    "fadingCircle": MessageLookupByLibrary.simpleMessage("环影隐渐"),
    "fadingFour": MessageLookupByLibrary.simpleMessage("四方烁动"),
    "fakeIpFilterMode": MessageLookupByLibrary.simpleMessage("FakeIP过滤模式"),
    "fakeIpFilterModeDesc": MessageLookupByLibrary.simpleMessage(
      "指定 FakeIP 过滤模式",
    ),
    "fakeipFilter": MessageLookupByLibrary.simpleMessage("FakeIP 过滤列表"),
    "fakeipRange": MessageLookupByLibrary.simpleMessage("FakeIP 范围"),
    "fakeipRangeV6": MessageLookupByLibrary.simpleMessage("FakeIPv6范围"),
    "fakeipTtl": MessageLookupByLibrary.simpleMessage("FakeIP 有效时间"),
    "fallback": MessageLookupByLibrary.simpleMessage("Fallback"),
    "fallbackConcurrent": MessageLookupByLibrary.simpleMessage("Fallback并发"),
    "fallbackConcurrentDesc": MessageLookupByLibrary.simpleMessage(
      "使用默认 DNS 和 Fallback 同步查询",
    ),
    "fallbackDesc": MessageLookupByLibrary.simpleMessage("一般情况下使用境外 DNS"),
    "fallbackFilter": MessageLookupByLibrary.simpleMessage("Fallback过滤"),
    "fcmOptimization": MessageLookupByLibrary.simpleMessage("FCM优化"),
    "fcmOptimizationDesc": MessageLookupByLibrary.simpleMessage(
      "增强 FCM 直连时的网络稳定性",
    ),
    "fcmTip": MessageLookupByLibrary.simpleMessage(
      "FCM连接和支持取决于设备本身，显示结果仅供参考。因系统权限原因，您需要关闭网络中的\"允许绕过 VPN\"选项，以获得更加准确的结果",
    ),
    "fidelityScheme": MessageLookupByLibrary.simpleMessage("高保真"),
    "file": MessageLookupByLibrary.simpleMessage("文件"),
    "fileDesc": MessageLookupByLibrary.simpleMessage("直接上传配置文件"),
    "fileIsUpdate": MessageLookupByLibrary.simpleMessage("文件有修改，是否保存修改"),
    "filterSystemApp": MessageLookupByLibrary.simpleMessage("过滤系统应用"),
    "findProcessMode": MessageLookupByLibrary.simpleMessage("查找进程"),
    "findProcessModeDesc": MessageLookupByLibrary.simpleMessage("开启后可以匹配查找进程"),
    "flagged": MessageLookupByLibrary.simpleMessage("已标记"),
    "fontFamily": MessageLookupByLibrary.simpleMessage("字体"),
    "forceDnsMapping": MessageLookupByLibrary.simpleMessage("强制 DNS 映射"),
    "forceDnsMappingDesc": MessageLookupByLibrary.simpleMessage(
      "强制将 DNS 查询结果映射到连接",
    ),
    "forceDomain": MessageLookupByLibrary.simpleMessage("强制嗅探域名"),
    "forceGCDesc": MessageLookupByLibrary.simpleMessage(
      "是否进行强制内核垃圾回收？实验性功能，请谨慎使用",
    ),
    "forceGCTitle": MessageLookupByLibrary.simpleMessage("强制垃圾回收"),
    "formatError": MessageLookupByLibrary.simpleMessage("请检查格式是否正确"),
    "fourColumns": MessageLookupByLibrary.simpleMessage("四列"),
    "fruitSaladScheme": MessageLookupByLibrary.simpleMessage("果缤纷"),
    "general": MessageLookupByLibrary.simpleMessage("常规"),
    "generalDesc": MessageLookupByLibrary.simpleMessage("修改全局通用设置"),
    "generateFromPrivateKey": MessageLookupByLibrary.simpleMessage(
      "从 Age 私钥生成",
    ),
    "generateSecret": MessageLookupByLibrary.simpleMessage("生成"),
    "geoData": MessageLookupByLibrary.simpleMessage("地理数据"),
    "geodataLoader": MessageLookupByLibrary.simpleMessage("GEO 节能"),
    "geodataLoaderDesc": MessageLookupByLibrary.simpleMessage("使用 GEO 低内存加载器"),
    "geodataUse": MessageLookupByLibrary.simpleMessage("GEO加载"),
    "geoipCode": MessageLookupByLibrary.simpleMessage("GeoIP 代码"),
    "getOriginRules": MessageLookupByLibrary.simpleMessage("获取原始规则"),
    "global": MessageLookupByLibrary.simpleMessage("全局"),
    "go": MessageLookupByLibrary.simpleMessage("前往"),
    "goDownload": MessageLookupByLibrary.simpleMessage("前往下载"),
    "harmonyFont": MessageLookupByLibrary.simpleMessage("字体修复"),
    "harmonyFontDesc": MessageLookupByLibrary.simpleMessage("使用内置字体解决显示异常问题"),
    "hasCacheChange": MessageLookupByLibrary.simpleMessage("是否缓存修改"),
    "healthCheckTimeout": MessageLookupByLibrary.simpleMessage("超时时间"),
    "healthCheckTimeoutDesc": MessageLookupByLibrary.simpleMessage(
      "节点健康检查超时时间",
    ),
    "heapObjects": MessageLookupByLibrary.simpleMessage("Objects"),
    "highPriority": MessageLookupByLibrary.simpleMessage("高优先级"),
    "highPriorityDesc": MessageLookupByLibrary.simpleMessage("提升主程序和内核进程的优先级"),
    "highRefreshRate": MessageLookupByLibrary.simpleMessage("高刷新率"),
    "highRefreshRateDesc": MessageLookupByLibrary.simpleMessage("启用设备最高刷新率支持"),
    "host": MessageLookupByLibrary.simpleMessage("主机"),
    "hostsDesc": MessageLookupByLibrary.simpleMessage("追加当前配置 Hosts"),
    "hotkeyConflict": MessageLookupByLibrary.simpleMessage("快捷键冲突"),
    "hotkeyManagement": MessageLookupByLibrary.simpleMessage("快捷键管理"),
    "hotkeyManagementDesc": MessageLookupByLibrary.simpleMessage("使用键盘控制应用程序"),
    "hours": m5,
    "httpPortSniffer": MessageLookupByLibrary.simpleMessage("HTTP 端口嗅探"),
    "icmpForwarding": MessageLookupByLibrary.simpleMessage("ICMP转发"),
    "icmpForwardingDesc": MessageLookupByLibrary.simpleMessage(
      "开启后将支持 ICMP Ping",
    ),
    "icon": MessageLookupByLibrary.simpleMessage("图片"),
    "iconConfiguration": MessageLookupByLibrary.simpleMessage("图片配置"),
    "iconStyle": MessageLookupByLibrary.simpleMessage("图标样式"),
    "import": MessageLookupByLibrary.simpleMessage("导入"),
    "importFailed": MessageLookupByLibrary.simpleMessage("导入失败"),
    "importFile": MessageLookupByLibrary.simpleMessage("通过文件导入"),
    "importFromCode": MessageLookupByLibrary.simpleMessage("通过代码导入"),
    "importFromURL": MessageLookupByLibrary.simpleMessage("从 URL 导入"),
    "importUrl": MessageLookupByLibrary.simpleMessage("通过 URL 导入"),
    "infiniteTime": MessageLookupByLibrary.simpleMessage("长期有效"),
    "init": MessageLookupByLibrary.simpleMessage("初始化"),
    "inputCorrectHotkey": MessageLookupByLibrary.simpleMessage("请输入正确的快捷键"),
    "installTime": MessageLookupByLibrary.simpleMessage("安装时间"),
    "intelligentSelected": MessageLookupByLibrary.simpleMessage("智能选择"),
    "internet": MessageLookupByLibrary.simpleMessage("互联网"),
    "interval": MessageLookupByLibrary.simpleMessage("间隔"),
    "intranetIP": MessageLookupByLibrary.simpleMessage("内网 IP"),
    "invalidIpFormat": MessageLookupByLibrary.simpleMessage("无效的 IP 或 CIDR 格式"),
    "ipAddress": MessageLookupByLibrary.simpleMessage("IP 地址"),
    "ipClickBehavior": MessageLookupByLibrary.simpleMessage("显示切换"),
    "ipPrivacyProtection": MessageLookupByLibrary.simpleMessage("隐藏 IP 显示"),
    "ipcidr": MessageLookupByLibrary.simpleMessage("IP / 掩码"),
    "ipv6Desc": MessageLookupByLibrary.simpleMessage("开启后将可以接收 IPv6 流量"),
    "ipv6InboundDesc": MessageLookupByLibrary.simpleMessage("允许 IPv6 入站"),
    "isp": MessageLookupByLibrary.simpleMessage("运营商"),
    "itemsCount": m6,
    "just": MessageLookupByLibrary.simpleMessage("刚刚"),
    "keepAliveIntervalDesc": MessageLookupByLibrary.simpleMessage("TCP 保持活动间隔"),
    "key": MessageLookupByLibrary.simpleMessage("键"),
    "language": MessageLookupByLibrary.simpleMessage("语言"),
    "lastEdit": MessageLookupByLibrary.simpleMessage("上次编辑"),
    "layout": MessageLookupByLibrary.simpleMessage("布局"),
    "leftClickBehavior": MessageLookupByLibrary.simpleMessage("左键点击"),
    "light": MessageLookupByLibrary.simpleMessage("浅色"),
    "limitedUnlock": MessageLookupByLibrary.simpleMessage("仅自制"),
    "lineWrap": MessageLookupByLibrary.simpleMessage("自动换行"),
    "list": MessageLookupByLibrary.simpleMessage("列表"),
    "listen": MessageLookupByLibrary.simpleMessage("监听"),
    "local": MessageLookupByLibrary.simpleMessage("本地"),
    "localBackupDesc": MessageLookupByLibrary.simpleMessage("备份数据到本地"),
    "localFile": MessageLookupByLibrary.simpleMessage("本地文件"),
    "localRecoveryDesc": MessageLookupByLibrary.simpleMessage("通过文件恢复数据"),
    "localRulesAction": MessageLookupByLibrary.simpleMessage("动作"),
    "localRulesActionDirect": MessageLookupByLibrary.simpleMessage("直连"),
    "localRulesActionProxy": MessageLookupByLibrary.simpleMessage("代理"),
    "localRulesActionReject": MessageLookupByLibrary.simpleMessage("拒绝"),
    "localRulesAddRule": MessageLookupByLibrary.simpleMessage("添加规则"),
    "localRulesAdded": m7,
    "localRulesAllSynced": m8,
    "localRulesAlsoAffects": m9,
    "localRulesAlsoAffectsNote": MessageLookupByLibrary.simpleMessage(
      "这组规则在主控上按账号存一份，这些订阅也挂着它，会一起更新",
    ),
    "localRulesCancel": MessageLookupByLibrary.simpleMessage("取消"),
    "localRulesCantSync": MessageLookupByLibrary.simpleMessage("不能同步"),
    "localRulesChooseGroup": MessageLookupByLibrary.simpleMessage("指定代理组"),
    "localRulesConfirm": m10,
    "localRulesCountAdd": MessageLookupByLibrary.simpleMessage("新增"),
    "localRulesCountSkip": MessageLookupByLibrary.simpleMessage("跳过"),
    "localRulesCountUnchanged": MessageLookupByLibrary.simpleMessage("已经一样"),
    "localRulesCountUpdate": MessageLookupByLibrary.simpleMessage("更新去向"),
    "localRulesCurrent": MessageLookupByLibrary.simpleMessage("当前规则"),
    "localRulesCurrentSubscription": m11,
    "localRulesDelete": MessageLookupByLibrary.simpleMessage("删除"),
    "localRulesDeleteRule": MessageLookupByLibrary.simpleMessage("删除规则"),
    "localRulesDestination": MessageLookupByLibrary.simpleMessage("写到哪里"),
    "localRulesDomainNote": MessageLookupByLibrary.simpleMessage(
      "只匹配这一个域名（DOMAIN）",
    ),
    "localRulesDone": MessageLookupByLibrary.simpleMessage("完成"),
    "localRulesEditRule": MessageLookupByLibrary.simpleMessage("编辑规则"),
    "localRulesEmpty": MessageLookupByLibrary.simpleMessage("尚未添加"),
    "localRulesExpired": MessageLookupByLibrary.simpleMessage("登录已过期，重新登录后再试"),
    "localRulesFollowMain": m12,
    "localRulesGroupMissing": m13,
    "localRulesGroupNote": MessageLookupByLibrary.simpleMessage(
      "跟随主代理组：订阅里兜底规则指向的那个组，换订阅后自动跟着变。指定的组不在当前订阅里时这条规则暂不生效。",
    ),
    "localRulesInputHint": MessageLookupByLibrary.simpleMessage(
      "域名或 IP，如 example.com",
    ),
    "localRulesInputIsIp": MessageLookupByLibrary.simpleMessage(
      "输入的是 IP，按 IP 匹配",
    ),
    "localRulesInputNote": MessageLookupByLibrary.simpleMessage(
      "可以直接粘贴网址，会去掉协议头、路径与端口。不支持通配符与网段。",
    ),
    "localRulesInvalidInput": MessageLookupByLibrary.simpleMessage(
      "格式不对：填域名或单个 IP，如 example.com、1.2.3.4（不支持通配符与网段）",
    ),
    "localRulesLimit": m14,
    "localRulesListNote": MessageLookupByLibrary.simpleMessage(
      "只在规则模式下生效，排在订阅规则之前；从上往下匹配，新加的在最前。「代理」可以跟随订阅的主代理组，也可以指定一个代理组；指定的组不在当前订阅里时这条暂不生效。连接中即时生效，已建立的连接不受影响。也可以在「动态」里点开一条连接直接设置。",
    ),
    "localRulesMatchDomain": MessageLookupByLibrary.simpleMessage("仅此域名"),
    "localRulesMatchIp": MessageLookupByLibrary.simpleMessage("IP"),
    "localRulesMatchSuffix": MessageLookupByLibrary.simpleMessage("含子域名"),
    "localRulesMatchType": MessageLookupByLibrary.simpleMessage("匹配方式"),
    "localRulesMissingMain": m15,
    "localRulesMissingNote": MessageLookupByLibrary.simpleMessage(
      "主控不会替你新建代理组。",
    ),
    "localRulesMissingSkip": MessageLookupByLibrary.simpleMessage("跳过这些规则"),
    "localRulesMissingTitle": MessageLookupByLibrary.simpleMessage(
      "指定的组主控那份里没有",
    ),
    "localRulesModeDirect": MessageLookupByLibrary.simpleMessage("直连"),
    "localRulesModeGlobal": MessageLookupByLibrary.simpleMessage("全局"),
    "localRulesNameSeparator": MessageLookupByLibrary.simpleMessage("、"),
    "localRulesNeedLogin": MessageLookupByLibrary.simpleMessage("登录主控后才能同步"),
    "localRulesNoGroup": MessageLookupByLibrary.simpleMessage("无代理组"),
    "localRulesNoGroupInactive": MessageLookupByLibrary.simpleMessage(
      "当前订阅没有代理组，暂不生效",
    ),
    "localRulesNoSubKey": MessageLookupByLibrary.simpleMessage(
      "这份订阅没有带订阅标识：刷新一次订阅再试；仍然没有说明主控版本太旧",
    ),
    "localRulesNoSubscription": MessageLookupByLibrary.simpleMessage(
      "当前没有在用的订阅",
    ),
    "localRulesNone": MessageLookupByLibrary.simpleMessage("还没有本地规则，按订阅规则分流"),
    "localRulesNotInSubscription": m16,
    "localRulesNotOwnPanel": MessageLookupByLibrary.simpleMessage(
      "当前在用的不是登录的这台主控的订阅",
    ),
    "localRulesNotSynced": MessageLookupByLibrary.simpleMessage("未同步"),
    "localRulesNothingToSync": MessageLookupByLibrary.simpleMessage("没有要同步的改动"),
    "localRulesOk": MessageLookupByLibrary.simpleMessage("好"),
    "localRulesOtherMode": m17,
    "localRulesOutcomeMissing": m18,
    "localRulesOutcomeRejected": MessageLookupByLibrary.simpleMessage(
      "主控不接受这条规则，跳过",
    ),
    "localRulesOutcomeSkipped": m19,
    "localRulesPending": m20,
    "localRulesPreviewing": MessageLookupByLibrary.simpleMessage("正在向主控预览…"),
    "localRulesProxyGroup": MessageLookupByLibrary.simpleMessage("代理组"),
    "localRulesProxyVia": m21,
    "localRulesRejected": m22,
    "localRulesRemoteTotal": m23,
    "localRulesRemoveLocalOnly": MessageLookupByLibrary.simpleMessage("只删本机"),
    "localRulesRemoveRemoteConfirm": MessageLookupByLibrary.simpleMessage(
      "从主控删掉",
    ),
    "localRulesRemoveRemoteFailed": MessageLookupByLibrary.simpleMessage(
      "没能从主控删掉",
    ),
    "localRulesRemoveRemoteNote": MessageLookupByLibrary.simpleMessage(
      "不删的话，订阅里仍会带着这条规则。",
    ),
    "localRulesRemoveRemoteTitle": m24,
    "localRulesRetry": MessageLookupByLibrary.simpleMessage("重试"),
    "localRulesRouteDomain": MessageLookupByLibrary.simpleMessage("这个域名走"),
    "localRulesRouteIp": MessageLookupByLibrary.simpleMessage("这个 IP 走"),
    "localRulesRuleModeNote": MessageLookupByLibrary.simpleMessage(
      "只在规则模式下生效，优先于订阅规则；之后的新连接起生效。",
    ),
    "localRulesRulesCount": m25,
    "localRulesSave": MessageLookupByLibrary.simpleMessage("保存"),
    "localRulesSuffixNote": MessageLookupByLibrary.simpleMessage(
      "example.com 与它的所有子域名（DOMAIN-SUFFIX）",
    ),
    "localRulesSumAdd": m26,
    "localRulesSumRemove": m27,
    "localRulesSumSkip": m28,
    "localRulesSumTemplateAlso": m29,
    "localRulesSumTemplateOnly": m30,
    "localRulesSumUpdate": m31,
    "localRulesSyncEntry": MessageLookupByLibrary.simpleMessage("同步到主控…"),
    "localRulesSyncTitle": MessageLookupByLibrary.simpleMessage("同步到主控"),
    "localRulesSynced": MessageLookupByLibrary.simpleMessage("已同步"),
    "localRulesSyncedNote": MessageLookupByLibrary.simpleMessage(
      "主控会更新订阅，在线的客户端稍后自动换上新配置。",
    ),
    "localRulesSyncedTitle": MessageLookupByLibrary.simpleMessage("已同步到主控"),
    "localRulesTemplate": MessageLookupByLibrary.simpleMessage("模板"),
    "localRulesTemplateAdminNote": MessageLookupByLibrary.simpleMessage(
      "你是管理员，这份订阅关联了这个模板：用它的订阅都会带上这些规则",
    ),
    "localRulesTemplateAdminNoteSkipped": m32,
    "localRulesTemplateNamed": m33,
    "localRulesTemplateOnlyNote": MessageLookupByLibrary.simpleMessage(
      "规则只写进这个模板：用它的订阅都会带上这些规则",
    ),
    "localRulesThisSync": MessageLookupByLibrary.simpleMessage("这次同步"),
    "localRulesTitle": MessageLookupByLibrary.simpleMessage("本地规则"),
    "localRulesUnavailableNow": MessageLookupByLibrary.simpleMessage(
      "现在连不上主控的这份订阅",
    ),
    "localRulesUnparseable": MessageLookupByLibrary.simpleMessage("主控应答无法解析"),
    "localRulesUnreachable": MessageLookupByLibrary.simpleMessage("连不上主控"),
    "localRulesUnsupported": MessageLookupByLibrary.simpleMessage(
      "这台主控还不支持同步本地规则，请先更新主控",
    ),
    "localRulesUploadNote": MessageLookupByLibrary.simpleMessage(
      "只上传：把本机的规则写进当前订阅（管理员在订阅关联了模板时同时写进模板），按域名合并，别的设备传的保留。先预览、确认后才写入。",
    ),
    "localRulesWriteNote": MessageLookupByLibrary.simpleMessage(
      "写入后主控会更新订阅，在线的客户端（包括这台）稍后自动换上新配置。本机的规则仍然保留。",
    ),
    "locate": MessageLookupByLibrary.simpleMessage("定位"),
    "log": MessageLookupByLibrary.simpleMessage("日志"),
    "logLevel": MessageLookupByLibrary.simpleMessage("日志等级"),
    "logcat": MessageLookupByLibrary.simpleMessage("日志捕获"),
    "logcatDesc": MessageLookupByLibrary.simpleMessage("开启后将会显示日志入口"),
    "logs": MessageLookupByLibrary.simpleMessage("日志"),
    "logsDesc": MessageLookupByLibrary.simpleMessage("查看日志捕获记录"),
    "logsTest": MessageLookupByLibrary.simpleMessage("日志测试"),
    "loopback": MessageLookupByLibrary.simpleMessage("回环解锁工具"),
    "loopbackDesc": MessageLookupByLibrary.simpleMessage("用于 UWP 回环解锁"),
    "loose": MessageLookupByLibrary.simpleMessage("宽松"),
    "manualRefreshIp": MessageLookupByLibrary.simpleMessage("重新获取 IP"),
    "maximize": MessageLookupByLibrary.simpleMessage("最大化"),
    "mediaUnlock": MessageLookupByLibrary.simpleMessage("连通性测试"),
    "mediaUnlockColorfulIcons": MessageLookupByLibrary.simpleMessage(
      "默认显示彩色 ICON 图标",
    ),
    "mediaUnlockDetails": MessageLookupByLibrary.simpleMessage("连通性测试详情"),
    "mediaUnlockDisplaySettings": MessageLookupByLibrary.simpleMessage("显示设置"),
    "mediaUnlockExtraDetails": MessageLookupByLibrary.simpleMessage(
      "返回更多 IP 详细信息",
    ),
    "mediaUnlockMiscSettings": MessageLookupByLibrary.simpleMessage("杂项设置"),
    "mediaUnlockPinnedSettingsDesc": MessageLookupByLibrary.simpleMessage(
      "可选 4 个在小部件常驻展示的项目",
    ),
    "mediaUnlockRefreshByCategory": MessageLookupByLibrary.simpleMessage(
      "根据当前分组状态局部刷新",
    ),
    "mediaUnlockRefreshOnNodeChange": MessageLookupByLibrary.simpleMessage(
      "节点变化时自动刷新检测",
    ),
    "mediaUnlockSelectLimit": MessageLookupByLibrary.simpleMessage(
      "最多只能选择 4 个项目",
    ),
    "mediaUnlocked": MessageLookupByLibrary.simpleMessage("已解锁"),
    "memoryAndRuntime": MessageLookupByLibrary.simpleMessage("内存与运行时"),
    "memoryInfo": MessageLookupByLibrary.simpleMessage("内存信息"),
    "memoryInfoDesc": MessageLookupByLibrary.simpleMessage(
      "当前内存信息数值显示为内核运行时的动态堆栈内存占用，非完整 App 内存统计，仅供参考。",
    ),
    "meowNest": MessageLookupByLibrary.simpleMessage("喵窝"),
    "meshCopyAddress": MessageLookupByLibrary.simpleMessage("复制地址"),
    "meshDeviceAddress": MessageLookupByLibrary.simpleMessage("地址"),
    "meshDeviceDetails": MessageLookupByLibrary.simpleMessage("设备详情"),
    "meshDeviceLastHandshake": MessageLookupByLibrary.simpleMessage("最近握手"),
    "meshDevicePath": MessageLookupByLibrary.simpleMessage("路径"),
    "meshDevicePeerView": MessageLookupByLibrary.simpleMessage("主控记录"),
    "meshDevicePeerViewNote": MessageLookupByLibrary.simpleMessage(
      "主控汇总的两端上报（对端视角）",
    ),
    "meshDeviceTraffic": MessageLookupByLibrary.simpleMessage("流量"),
    "meshJustNow": MessageLookupByLibrary.simpleMessage("刚刚"),
    "meshMinutesAgo": m34,
    "meshNoRecord": MessageLookupByLibrary.simpleMessage("没有记录"),
    "meshNone": MessageLookupByLibrary.simpleMessage("还没有"),
    "meshNotInEngine": MessageLookupByLibrary.simpleMessage("本机暂时没有到它的连接"),
    "meshOffline": MessageLookupByLibrary.simpleMessage("离线"),
    "meshOtherUser": MessageLookupByLibrary.simpleMessage("其他用户"),
    "meshPathDirect": MessageLookupByLibrary.simpleMessage("直连"),
    "meshPathIdle": MessageLookupByLibrary.simpleMessage("空闲"),
    "meshPathViaDerp": m35,
    "meshPathViaDerpPlain": MessageLookupByLibrary.simpleMessage("经中继服务器"),
    "meshPathViaDeviceRelay": MessageLookupByLibrary.simpleMessage("经设备中继"),
    "meshPathViaRelay": m36,
    "meshPathViaRelayOther": m37,
    "meshRelayAddEndpoint": MessageLookupByLibrary.simpleMessage("添加地址"),
    "meshRelayDdns": MessageLookupByLibrary.simpleMessage("DDNS 域名"),
    "meshRelayDdnsNote": MessageLookupByLibrary.simpleMessage(
      "家里 IP 会变时填写，中继设备每 5 分钟解析一次",
    ),
    "meshRelayEndpoints": MessageLookupByLibrary.simpleMessage("静态地址"),
    "meshRelayEndpointsNote": MessageLookupByLibrary.simpleMessage(
      "做了端口映射、或探测不到公网地址时填写，写成公网 IP:端口（IPv6 加方括号），最多 4 个",
    ),
    "meshRelayErrDeviceNotFound": MessageLookupByLibrary.simpleMessage(
      "设备不存在或已删除，已刷新设备列表",
    ),
    "meshRelayErrDisabled": MessageLookupByLibrary.simpleMessage("管理员关闭了设备中继"),
    "meshRelayErrInvalidDdns": MessageLookupByLibrary.simpleMessage(
      "DDNS 域名格式不对",
    ),
    "meshRelayErrInvalidEndpoint": MessageLookupByLibrary.simpleMessage(
      "静态地址要写成公网 IP:端口（IPv6 加方括号），不能是私网或喵窝地址，最多 4 个",
    ),
    "meshRelayErrInvalidPort": MessageLookupByLibrary.simpleMessage(
      "端口要在 1024–65535 之间",
    ),
    "meshRelayErrInvalidRequest": MessageLookupByLibrary.simpleMessage("请求无效"),
    "meshRelayErrRateLimited": MessageLookupByLibrary.simpleMessage(
      "操作太频繁，稍后再试",
    ),
    "meshRelayErrShareNotAllowed": MessageLookupByLibrary.simpleMessage(
      "只有管理员能共享给所有成员，已改回仅本账号",
    ),
    "meshRelayNoSessions": MessageLookupByLibrary.simpleMessage("现在没有经它中继的连接"),
    "meshRelayNotCapable": MessageLookupByLibrary.simpleMessage(
      "这台设备没有上报过中继能力（要 OpenWrt / 飞牛 / Docker 上的新版 MeowX），开不了中继",
    ),
    "meshRelayPendingStuck": MessageLookupByLibrary.simpleMessage(
      "设备未响应，确认已安装新版 MeowX 并在线",
    ),
    "meshRelayPort": MessageLookupByLibrary.simpleMessage("UDP 端口"),
    "meshRelayPortForward": m38,
    "meshRelayPortNote": MessageLookupByLibrary.simpleMessage(
      "1024–65535，缺省 40000",
    ),
    "meshRelaySave": MessageLookupByLibrary.simpleMessage("保存"),
    "meshRelaySaved": MessageLookupByLibrary.simpleMessage("已保存"),
    "meshRelaySessions": MessageLookupByLibrary.simpleMessage("正在经它中继"),
    "meshRelaySettings": MessageLookupByLibrary.simpleMessage("中继设置"),
    "meshRelaySettingsNote": MessageLookupByLibrary.simpleMessage(
      "打不通直连的设备可以经它转发，比中继服务器快",
    ),
    "meshRelayShare": MessageLookupByLibrary.simpleMessage("共享范围"),
    "meshRelayShareAll": MessageLookupByLibrary.simpleMessage("所有成员"),
    "meshRelayShareSelf": MessageLookupByLibrary.simpleMessage("仅本账号"),
    "meshRelayStateActive": MessageLookupByLibrary.simpleMessage("正在工作"),
    "meshRelayStateDisabled": MessageLookupByLibrary.simpleMessage("未开启"),
    "meshRelayStateError": MessageLookupByLibrary.simpleMessage("出错"),
    "meshRelayStateOffline": MessageLookupByLibrary.simpleMessage("设备离线"),
    "meshRelayStatePending": MessageLookupByLibrary.simpleMessage("等待设备响应"),
    "meshRelayStateVersionTooOld": MessageLookupByLibrary.simpleMessage(
      "tailscale 版本过低",
    ),
    "meshRelayStatus": MessageLookupByLibrary.simpleMessage("状态"),
    "meshRelaySwitch": MessageLookupByLibrary.simpleMessage("作为喵窝中继"),
    "meshRelayTag": MessageLookupByLibrary.simpleMessage("中继"),
    "meshRelayUnmatched": m39,
    "meshRelayVersion": m40,
    "meshReportedByBoth": MessageLookupByLibrary.simpleMessage("两端都报了"),
    "meshReportedByOne": m41,
    "meshViaBadge": MessageLookupByLibrary.simpleMessage("经喵窝连接"),
    "meshViaConnectTo": MessageLookupByLibrary.simpleMessage("连到"),
    "meshViaDerpRegion": m42,
    "meshViaFooter": MessageLookupByLibrary.simpleMessage(
      "白名单服务器节点走喵窝，不占服务器的 IP 白名单名额",
    ),
    "meshViaIdleNote": MessageLookupByLibrary.simpleMessage(
      "有流量时先经中继服务器，同时尝试直连或设备中继",
    ),
    "meshViaNotInList": MessageLookupByLibrary.simpleMessage("喵窝设备列表里没有这台服务器"),
    "meshViaNotRunning": MessageLookupByLibrary.simpleMessage("喵窝没有连着"),
    "meshViaPanelRecord": m43,
    "meshViaPeerAddr": m44,
    "meshViaRelayAddr": m45,
    "messageTest": MessageLookupByLibrary.simpleMessage("消息测试"),
    "messageTestTip": MessageLookupByLibrary.simpleMessage("这是一条消息。"),
    "min": MessageLookupByLibrary.simpleMessage("最小"),
    "minimize": MessageLookupByLibrary.simpleMessage("最小化"),
    "minimizeOnExit": MessageLookupByLibrary.simpleMessage("退出最小化"),
    "minimizeOnExitDesc": MessageLookupByLibrary.simpleMessage("修改系统默认退出事件"),
    "minutes": m46,
    "mixedPort": MessageLookupByLibrary.simpleMessage("混合端口"),
    "mode": MessageLookupByLibrary.simpleMessage("模式"),
    "monochromeScheme": MessageLookupByLibrary.simpleMessage("单色"),
    "months": m47,
    "more": MessageLookupByLibrary.simpleMessage("查看"),
    "moreIpInfo": MessageLookupByLibrary.simpleMessage("更多 IP 信息"),
    "name": MessageLookupByLibrary.simpleMessage("名称"),
    "nameSort": MessageLookupByLibrary.simpleMessage("按名称排序"),
    "nameserver": MessageLookupByLibrary.simpleMessage("域名服务器"),
    "nameserverDesc": MessageLookupByLibrary.simpleMessage("用于解析域名"),
    "nameserverPolicy": MessageLookupByLibrary.simpleMessage("域名服务器策略"),
    "nameserverPolicyDesc": MessageLookupByLibrary.simpleMessage("指定对应域名服务器策略"),
    "navBarHapticFeedback": MessageLookupByLibrary.simpleMessage("触感反馈"),
    "navBarHapticFeedbackDesc": MessageLookupByLibrary.simpleMessage(
      "底部导航栏切换震动反馈",
    ),
    "navConnections": MessageLookupByLibrary.simpleMessage("连接"),
    "navTools": MessageLookupByLibrary.simpleMessage("更多"),
    "network": MessageLookupByLibrary.simpleMessage("网络"),
    "networkDesc": MessageLookupByLibrary.simpleMessage("修改网络相关设置"),
    "networkDetection": MessageLookupByLibrary.simpleMessage("网络检测"),
    "networkErrorRetryLater": MessageLookupByLibrary.simpleMessage(
      "网络异常，请稍后再试",
    ),
    "networkFix": MessageLookupByLibrary.simpleMessage("网络修复"),
    "networkFixDesc": MessageLookupByLibrary.simpleMessage("修复系统网络检测地球图标问题"),
    "networkMatch": MessageLookupByLibrary.simpleMessage("网络匹配"),
    "networkMatchHint": MessageLookupByLibrary.simpleMessage(
      "输入 IP、CIDR 或 Gateway:IP/CIDR",
    ),
    "networkSpeed": MessageLookupByLibrary.simpleMessage("网络速度"),
    "networkSpeedNotification": MessageLookupByLibrary.simpleMessage("网速通知"),
    "networkSpeedNotificationDesc": MessageLookupByLibrary.simpleMessage(
      "在通知栏显示网速和订阅信息",
    ),
    "networkType": MessageLookupByLibrary.simpleMessage("网络类型"),
    "neutralScheme": MessageLookupByLibrary.simpleMessage("中性"),
    "noAnimation": MessageLookupByLibrary.simpleMessage("默认"),
    "noData": MessageLookupByLibrary.simpleMessage("暂无数据"),
    "noHotKey": MessageLookupByLibrary.simpleMessage("暂无快捷键"),
    "noIcon": MessageLookupByLibrary.simpleMessage("无图标"),
    "noInfo": MessageLookupByLibrary.simpleMessage("暂无信息"),
    "noMoreInfoDesc": MessageLookupByLibrary.simpleMessage("暂无更多信息"),
    "noNetwork": MessageLookupByLibrary.simpleMessage("无网络"),
    "noNetworkApp": MessageLookupByLibrary.simpleMessage("无网络应用"),
    "noProxy": MessageLookupByLibrary.simpleMessage("暂无代理"),
    "noProxyDesc": MessageLookupByLibrary.simpleMessage("请创建配置或者添加有效配置文件"),
    "noResolve": MessageLookupByLibrary.simpleMessage("不解析 IP"),
    "noStatusAvailable": MessageLookupByLibrary.simpleMessage("未获取到状态"),
    "noUsageData": MessageLookupByLibrary.simpleMessage("无用量统计"),
    "nodeExclusion": MessageLookupByLibrary.simpleMessage("节点排除"),
    "nodeExclusionDesc": MessageLookupByLibrary.simpleMessage("排除所有匹配到的节点"),
    "nodeExclusionPlaceholder": MessageLookupByLibrary.simpleMessage(
      "HK|香港|🇭🇰",
    ),
    "none": MessageLookupByLibrary.simpleMessage("无"),
    "notRecommended": MessageLookupByLibrary.simpleMessage("不推荐"),
    "notSelectedTip": MessageLookupByLibrary.simpleMessage("当前代理组无法选中"),
    "notUnlocked": MessageLookupByLibrary.simpleMessage("未解锁"),
    "notificationHighPriority": MessageLookupByLibrary.simpleMessage("高优先级"),
    "notificationHighPriorityDesc": MessageLookupByLibrary.simpleMessage(
      "调整当前通知栏为前台高优先级",
    ),
    "notificationHighPriorityTip": MessageLookupByLibrary.simpleMessage(
      "高优先级通知在有些定制系统上可以缓解后台核心保活的问题，如果你的 VPN 服务当前运行正常，这个选项建议继续保持关闭，确定要开启吗",
    ),
    "ntp": MessageLookupByLibrary.simpleMessage("NTP"),
    "ntpDesc": MessageLookupByLibrary.simpleMessage("使用 NTP 时间服务"),
    "ntpInterval": MessageLookupByLibrary.simpleMessage("更新时间"),
    "ntpPort": MessageLookupByLibrary.simpleMessage("端口"),
    "ntpServer": MessageLookupByLibrary.simpleMessage("服务器"),
    "ntpStatus": MessageLookupByLibrary.simpleMessage("状态"),
    "ntpStatusDesc": MessageLookupByLibrary.simpleMessage("开启 NTP 时间服务"),
    "nullProfileDesc": MessageLookupByLibrary.simpleMessage("没有配置文件,请先添加配置文件"),
    "nullTip": m48,
    "numberTip": m49,
    "oneColumn": MessageLookupByLibrary.simpleMessage("一列"),
    "onlinePanel": MessageLookupByLibrary.simpleMessage("在线面板"),
    "onlyIcon": MessageLookupByLibrary.simpleMessage("仅图标"),
    "onlyOtherApps": MessageLookupByLibrary.simpleMessage("仅第三方应用"),
    "onlyStatisticsProxy": MessageLookupByLibrary.simpleMessage("代理流量统计"),
    "onlyStatisticsProxyDesc": MessageLookupByLibrary.simpleMessage(
      "开启后将只统计代理流量",
    ),
    "openDashboard": MessageLookupByLibrary.simpleMessage("打开 Zashboard"),
    "openSettings": MessageLookupByLibrary.simpleMessage("打开设置"),
    "operatorOrAsn": MessageLookupByLibrary.simpleMessage("归属 / ASN"),
    "options": MessageLookupByLibrary.simpleMessage("选项"),
    "other": MessageLookupByLibrary.simpleMessage("其他"),
    "otherContributors": MessageLookupByLibrary.simpleMessage("其他贡献者(随机排序)"),
    "otherSettings": MessageLookupByLibrary.simpleMessage("增强工具"),
    "otherSettingsDesc": MessageLookupByLibrary.simpleMessage("修改增强工具设置"),
    "outboundMode": MessageLookupByLibrary.simpleMessage("出站模式"),
    "override": MessageLookupByLibrary.simpleMessage("覆写"),
    "overrideDesc": MessageLookupByLibrary.simpleMessage("覆写代理相关配置"),
    "overrideDestination": MessageLookupByLibrary.simpleMessage("覆盖目标地址"),
    "overrideDestinationDesc": MessageLookupByLibrary.simpleMessage(
      "使用嗅探结果覆盖连接目标地址",
    ),
    "overrideDns": MessageLookupByLibrary.simpleMessage("覆写 DNS"),
    "overrideDnsDesc": MessageLookupByLibrary.simpleMessage(
      "开启后将覆盖配置中的 DNS 选项",
    ),
    "overrideExperimental": MessageLookupByLibrary.simpleMessage(
      "覆写Experimental",
    ),
    "overrideExperimentalDesc": MessageLookupByLibrary.simpleMessage(
      "开启后将覆盖配置中的实验性配置",
    ),
    "overrideInvalidTip": MessageLookupByLibrary.simpleMessage("在脚本模式下不生效"),
    "overrideNtp": MessageLookupByLibrary.simpleMessage("覆写 NTP"),
    "overrideNtpDesc": MessageLookupByLibrary.simpleMessage(
      "开启后将覆盖配置中的 NTP 选项",
    ),
    "overrideOriginRules": MessageLookupByLibrary.simpleMessage("覆盖原始规则"),
    "overrideSniffer": MessageLookupByLibrary.simpleMessage("覆写 Sniffer"),
    "overrideSnifferDesc": MessageLookupByLibrary.simpleMessage(
      "开启后将覆盖配置中的 Sniffer 选项",
    ),
    "overrideTestUrl": MessageLookupByLibrary.simpleMessage("覆盖配置"),
    "overrideTunnel": MessageLookupByLibrary.simpleMessage("覆写 Tunnel"),
    "overrideTunnelDesc": MessageLookupByLibrary.simpleMessage(
      "开启后将覆盖配置中的 Tunnel 选项",
    ),
    "packageListPermissionDenied": MessageLookupByLibrary.simpleMessage(
      "权限被拒绝。没有权限无法访问应用列表。",
    ),
    "packageListPermissionRequired": MessageLookupByLibrary.simpleMessage(
      "此功能需要访问已安装应用列表的权限。是否授予此权限？",
    ),
    "palette": MessageLookupByLibrary.simpleMessage("调色板"),
    "parsePureIp": MessageLookupByLibrary.simpleMessage("解析纯 IP 连接"),
    "parsePureIpDesc": MessageLookupByLibrary.simpleMessage("解析纯 IP 连接"),
    "password": MessageLookupByLibrary.simpleMessage("密码"),
    "paste": MessageLookupByLibrary.simpleMessage("粘贴"),
    "pin": MessageLookupByLibrary.simpleMessage("置顶"),
    "pleaseBindWebDAV": MessageLookupByLibrary.simpleMessage("请绑定 WebDAV"),
    "pleaseCloseSystemProxyFirst": MessageLookupByLibrary.simpleMessage(
      "请先关闭系统代理",
    ),
    "pleaseCloseTunFirst": MessageLookupByLibrary.simpleMessage("请先关闭虚拟网卡"),
    "pleaseEnterScriptName": MessageLookupByLibrary.simpleMessage("请输入脚本名称"),
    "pleaseInputAdminPassword": MessageLookupByLibrary.simpleMessage(
      "请输入管理员密码",
    ),
    "pleaseUploadFile": MessageLookupByLibrary.simpleMessage("请上传文件"),
    "pleaseUploadValidQrcode": MessageLookupByLibrary.simpleMessage(
      "请上传有效的二维码",
    ),
    "port": MessageLookupByLibrary.simpleMessage("端口"),
    "portConflictTip": MessageLookupByLibrary.simpleMessage("请输入不同的端口"),
    "portTip": m50,
    "powerSwitch": MessageLookupByLibrary.simpleMessage("启动开关"),
    "preferH3Desc": MessageLookupByLibrary.simpleMessage("优先使用 DoH 的 HTTP/3"),
    "pressKeyboard": MessageLookupByLibrary.simpleMessage("请按下按键"),
    "preview": MessageLookupByLibrary.simpleMessage("预览"),
    "privateIp": MessageLookupByLibrary.simpleMessage("私有 / 局域网 IP 地址"),
    "profile": MessageLookupByLibrary.simpleMessage("配置"),
    "profileAndRules": MessageLookupByLibrary.simpleMessage("配置文件规则"),
    "profileAutoUpdateIntervalInvalidValidationDesc":
        MessageLookupByLibrary.simpleMessage("请输入有效间隔时间格式"),
    "profileAutoUpdateIntervalNullValidationDesc":
        MessageLookupByLibrary.simpleMessage("请输入自动更新间隔时间"),
    "profileHasUpdate": MessageLookupByLibrary.simpleMessage(
      "配置文件已经修改，是否关闭自动更新？",
    ),
    "profileImportFailed": m51,
    "profileNameNullValidationDesc": MessageLookupByLibrary.simpleMessage(
      "请输入配置名称",
    ),
    "profileParseErrorDesc": MessageLookupByLibrary.simpleMessage("配置文件解析错误"),
    "profileUrlInvalidValidationDesc": MessageLookupByLibrary.simpleMessage(
      "请输入有效配置 URL",
    ),
    "profileUrlNullValidationDesc": MessageLookupByLibrary.simpleMessage(
      "请输入配置 URL",
    ),
    "profiles": MessageLookupByLibrary.simpleMessage("配置"),
    "profilesSort": MessageLookupByLibrary.simpleMessage("配置排序"),
    "progress": MessageLookupByLibrary.simpleMessage("进程"),
    "project": MessageLookupByLibrary.simpleMessage("项目"),
    "providers": MessageLookupByLibrary.simpleMessage("提供者"),
    "provinceAndCity": MessageLookupByLibrary.simpleMessage("省份 / 城市"),
    "proxies": MessageLookupByLibrary.simpleMessage("代理"),
    "proxiesCount": MessageLookupByLibrary.simpleMessage("代理节点"),
    "proxiesSetting": MessageLookupByLibrary.simpleMessage("代理设置"),
    "proxyChains": MessageLookupByLibrary.simpleMessage("代理链"),
    "proxyGroup": MessageLookupByLibrary.simpleMessage("代理组"),
    "proxyGroupsCount": MessageLookupByLibrary.simpleMessage("代理组"),
    "proxyNameserver": MessageLookupByLibrary.simpleMessage("代理域名服务器"),
    "proxyNameserverDesc": MessageLookupByLibrary.simpleMessage("用于解析代理节点的域名"),
    "proxyPort": MessageLookupByLibrary.simpleMessage("代理端口"),
    "proxyPortDesc": MessageLookupByLibrary.simpleMessage("设置 Clash 监听端口"),
    "proxyProviders": MessageLookupByLibrary.simpleMessage("代理提供者"),
    "proxyProvidersCount": MessageLookupByLibrary.simpleMessage("代理集"),
    "pulse": MessageLookupByLibrary.simpleMessage("脉冲律动"),
    "pureBlackMode": MessageLookupByLibrary.simpleMessage("纯黑模式"),
    "qrcode": MessageLookupByLibrary.simpleMessage("二维码"),
    "qrcodeDesc": MessageLookupByLibrary.simpleMessage("扫描二维码获取配置文件"),
    "quicGoDisableEcn": MessageLookupByLibrary.simpleMessage("禁用 QUIC 显式拥塞通知"),
    "quicGoDisableEcnDesc": MessageLookupByLibrary.simpleMessage(
      "禁用 QUIC 的显式拥塞通知功能",
    ),
    "quicGoDisableGso": MessageLookupByLibrary.simpleMessage("禁用 QUIC 通用分段卸载"),
    "quicGoDisableGsoDesc": MessageLookupByLibrary.simpleMessage(
      "禁用 QUIC 的通用分段卸载功能",
    ),
    "quicPortSniffer": MessageLookupByLibrary.simpleMessage("QUIC 端口嗅探"),
    "quickResponse": MessageLookupByLibrary.simpleMessage("快速响应"),
    "quickResponseDesc": MessageLookupByLibrary.simpleMessage("网络发生变化时主动断开连接"),
    "rainbowScheme": MessageLookupByLibrary.simpleMessage("彩虹"),
    "realTimeSpeed": MessageLookupByLibrary.simpleMessage("实时速度"),
    "reclaimableMemory": MessageLookupByLibrary.simpleMessage("可回收"),
    "recovery": MessageLookupByLibrary.simpleMessage("恢复"),
    "recoveryAll": MessageLookupByLibrary.simpleMessage("恢复所有数据"),
    "recoveryProfiles": MessageLookupByLibrary.simpleMessage("仅恢复配置文件"),
    "recoveryStrategy": MessageLookupByLibrary.simpleMessage("恢复策略"),
    "recoveryStrategy_compatible": MessageLookupByLibrary.simpleMessage("兼容"),
    "recoveryStrategy_override": MessageLookupByLibrary.simpleMessage("覆盖"),
    "recoverySuccess": MessageLookupByLibrary.simpleMessage("恢复成功"),
    "redirPort": MessageLookupByLibrary.simpleMessage("Redir端口"),
    "redo": MessageLookupByLibrary.simpleMessage("重做"),
    "refreshAppList": MessageLookupByLibrary.simpleMessage("刷新应用列表"),
    "refreshAppListConfirm": MessageLookupByLibrary.simpleMessage("是否刷新应用列表？"),
    "regExp": MessageLookupByLibrary.simpleMessage("正则"),
    "remote": MessageLookupByLibrary.simpleMessage("远程"),
    "remoteBackupDesc": MessageLookupByLibrary.simpleMessage("备份数据到 WebDAV"),
    "remoteDestination": MessageLookupByLibrary.simpleMessage("远程目标"),
    "remoteRecoveryDesc": MessageLookupByLibrary.simpleMessage(
      "通过 WebDAV 恢复数据",
    ),
    "remove": MessageLookupByLibrary.simpleMessage("移除"),
    "rename": MessageLookupByLibrary.simpleMessage("重命名"),
    "replace": MessageLookupByLibrary.simpleMessage("替换"),
    "replaceAll": MessageLookupByLibrary.simpleMessage("全部替换"),
    "request": MessageLookupByLibrary.simpleMessage("请求"),
    "requests": MessageLookupByLibrary.simpleMessage("请求"),
    "requestsDesc": MessageLookupByLibrary.simpleMessage("查看最近请求记录"),
    "reset": MessageLookupByLibrary.simpleMessage("重置"),
    "resetTip": MessageLookupByLibrary.simpleMessage("确定要重置吗?"),
    "resources": MessageLookupByLibrary.simpleMessage("资源"),
    "resourcesDesc": MessageLookupByLibrary.simpleMessage("外部资源相关信息"),
    "respectRules": MessageLookupByLibrary.simpleMessage("遵守规则"),
    "respectRulesDesc": MessageLookupByLibrary.simpleMessage("DNS 连接跟随 Rules"),
    "restart": MessageLookupByLibrary.simpleMessage("重启"),
    "restartApp": MessageLookupByLibrary.simpleMessage("重启软件"),
    "restartCoreDesc": MessageLookupByLibrary.simpleMessage("是否手动重启内核？"),
    "restartCoreTitle": MessageLookupByLibrary.simpleMessage("重启内核"),
    "restartTip": MessageLookupByLibrary.simpleMessage("重启 TUN 后生效"),
    "restore": MessageLookupByLibrary.simpleMessage("还原"),
    "retry": MessageLookupByLibrary.simpleMessage("重试"),
    "rightClickBehavior": MessageLookupByLibrary.simpleMessage("右键点击"),
    "rotatingCircle": MessageLookupByLibrary.simpleMessage("单圆自转"),
    "rule": MessageLookupByLibrary.simpleMessage("规则"),
    "ruleName": MessageLookupByLibrary.simpleMessage("规则名称"),
    "ruleProviders": MessageLookupByLibrary.simpleMessage("规则提供者"),
    "ruleProvidersCount": MessageLookupByLibrary.simpleMessage("规则集"),
    "ruleTarget": MessageLookupByLibrary.simpleMessage("规则目标"),
    "rulesCount": MessageLookupByLibrary.simpleMessage("路由规则"),
    "runTime": MessageLookupByLibrary.simpleMessage("启动时间"),
    "runtimeConfig": MessageLookupByLibrary.simpleMessage("运行时配置"),
    "save": MessageLookupByLibrary.simpleMessage("保存"),
    "saveChanges": MessageLookupByLibrary.simpleMessage("是否保存更改？"),
    "saveTip": MessageLookupByLibrary.simpleMessage("确定要保存吗？"),
    "script": MessageLookupByLibrary.simpleMessage("脚本"),
    "scriptDesc": MessageLookupByLibrary.simpleMessage("配置全局覆写脚本"),
    "search": MessageLookupByLibrary.simpleMessage("搜索"),
    "seconds": MessageLookupByLibrary.simpleMessage("秒"),
    "secretCopied": MessageLookupByLibrary.simpleMessage("密码已复制到剪贴板"),
    "selectAll": MessageLookupByLibrary.simpleMessage("全选"),
    "selected": MessageLookupByLibrary.simpleMessage("已选择"),
    "selectedCountTitle": m52,
    "serviceReady": MessageLookupByLibrary.simpleMessage("服务已就绪"),
    "serviceRunning": MessageLookupByLibrary.simpleMessage("服务正在运行中"),
    "settings": MessageLookupByLibrary.simpleMessage("设置"),
    "show": MessageLookupByLibrary.simpleMessage("显示"),
    "showHiddenItems": MessageLookupByLibrary.simpleMessage("显示隐藏项"),
    "showMenu": MessageLookupByLibrary.simpleMessage("打开菜单"),
    "showPanel": MessageLookupByLibrary.simpleMessage("显示窗口"),
    "showStartSwitch": MessageLookupByLibrary.simpleMessage("联动开关"),
    "showStartSwitchDesc": MessageLookupByLibrary.simpleMessage("首页显示独立的开关按钮"),
    "shrink": MessageLookupByLibrary.simpleMessage("紧凑"),
    "silentLaunch": MessageLookupByLibrary.simpleMessage("静默启动"),
    "silentLaunchDesc": MessageLookupByLibrary.simpleMessage("不打开软件直接在后台启动"),
    "size": MessageLookupByLibrary.simpleMessage("尺寸"),
    "skipDomain": MessageLookupByLibrary.simpleMessage("跳过域名"),
    "skipDstAddress": MessageLookupByLibrary.simpleMessage("跳过目标 IP"),
    "skipSrcAddress": MessageLookupByLibrary.simpleMessage("跳过来源 IP"),
    "smartAutoStop": MessageLookupByLibrary.simpleMessage("智能启停"),
    "smartAutoStopDesc": MessageLookupByLibrary.simpleMessage("连接指定网络后停止代理服务"),
    "smartAutoStopServiceRunning": MessageLookupByLibrary.simpleMessage(
      "智能启停服务运行中",
    ),
    "smartDelayLaunch": MessageLookupByLibrary.simpleMessage("智能延迟"),
    "smartDelayLaunchDesc": MessageLookupByLibrary.simpleMessage(
      "仅在网络成功连接以后启动",
    ),
    "sniffer": MessageLookupByLibrary.simpleMessage("Sniffer"),
    "snifferAddressHint": MessageLookupByLibrary.simpleMessage("每行一个地址"),
    "snifferDesc": MessageLookupByLibrary.simpleMessage("修改域名嗅探配置"),
    "snifferDomainHint": MessageLookupByLibrary.simpleMessage("每行一个域名"),
    "snifferPorts": MessageLookupByLibrary.simpleMessage("端口"),
    "snifferPortsHint": MessageLookupByLibrary.simpleMessage(
      "例如: 80, 8080-8880",
    ),
    "snifferStatus": MessageLookupByLibrary.simpleMessage("状态"),
    "snifferStatusDesc": MessageLookupByLibrary.simpleMessage("开启嗅探服务设置"),
    "socksPort": MessageLookupByLibrary.simpleMessage("Socks端口"),
    "sort": MessageLookupByLibrary.simpleMessage("排序"),
    "source": MessageLookupByLibrary.simpleMessage("来源"),
    "sourceIp": MessageLookupByLibrary.simpleMessage("源 IP"),
    "specialProxy": MessageLookupByLibrary.simpleMessage("特殊代理"),
    "specialRules": MessageLookupByLibrary.simpleMessage("特殊规则"),
    "spinningLines": MessageLookupByLibrary.simpleMessage("流光旋绕"),
    "stackMode": MessageLookupByLibrary.simpleMessage("栈模式"),
    "standard": MessageLookupByLibrary.simpleMessage("标准"),
    "start": MessageLookupByLibrary.simpleMessage("启动"),
    "startTest": MessageLookupByLibrary.simpleMessage("延迟测试"),
    "startVpn": MessageLookupByLibrary.simpleMessage("正在启动"),
    "status": MessageLookupByLibrary.simpleMessage("状态"),
    "statusDesc": MessageLookupByLibrary.simpleMessage("关闭后将使用系统 DNS"),
    "stop": MessageLookupByLibrary.simpleMessage("停止"),
    "stopVpn": MessageLookupByLibrary.simpleMessage("正在停止"),
    "storeFix": MessageLookupByLibrary.simpleMessage("商店修复"),
    "storeFixDesc": MessageLookupByLibrary.simpleMessage(
      "修复 Google Play 商店下载异常",
    ),
    "strictRoute": MessageLookupByLibrary.simpleMessage("严格路由"),
    "strictRouteDesc": MessageLookupByLibrary.simpleMessage("使用 TUN 严格路由模式"),
    "style": MessageLookupByLibrary.simpleMessage("风格"),
    "subRule": MessageLookupByLibrary.simpleMessage("子规则"),
    "submit": MessageLookupByLibrary.simpleMessage("提交"),
    "success": MessageLookupByLibrary.simpleMessage("Success"),
    "switchLabel": MessageLookupByLibrary.simpleMessage("开关"),
    "switchToDomesticIp": MessageLookupByLibrary.simpleMessage("获取国内 IP"),
    "sync": MessageLookupByLibrary.simpleMessage("同步"),
    "syncAll": MessageLookupByLibrary.simpleMessage("全部同步"),
    "syncFailed": MessageLookupByLibrary.simpleMessage("同步失败"),
    "system": MessageLookupByLibrary.simpleMessage("系统"),
    "systemApp": MessageLookupByLibrary.simpleMessage("系统应用"),
    "systemFont": MessageLookupByLibrary.simpleMessage("系统字体"),
    "systemProxy": MessageLookupByLibrary.simpleMessage("系统代理"),
    "systemProxyDesc": MessageLookupByLibrary.simpleMessage("设置系统代理"),
    "tab": MessageLookupByLibrary.simpleMessage("标签页"),
    "tcpConcurrent": MessageLookupByLibrary.simpleMessage("TCP并发"),
    "tcpConcurrentDesc": MessageLookupByLibrary.simpleMessage("开启后允许 TCP 并发连接"),
    "testUrl": MessageLookupByLibrary.simpleMessage("测试链接"),
    "testing": MessageLookupByLibrary.simpleMessage("检测中"),
    "textScale": MessageLookupByLibrary.simpleMessage("文本缩放"),
    "theme": MessageLookupByLibrary.simpleMessage("主题"),
    "themeColor": MessageLookupByLibrary.simpleMessage("主题色彩"),
    "themeDesc": MessageLookupByLibrary.simpleMessage("设置主题色彩及图标"),
    "themeMode": MessageLookupByLibrary.simpleMessage("主题模式"),
    "threeBounce": MessageLookupByLibrary.simpleMessage("灵珠跃动"),
    "threeColumns": MessageLookupByLibrary.simpleMessage("三列"),
    "threeInOut": MessageLookupByLibrary.simpleMessage("三星舒合"),
    "tight": MessageLookupByLibrary.simpleMessage("紧凑"),
    "time": MessageLookupByLibrary.simpleMessage("时间"),
    "tip": MessageLookupByLibrary.simpleMessage("提示"),
    "titleTooLong": MessageLookupByLibrary.simpleMessage("太长了，最多支持 20 个字符"),
    "tlsPortSniffer": MessageLookupByLibrary.simpleMessage("TLS 端口嗅探"),
    "toggle": MessageLookupByLibrary.simpleMessage("切换"),
    "tonalSpotScheme": MessageLookupByLibrary.simpleMessage("调性点缀"),
    "tooManyRules": MessageLookupByLibrary.simpleMessage("最多允许 5 个规则"),
    "tools": MessageLookupByLibrary.simpleMessage("更多"),
    "totalTraffic": MessageLookupByLibrary.simpleMessage("传输总量"),
    "tproxyPort": MessageLookupByLibrary.simpleMessage("Tproxy端口"),
    "trafficUsage": MessageLookupByLibrary.simpleMessage("流量统计"),
    "trayClickBehavior": MessageLookupByLibrary.simpleMessage("托盘点击行为"),
    "trayEnhancement": MessageLookupByLibrary.simpleMessage("托盘增强"),
    "trayEnhancementDesc": MessageLookupByLibrary.simpleMessage(
      "在系统托盘区菜单中控制代理组",
    ),
    "trayIconInvert": MessageLookupByLibrary.simpleMessage("托盘反转"),
    "trayIconInvertDesc": MessageLookupByLibrary.simpleMessage(
      "针对当前托盘图标颜色取反设置",
    ),
    "tryManualRefresh": MessageLookupByLibrary.simpleMessage("请尝试手动刷新"),
    "tun": MessageLookupByLibrary.simpleMessage("虚拟网卡"),
    "tunDesc": MessageLookupByLibrary.simpleMessage("使用 TUN 接管设备流量"),
    "tunEnableRequireAdmin": MessageLookupByLibrary.simpleMessage(
      "启用 TUN 虚拟网卡功能需要管理员或 Root 权限",
    ),
    "tunVirtualAddress": MessageLookupByLibrary.simpleMessage("TUN 虚拟网卡地址"),
    "tunnel": MessageLookupByLibrary.simpleMessage("Tunnel"),
    "tunnelAddress": MessageLookupByLibrary.simpleMessage("监听地址"),
    "tunnelAddressHint": MessageLookupByLibrary.simpleMessage(
      "例如: 127.0.0.1:6553",
    ),
    "tunnelDesc": MessageLookupByLibrary.simpleMessage("使用流量转发隧道"),
    "tunnelList": MessageLookupByLibrary.simpleMessage("转发列表"),
    "tunnelNetwork": MessageLookupByLibrary.simpleMessage("网络协议"),
    "tunnelNetworkHint": MessageLookupByLibrary.simpleMessage("例如: tcp, udp"),
    "tunnelProxy": MessageLookupByLibrary.simpleMessage("代理名称"),
    "tunnelProxyHint": MessageLookupByLibrary.simpleMessage("例如: proxy (可选)"),
    "tunnelTarget": MessageLookupByLibrary.simpleMessage("目标地址"),
    "tunnelTargetHint": MessageLookupByLibrary.simpleMessage(
      "例如: 114.114.114.114:53",
    ),
    "twoColumns": MessageLookupByLibrary.simpleMessage("两列"),
    "unableToUpdateCurrentProfileDesc": MessageLookupByLibrary.simpleMessage(
      "无法更新当前配置文件",
    ),
    "unauthorized": MessageLookupByLibrary.simpleMessage("未授权"),
    "undo": MessageLookupByLibrary.simpleMessage("撤销"),
    "unifiedDelay": MessageLookupByLibrary.simpleMessage("统一延迟"),
    "unifiedDelayDesc": MessageLookupByLibrary.simpleMessage("去除握手解析等额外延迟"),
    "unknown": MessageLookupByLibrary.simpleMessage("未知"),
    "unlocked": MessageLookupByLibrary.simpleMessage("已完成"),
    "unnamed": MessageLookupByLibrary.simpleMessage("未命名"),
    "unpin": MessageLookupByLibrary.simpleMessage("取消置顶"),
    "update": MessageLookupByLibrary.simpleMessage("更新"),
    "updateTime": MessageLookupByLibrary.simpleMessage("更新时间"),
    "upload": MessageLookupByLibrary.simpleMessage("上传"),
    "url": MessageLookupByLibrary.simpleMessage("URL"),
    "urlDesc": MessageLookupByLibrary.simpleMessage("通过 URL 获取配置文件"),
    "urlTip": m53,
    "useGlobalScriptOverride": MessageLookupByLibrary.simpleMessage("使用全局脚本覆写"),
    "useHosts": MessageLookupByLibrary.simpleMessage("使用Hosts"),
    "useSystemHosts": MessageLookupByLibrary.simpleMessage("使用系统 Hosts"),
    "value": MessageLookupByLibrary.simpleMessage("值"),
    "vibrantScheme": MessageLookupByLibrary.simpleMessage("活力"),
    "view": MessageLookupByLibrary.simpleMessage("查看"),
    "viewDetailedIpData": MessageLookupByLibrary.simpleMessage("查看详细 IP 数据"),
    "vpnDesc": MessageLookupByLibrary.simpleMessage("修改VPN相关设置"),
    "vpnEnableDesc": MessageLookupByLibrary.simpleMessage(
      "通过 VpnService 自动路由系统流量",
    ),
    "vpnSystemProxyConfirmDesc": MessageLookupByLibrary.simpleMessage(
      "非桌面端通常不推荐使用 HTTP 代理，此功能仅建议您在必要且熟悉的情况下开启",
    ),
    "vpnSystemProxyDesc": MessageLookupByLibrary.simpleMessage(
      "为 VpnService 附加 HTTP 代理",
    ),
    "vpnTip": MessageLookupByLibrary.simpleMessage("重启 VPN 后生效"),
    "wakelock": MessageLookupByLibrary.simpleMessage("亮屏锁"),
    "wakelockDescription": MessageLookupByLibrary.simpleMessage(
      "本功能不需要任何特殊权限，因为它仅启用屏幕唤醒锁，而不是任何 CPU 唤醒锁，应用会在后台保持必要的活跃，且屏幕不会自动熄灭，这在一些场景下会很有用",
    ),
    "wave": MessageLookupByLibrary.simpleMessage("波浪起伏"),
    "webDAVConfiguration": MessageLookupByLibrary.simpleMessage("WebDAV 配置"),
    "whitelist": MessageLookupByLibrary.simpleMessage("白名单"),
    "whitelistMode": MessageLookupByLibrary.simpleMessage("白名单模式"),
    "writeToSystem": MessageLookupByLibrary.simpleMessage("写入系统"),
    "writeToSystemDesc": MessageLookupByLibrary.simpleMessage("需要管理员权限"),
    "years": m54,
  };
}
