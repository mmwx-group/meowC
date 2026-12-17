# 相对 Bettbox 的修改记录

按 GPL-3.0 §5(a) 要求，列出对 Bettbox（v1.19.2, b2d8734）的修改。日期为落地日期。

## 2026-09-20 · 品牌与工程初始化
- 应用名 Bettbox → MeowX；Android `applicationId` → `com.miaomiaowux.app`（Kotlin 包名与 JNI 符号未改）；深链 scheme `bettbox://` → `miaomiaowu://login`，保留 `clash://` / `clashmeta://`。
- Windows：可执行文件 / 核心 / helper 服务 / 命名管道 / 数据目录改名为 MeowX 系；Inno Setup `app_id` 换新 GUID（不与 Bettbox 互相覆盖）；移除随包分发的第三方二进制 `WindowsLoopbackManager.exe`（来源不明），对应设置项仅在用户自行放置该文件时出现。
- 窗口最小尺寸 380×400 → 900×600（MeowX 平板式三栏布局）。
- 订阅拉取 UA 与 mihomo `global-ua` 改为 `mihomo/1.19.0 (miaomiaowu; <OS>)`，与 MeowX iOS 端一致。
- 默认测速地址改为 `https://cp.cloudflare.com/generate_204`。
- 自更新检查指向 `mmwx-group/meowC`，下载直链前缀 `MeowX-`。
- CI：新增 `ci.yaml`（analyze + test）；`build.yaml` 只保留 Android（arm64 / universal）与 Windows（amd64），移除 Linux / macOS 与 SignPath 签名步骤，增加 `workflow_dispatch` 手动构建。
- 版本号从 0.1.0 重新计数。

## 2026-09-20 · MeowX 壳（P1 第一轮）
- `lib/main.dart`：`runApp` 前 `LiquidGlassWidgets.initialize()` 预热液态玻璃 shader，App 外层包 `LiquidGlassWidgets.wrap`（让玻璃跟随 App 的深浅色）；手机底栏换成 `liquid_glass_widgets` 的 `GlassTabBar.bottom`（Impeller 上真折射，Skia 上自动降级为模糊 + 高光）。
- `lib/application.dart`：`home` 由 Bettbox `HomePage` 换成 `lib/meowx/app/meow_root.dart` 的 `MeowRoot`（手机底部 4 Tab 的液态玻璃底栏 / 宽屏左侧栏 `MeowSidebar`），主题改为 `meowThemeData`（奶白 / 樱粉 / 墨色的 MM token，不再动态取色）。Bettbox 原页面经「我的 → 高级」`ToolsView` 原样进入；Bettbox 内部 `toPage(PageLabel)` 经 `currentPageLabelProvider` 映射到 Tab 或 push。
- `lib/models/config.dart`：`Config` 增加 `meow: MeowSettings`（`lib/models/meow.dart`，MeowX 自己的设置：DNS 模式 / 测速方式 / 节点卡片档位 / 同步间隔 / 覆写 / 本地代理 / 账户）；`openLogs` 默认 `false`，`safeFromJson` 不再强制打开日志流。
- `lib/providers/state.dart`：`configState` 纳入 `meow`，随 Bettbox 偏好一起落盘。
- 新增 `lib/meowx/`：主题 token / GlassCard / TypeBadge / PageTitle / TwoPane 与共用元件（`theme/widgets.dart`：线性图标、分段、电源键、地区码标签）；壳（`app/`：四个 Tab、侧栏）；首页 / 节点 / 动态 / 我的四页及二级页；共用状态 `state/connection.dart`（电源键、当前节点、连接计数轮询、Windows 接管方式）。

## 2026-09-20 · 面板集成与 P2 页面
- `core/hub.go`：测速三档（`TestDelayParams.mode`：url / url-full / tcping），桥层自己做 unified 口径与 TCPing，不翻 mihomo 全局 `unified-delay`；`lib/clash/{interface,core}.dart` 透传 `mode`；`lib/views/proxies/common.dart` 按 MeowX 设置传 mode。
- `lib/state.dart patchRawConfig`：接入 MeowX 的 DNS 模式（`applyMeowDns`）、DNS 劫持 → hosts、本地代理凭据 → authentication、绕过代理 / 推送直连规则前置。
- `lib/models/profile.dart Profile.update()`：多解析 `profile-title`（可 `base64:`）作档案名、`profile-update-interval` 作自动更新间隔。
- `lib/common/link.dart` / `lib/controller.dart initLink`：`miaomiaowu://login?host=&code=` 深链登录。
- `pubspec.yaml`：新增 `cryptography`（Apache-2.0）、`web_socket_channel`。
- 新增 `lib/meowx/panel/`：主控证书验签、加密 RPC、WS 会话（对拍向量 `test/meowx/fixtures/vectors.json` 由 CryptoKit 从规格生成）、账户动作、实时通道；`lib/meowx/pages/` 配置页 / 连接页 / 设置页全部分组与子页（DNS 劫持、绕过代理）。

## 2026-09-21 · 模拟器实测后的修正
- `lib/pages/scan.dart`：未授权时先申请相机权限（原逻辑只检查不申请，首次必落到「权限被拒」页）；识别结果不再限定 URL 类型（MeowX 登录码是 `miaomiaowu://` 自定义 scheme，ML Kit 判成 text）；相册选图的结果同样交回打开扫码页的调用方。
- `lib/common/picker.dart`：新增 `pickerQRCodeRaw()`（相册取码不做 URL 校验）。
- `lib/models/profile.dart`：档案名回落顺序 title → content-disposition → URL 主机名 → 「订阅」。
- `.github/workflows/build.yaml`：手动构建按 stable 出包（不带 PRE 角标）。

## 2026-09-21 · Windows 便携版
- `lib/common/path.dart`：程序目录存在 `portable` 标记文件时，数据目录改为程序目录下的 `data/`。
- `build.yaml`：Windows job 额外产出 `MeowX-<ver>-windows-amd64-portable.zip`。

## 2026-09-21 · 宽屏布局
- `lib/manager/app_manager.dart`：关掉 Bettbox 桌面侧栏（MeowX 壳自带侧栏）；去掉右上角的 DEBUG / PRE 斜角标。
- `lib/manager/window_manager.dart`：窗口标题栏底色并进页面底（不再是一条色带）；`lib/models/config.dart`：新装默认窗口 1100×720（放得下完整侧栏）。
- `lib/common/tray.dart`：托盘菜单按设计稿重排（显示 / 启停 → 模式 → TUN / 系统代理 → 代理组 → 开机启动 / 终端代理命令 / 重启内核 → 更多 → 退出）。
- `lib/common/request.dart`、`lib/controller.dart`：手动检查更新区分「已是最新」与「检查失败」（`manualCheckUpdate`）；新版本弹窗写明当前版本与安装包（文件名 · 大小）。Android 匹配到安装包时按钮为「立即更新」：App 内下载到 cacheDir/meowx-update/、按清单 size + sha256 校验后交给系统安装器（`lib/meowx/update/android_updater.dart`；以前只打开下载地址，用户下到半截的包小米安装器报「packageInfo is null」）。底层配套：`AndroidManifest.xml` 加 `REQUEST_INSTALL_PACKAGES` 与 `androidx.core.content.FileProvider`（`${applicationId}.update`，`res/xml/update_paths.xml`），`AppPlugin.kt` 加 `installApk`（Android 8+ 没允许「安装未知应用」时打开设置页、返回 permission），`lib/plugins/app.dart` 加对应调用。
- 首页（仅 Windows）：网速图位置换成「接管方式」卡（TUN / 系统代理，开关沿用 Bettbox 的 provider）。

## 2026-09-27 · 悬空规则引用不再废掉整份配置
- 新增 `core/meow_rules.go`（+ `core/meow_rules_test.go`）：`meowSanitizeDanglingRules` 在 `UnmarshalRawConfig` 之后、`ParseRawConfig` 之前，把引用了配置里不存在的出站的规则改成 `PASS`、引用了不存在 rule-provider 的规则删掉（子规则同理），并写 warn 日志。
- `core/hub.go handleValidateConfig`：由 `config.Parse` 改为 `UnmarshalRawConfig` → 消毒 → `ParseRawConfig`，让导入校验与实际应用同一套宽容度。
- `core/common.go setupConfig`：`ParseRawConfig` 前同样消毒。

## 2026-09-29 · TUN 栈默认改回 mixed
- `lib/models/clash_config.dart`：`Tun.stack` 默认恢复 Bettbox 原值 `mixed`（09-22 曾改为 mihomo 的 `mips` 用户态栈；Android 分应用白名单下 Google Play / OKX 不通，同配置 mixed 正常）。
- `lib/models/config.dart compatibleFromJson`：一次性把存着 `mips` 的配置改回 `mixed`，迁完记 `meow.tunStackMipsReverted`，之后在「高级」里手选 `mips` 仍保留；去掉 09-22 的 `mixed → mips` 迁移及其标记 `tunStackMigrated`。

## 2026-09-29 · Windows 多屏窗口位置
- `lib/common/window.dart`：还原窗口位置改为按屏换算——存盘坐标（`getBounds`，按保存时所在屏缩放）、屏幕工作区（`screen_retriever`，按各屏自己的缩放）、`setPosition`（按当前所在屏缩放）三者口径不同，多屏且缩放不一致时原逻辑会把窗口放到屏外 / 别的屏；换算逻辑在 `lib/meowx/state/window_placement.dart`。标题栏放不进任何一块屏时居中，超出右 / 下边的部分收回屏内；居中前先定尺寸（原来按默认 1280×720 居中会偏右下）。
- `lib/common/window.dart show()`：从托盘显示前同样检查，藏在托盘期间拔了显示器时挪回主屏居中。

## 2026-09-30 · po0 客户端 IP 加白
- 新增 `core/meow_po0.go`：`meowPo0Report` action——用 mihomo 直连 dialer（与 DIRECT 出站同一条路，Android 经 socket protect 出 VPN、Windows TUN 经 sing-tun 绑物理网卡）向 po0 服务器 POST 空 body、跳过证书校验、10s 超时，逐 url 返回状态码与响应体；`core/constant.go` / `core/action.go` 登记该方法。上报失败的告警日志里 url 与错误（Go 的 url.Error 带整个 url）中的 token 脱敏（`meowPo0Redact`，2026-10-14 加，测试 `core/meow_po0_test.go`）。
- `lib/enum/enum.dart`（`ActionMethod.meowPo0Report`）与生成文件 `lib/models/generated/core.g.dart`（枚举映射手动补一行，与 build_runner 输出一致）。
- 上报调度在 `lib/meowx/state/po0_reporter.dart`（登录 / 启动后、`refreshExtras`、网络变化（`connectivity_plus`）、每 10 分钟），列表模型与地址 / token 的校验、规范化、脱敏、合并在 `lib/meowx/panel/po0.dart`。
- `lib/models/meow.dart MeowSettings`：`po0Enabled`（默认 false）、`po0Custom`（2026-10-14 加：用户自己添加的 po0 服务器 `Po0CustomServer{address, token}`，本机偏好、退出登录不清；设置页「po0 加白」开关下面一行「自定义 po0 服务器」进子页 `lib/meowx/pages/settings/po0_servers_page.dart` 增删，token 只显示脱敏写法）与 `po0DirectHosts`（最近一次上报目标——主控下发的 + 自己添加的，按上报地址去重——的主机缓存，IP 或域名；JSON 键沿用旧名 `po0DirectIps`，旧数据原样兼容。开关打开时经 `meowPrependRules` 在规则最前加 `IP-CIDR(6),<ip>,DIRECT,no-resolve` / 域名 `DOMAIN,<host>,DIRECT`，列表或自定义条目变化时与其它覆写同样 `applyProfileDebounce` 热生效）。所有上报入口（启动 / 登录 / refreshExtras / 定时 / 网络变化 / 增删自定义条目）以开关为准；没登录时只报自己添加的。

## 2026-10-08 · 界面性能（动到 Bettbox 底层的部分）
- `lib/clash/interface.dart`：新增 `handleMessage`（Android 的 ReceivePort 与 Windows 的 socket 两处监听的统一入口，`lib/clash/lib.dart` / `lib/clash/service.dart` 改为调它）——① 没有界面在看时 `request` 推送不解码（见下）；② `getProxies` 的回包不在 UI isolate 解，原始字符串整包交给调用方（`_completeRawProxies`）；③ 其余超过 32KB 的回包（连接快照、整份配置）放到后台 isolate 解信封，小消息照旧同步解。`handleResult` 取 completer 时即从 `callbackCompleterMap` 移除（原来只 complete 不移除，要等 30s 后的清理定时器，回包被多留 30 秒）。
- `lib/clash/message.dart`：核心每关一条连接推一条的 `request` 消息，没有界面在看时只留原文（最近 256 条，与请求列表容量一致）、不逐条解码入库；`lib/views/connection/requests.dart`（旧「请求」页）打开时补解并恢复逐条处理，`lib/controller.dart` 换配置清空请求列表时一并清掉。
- `lib/clash/core.dart`：`getProxies` 的解码、合并 provider、建 `Group` 都在 worker isolate 里做（原始回包字符串直接交过去），同时算出内容摘要；`lib/controller.dart` 的 `updateGroups` 摘要没变就不写 `groupsProvider`。`lib/manager/app_manager.dart` / `clash_manager.dart`：Android 界面不可见时不刷新代理组、回前台补一趟；界面发起的测速进行中不为每条结果再排一趟刷新；`lib/views/proxies/common.dart` 测速收尾的那一趟照旧。
- `lib/providers/state.dart`：`getSelectedProxyNameProvider` 只取 `(type, now)`，不再把整个 `Group` 选出来逐成员深比较。
- 启动：`lib/clash/lib.dart` 的 `_waitForIpc` 超时后不再换掉还没完成的 completer（慢机器上会永远停在启动页的死等）；`lib/main.dart` 等核心通道就绪加了 2 秒上限，内置面板解压（`uiManager.initializeUI`）挪到 `AppController._initCore` 里核心初始化之前，code_forge 的 Rust 库改为按需加载（`lib/pages/editor.dart` 的 `ensureEditorRuntime`，各编辑入口先等它）。
- Windows：`lib/controller.dart` 的 `init()` 让主窗口在首帧后就显示（不再等核心拉起、配置应用完），静默启动 / 托盘启动的分支照旧；启动时代理组不再连拉 2–3 次。`lib/common/tray.dart` / `lib/manager/tray_manager.dart`：托盘菜单改成右键弹出前才重建，状态变化时不再整份重建原生菜单。**这两处没有在 Windows 上实跑过。**
- `lib/common/preferences.dart`：桌面端 autoLaunch 没变就不重写，每次存盘少一遍同步整文件写。
- `lib/main.dart`：液态玻璃底栏挂了库的自适应档位（`GlassAdaptiveScope`），目前只采数据、不降档（minQuality 仍是 premium），默认观感不变。
- `lib/application.dart`：亮 / 暗两份主题走缓存（`MeowThemes`）；`lib/views/about.dart`：关于页图标用 256 的小图。
- 连接快照的取用在 `lib/meowx/state/connection.dart`（`ConnStatsController`）：没有界面显示连接数时不拉，可见页面取到的完整快照顺手更新计数。

## 2026-10-09 · 内核：Miu 换成第二版
- `core/Clash.Meta/transport/miu/`、`core/Clash.Meta/adapter/outbound/miu.go`：自有协议 Miu 整体换成第二版（通道池 + 原样转发：一条通道一条流，流结束后回池复用；内层已是 TLS 1.3 密文的数据不再套外层加密；中止发 RESET、不废通道；UDP 走流里的 UoT）。与第一版线上格式不兼容，服务端同步换成第二版；第一版代码在标签 `miu-v1`。节点配置不变（`type: miu` + `psk`），第一版的 `vision` / `recv-window` 字段忽略。
- 测试：`transport/miu/miu_test.go`（离线）；`live_test.go` 对参考服务端（`MIU_LIVE_MIUX=<miux 二进制>`：TLS / uTLS / REALITY、UDP、通道池、中止、重放）。

## 2026-10-09 · 内核：AnyTLS 支持 REALITY
- `core/Clash.Meta/adapter/outbound/anytls.go`：AnyTLS 出站认 `reality-opts`（`public-key` / `short-id`，与 trojan / vless 同一套写法，必须带 `client-fingerprint`），与 ShadowTLS / Restls / JLS 互斥。上游 mihomo 的 AnyTLS 没有 REALITY：主控下发的 anytls + REALITY 节点此前在这里被当成普通 TLS 握手、连不上。握手本身沿用 `vmess.StreamTLSConn` 里已有的 REALITY 分支，没有新代码路径。
- 测试 `core/Clash.Meta/adapter/outbound/anytls_reality_test.go`：配置解析 / 互斥；对真实服务端的用例要 `ANYTLS_REALITY_LIVE=host:port` 加 `ANYTLS_REALITY_PASSWORD` / `_PBK` / `_SID` / `_SNI`。

## 2026-10-09 · 订阅请求带官方客户端标记
- `lib/common/package.dart`：默认 UA 由 `mihomo/1.19.0 (miaomiaowu; <系统>)` 改为 `mihomo/1.19.0 MeowX/<版本> (<系统>)`（开头的 mihomo/1.19.0 不动：主控与第三方机场靠它给完整 clash YAML；品牌名用 MeowX，不再出现 miaomiaowu）。主控认出这个标记就下发只有官方内核才支持的节点（AnyTLS + REALITY）。用户在「常规」里自定义了全局 UA 时仍以用户填的为准。

## 2026-10-13 · 奖牌 / 解锁按 type·server·port 认节点
- `lib/state.dart patchRawConfig`：应用当前订阅的配置时调 `captureNodeKeys(rawConfig)`（`lib/meowx/panel/node_match.dart`），记下各节点的 type / server / port。主控的套餐订阅会给节点改名（套餐内名称、倍率前缀、流量 / 到期尾缀、重名序号），奖牌与解锁原来只按节点名匹配、改过名就不显示；现在名字对不上时按这组键认（主控回包里同步多带这三项）。其余改动都在 `lib/meowx/`。

## 2026-10-13 · 内核：Snell 支持 v6
- `core/Clash.Meta/transport/snell/`：新增 Snell v6 客户端——`v6.go`（三种模式、请求 / 应答、不复用的 TCP 连接、UDP 隧道）、`v6_record.go`（三种模式的 record 读写）、`v6_profile.go`（默认模式的整形参数：全部由 PSK 派生，前缀 / padding 长度、填充字节生成器、salt 块、padding 与密文混排）、`v6_reuse.go`（连接复用池）。按 sagernet/sing-snell 的 `snellv6`（GPL-3.0）移植，各文件头保留出处，没有引入新依赖。`snell.go` 只加了 `Version6` 常量，`PacketConn` 遇到 v6 隧道原样返回；v1–v5 的代码路径没动。
- `core/Clash.Meta/adapter/outbound/snell.go`：`version: 6` 走新客户端。新增节点字段 `mode`：`default`（整形，不写即此）/ `unshaped`（只加密不整形）/ `unsafe-raw`（明文分帧），须与服务端一致，写错报配置错误；v6 没有 obfs 这一层，带了 `obfs-opts` 一律忽略（参考实现是报配置错误；这里不让一个写错的节点否掉整份配置，与 iOS / macOS 端一致）；`udp: true`、`reuse: true` 可用。v1–v5 照旧不看 `mode`。出站 `Close()` 时关掉 v6 连接池。
- 复用：一条连接同一时间只跑一个请求，双方各发一个空 record 结束自己这一半之后才给下一个请求用；客户端先关的，由还挂着的读或后台排空等到服务端的空 record 再回池（期间最多丢弃 0x80001 字节）。与参考实现有两处不同：① 只有真的收到服务端的空 record 才复用——参考实现把「服务端直接关掉 TCP」也算正常结束，连接会被放回池里、下一个请求必然失败，而我们的 Xray 服务端正是每个请求结束就关连接（所以对它开 `reuse` 不出错、也复用不上，v4 / v5 同样）；② 池内空闲上限沿用 v4 池的 15 秒（参考实现 180 秒，靠网卡变化时清池兜底，这里没有这个信号）。
- `core/Clash.Meta/docs/config.yaml`：Snell 示例补 v6（`mode`；v6 的 `obfs-opts` 被忽略）。
- 测试：`transport/snell/v6_golden_test.go`（20 个 PSK 的整形参数、三种模式按固定脚本写出的完整字节流，逐字节对参考实现的输出）；`v6_test.go`（进程内假服务端：三种模式的往返、record 边界、半关闭 / EOF、复用、UDP）；`v6_outbound_test.go`（经出站：配置校验、复用只拨一次；设 `SNELL_LIVE=<服务端地址>` 时对真实服务端跑 GET / 8MiB 下载 / 上传 / 复用 / UDP，带 v4、v5 回归，其余环境变量见文件内注释）。

## 2026-10-14 · Android 安装包同时带 v1 签名
- `android/app/build.gradle.kts`：发布签名配置显式 `enableV1Signing = true`、`enableV2Signing = true`。`minSdk = 26` 时 AGP 默认只签 v2，包里没有 `META-INF/*.SF`、`*.RSA`；OPPO / realme / 一加（ColorOS）的安装器自己先找这些文件，找不到就报「解析失败：安装包没有签名文件」（Parsing failed: APK contains no signature files），不交给系统去验 v2。签名证书不变，可以覆盖安装旧版本。从导入 Bettbox 起每个版本都是这样，0.2.6 及以前的包在这类机器上装不了。

## 2026-10-14 · 主控域名直连
- ~~`lib/state.dart patchRawConfig`：规则前置那一行把各订阅档的地址传给 `meowPrependRules`（`subscriptionUrls: config.profiles.map((p) => p.url)`）。前置规则最前面多一组主控直连：登录了的主控域名，加上本机订阅里形如主控订阅地址（`/x/…`、`/api/clash/subscribe` 等）的那些域名（主控的「订阅域名」），主控是 IP 时用 `IP-CIDR(6)…,no-resolve`。原因：开着代理时，客户端访问主控（账户订阅列表、奖牌 / 解锁、白名单 token）按订阅规则分流、多半被分到节点上，有的节点连不上主控，用户实报「开了代理拉账户订阅一直超时，关代理正常」；主控生成的订阅里不带这条规则。规则本身与登录后重新套用配置都在 `lib/meowx/`（`config/meow_patch.dart panelDirectRules`、`panel/account.dart`）。只在规则模式下生效。~~ **2026-10-29 撤掉**（用户要求去掉主控直连，同 iOS / macOS）：那一个参数删了，`patchRawConfig` 这一行回到只传 MeowX 自己要的参数。

## 2026-10-14 · 拉订阅加超时，经内核失败时直连重试

- `lib/common/request.dart`：拉订阅的 `_clashDio` 原来没有任何超时，请求挂住就永远不结束，`AppController.updateProfile` 的防重入标记（`_updatingProfileIds`）一直不清，之后点「刷新」全部直接返回（用户在 Windows 上报「刷新订阅没反应、内容不更新」；启动时的自动更新挂住也会这样）。加了超时：连接 / 发送 15s、两次收到数据之间 30s。
- 同一处：内核起着时订阅请求先经本机混合端口走规则 / 当前节点（`BettboxHttpOverrides.handleFindProxy`）；节点连不上（全局模式、或被分到坏节点）时，网络层失败（超时 / 连不上，不含 4xx / 5xx）就用直连客户端再试一次，还拉不到才把错误报上去。内核没起时本来就直连，不重试。

## 2026-10-17 · 网络测速
- 新增 `core/Clash.Meta/component/speedtest`（内核包）：经选定**节点**直接拨号（`proxy.DialContext`，不经分流规则）连测速服务器，测延迟 → 下载 10 秒 → 上传 10 秒，单线程或 8 线程；四个测速源 Google / Apple / Speedtest / Cloudflare；字节记进 mihomo 流量统计。
- `core/meow_speedtest.go`、`core/constant.go`、`core/action.go`：桥层加 `meowSpeedTestStart` / `meowSpeedTestStatus` / `meowSpeedTestStop` 三个方法；`lib/enum/enum.dart`、`lib/models/generated/core.g.dart` 加对应的 `ActionMethod`。

## 2026-10-17 · 安卓页面切换动画换成 FlClash 0.9.1 的做法
- `lib/common/navigator.dart`：移动端 push 用 `MeowPageRoute`（`lib/meowx/app/page_route.dart`），删掉 `_CleanCupertinoPageRoute`；桌面端 `CommonDesktopRoute` 不变。
- `lib/application.dart`：安卓的 `PageTransitionsTheme` 换成 `MeowPageTransitionsBuilder`，其余平台仍是 Cupertino。
- 路由动画移植自 FlClash 0.9.1（chen08209/FlClash，GPL-3.0）的 `lib/ui/page_transition.dart` 与 `deferred_push.dart`，文件头保留出处：共享 X 轴平移（450ms、滑 25%），淡入淡出用「在页面上盖一层底色」代替透明图层（Impeller 下 Opacity 每帧一次离屏合成）；push 晚一帧开始，新页面第一帧的构建不挤进动画第一帧。原来的 Cupertino 路由每帧给下层页面画阴影与视差。

## 2026-10-17 · 底栏液态玻璃换成 FlClash 0.9.1 的实现
- `lib/main.dart`：去掉 liquid_glass_widgets 的初始化与全局包装（`LiquidGlassWidgets.initialize` / `wrap` / 自适应档位），`runApp` 回到 `ProviderScope(child: Application())`。
- `pubspec.yaml`：去掉 `liquid_glass_widgets` 依赖；`flutter: shaders:` 登记 `shaders/liquid_glass.frag`。
- 新底栏与玻璃都在 `lib/meowx/`：`glass/liquid_glass.dart`、`glass/liquid_glass_capture.dart`、`app/meow_dock.dart` 与 `shaders/liquid_glass.frag` 移植自 FlClash 0.9.1（chen08209/FlClash，GPL-3.0），文件头保留出处。原因：旧库每帧对底栏背后的全分辨率画面做一次大半径模糊再跑折射着色器，背后内容一动（切页、展开代理组、滚动）每帧都要重做，模拟器实测每帧光栅 60–140ms；FlClash 的做法是合成时把背后画面按模糊半径缩小（最多 1/8）重放到一张小图上、所有玻璃共用，画面不动就复用，同样的操作降到 3–5ms。

## 2026-10-18 · 液态玻璃主题 + 卡片 / 启动卡片 / 强调色
- `lib/application.dart`：两份主题按「我的 › 外观」的主题风格 / 玻璃样式 / 卡片颜色 / 启动卡片颜色 / 强调色推 token（`_themes.of(look: ref.watch(meowLookProvider))`，只这几项变才重建）；液态玻璃的宿主 `MeowGlassHost`（`lib/meowx/app/glass_host.dart`）包在 Navigator 外面，底栏与从根 Navigator 弹出的菜单 / 设置卡片共用一次截图（原来宿主在壳里，弹出层读不到背后的页面）。
- `lib/models/meow.dart MeowSettings`：`themeStyle`（经典 / 液态玻璃，缺省经典）、`glassTint`（透明 / 着色）、`cardColor`、`heroColor`、`accentColor`（ARGB，缺省白 / 樱粉 / 玫红 = 改版前的样子）；旧数据缺字段取缺省。
- `shaders/liquid_glass.frag`：Impeller 的 OpenGL ES 后端采样纹理时 y 轴是反的（dart:ui `ImageFilter.shader` 的说明），原着色器没处理，Android GLES 上每块玻璃读的是截图里上下颠倒的位置（同一层有两块以上时读到别人那块）；采样前在 `IMPELLER_TARGET_OPENGLES` 下翻转 y。底栏的底色 95% 不透明，以前看不出来。
- 其余在 `lib/meowx/`：token 推导（`theme/tokens.dart`）、玻璃控件（`theme/glass.dart`）、移植自 FlClash 0.9.1 的 iOS 风格取色器（`theme/color_picker.dart`）、外观设置行（`pages/me/appearance_parts.dart`）。

## 2026-10-18 · 可选 App 图标（只 Android）
- `AndroidManifest.xml`：加两个默认停用的 `activity-alias`（`MainActivityMDark` / `MainActivityMLight`，M 猫脸深 / 浅，intent-filter 照抄 MainActivity：LAUNCHER / 磁贴长按 / 深链）。默认图标仍是 MainActivity 自己的 LAUNCHER，升级不换启动入口。
- `plugins/AppPlugin.kt`：`app` 通道加 `getAppIcon` / `setAppIcon`（五个 LAUNCHER 组件开一个关其余，`DONT_KILL_APP`，当前值以 PackageManager 为准）；Bettbox 原有的 `setLauncherIcon`（高级 › 主题 › 深色图标）改走同一个函数，切回猫娘时会顺带关掉 M 图标的 alias。
- `services/NotificationComponentCache.kt`：M 图标开着时通知点开那个 alias（MainActivity 此时是停用的）。
- 资源：`scripts/make-brand-assets.py` 由 `design/brand/icon-m-{dark,light}.png` 生成自适应图标（底色背景层 + 缩进 66dp 安全圆的前景层 + 单色层）与设置页缩略图 `assets/images/app_icon_m_*_256.png`。
- 界面在 `lib/meowx/`：`state/app_icon.dart`、外观里的「App 图标」行（`pages/me/appearance_parts.dart`）。

## 2026-10-20 · 测速：指针码表 + 出口 ASN
- `core/Clash.Meta/component/speedtest`（我们加的内核包）：测速准备阶段经所选出站（不过规则）并行请求 `https://speed.cloudflare.com/meta`（要带 `Referer: https://speed.cloudflare.com/`，否则 403 + `{}`），限时 5 秒，取 clientIp / asn / asOrganization / country 写进进度（`exit` / `exitPending` 两个字段，旧界面忽略）；查不到只记日志、不影响测速（`exit.go`，测试 `exit_test.go`）。
- 界面只在 `lib/meowx/`：测速页读数换成 270° 指针码表（`pages/speedtest/speed_test_page.dart`），节点行挪到码表上方并显示出口，测速记录存出口并在详情显示（`state/speed_test.dart`、`pages/speedtest/speed_test_history_page.dart`）。

## 2026-10-20 · 测速：每条连接上做 HTTP/1.1 流水线
- `core/Clash.Meta/component/speedtest`（我们加的内核包）：下载 / 上传阶段每条测速连接自己经出站拨号 + TLS（校验证书，只协商 http/1.1），在这条连接上手写 HTTP/1.1 流水线，始终多一个请求在路上（深度 2，与 iOS / macOS 一致）；上传不等响应就发下一段。原来用 net/http 的 `client.Do` 循环，每到段边界（每段 25–32MB）下行停一个 RTT、随后突发，单线程逐格速率呈锯齿（用户反馈「中间几秒网速下降」）。单线程 = 1 条 TCP、多线程 = 8 条不变（`pipeline.go`，测试 `pipeline_test.go`）。

## 2026-10-20 · 自定义规则（直连 / 代理 / 拒绝）
- `lib/state.dart patchRawConfig`（三处）：
  - 写回规则表那一行改成调 `meowRuleTable`（`lib/meowx/config/meow_patch.dart`），多传 `quicRules` 与要交给内核的那份配置的 `proxy-groups`、订阅规则（`proxyGroups:` / `rules:`）；整张表的顺序 = 阻止 QUIC → po0 直连 → 绕过代理 → 推送直连 → 自定义规则 → 订阅规则（以前自定义规则后面还有主控直连，2026-10-29 去掉）。自定义规则排在绕过代理 / 推送直连之后（同 iOS：绕过表与推送直连先于全部规则判断，用户开着的这两项不被自定义规则盖掉），只在规则模式生效。「代理」按 `rules`（不含阻止 QUIC 的规则）与代理组推断主代理组（兜底 MATCH 指向的组；指向 DIRECT / REJECT 或没有 MATCH 时第一个 select 组；再没有用 GLOBAL 或第一个代理组；一个代理组都没有 = 不生成「代理」规则，交给订阅规则）。
  - 「阻止 QUIC」的 REJECT 规则不再并进 `rules`（`rules = [...quicRules, ...rules]` 删掉，`quicRules` 提到 if 外面），改由上面那一行排在全部 MeowX 前置规则之前：否则自定义规则命中的域名（直连 / 代理都支持 UDP）的 QUIC 照样发出去。副作用：绕过代理、推送直连、po0 直连的 UDP 443 也被丢，与 iOS 一致（iOS 在收包处就丢 UDP 443、先于一切规则）；po0 的上报走 TCP，不受影响。
  - 写回规则表前多一行 `captureMainProxyGroup`（当前订阅才记，同 `captureNodeKeys`）：记下按交给内核的那份配置（Bettbox 规则覆写、停用组改 PASS 之后）算出的主代理组，界面上「代理（组名）」优先用它；多一行 import `meowx/state/custom_rules.dart`。
- `lib/models/meow.dart MeowSettings`：`customRules`（`MeowCustomRule{value, match: domain|suffix|ip, action: direct|proxy|reject}`，列表顺序即优先级；旧数据没有这个字段 = 空，认不出的枚举回到缺省）。
- 其余在 `lib/meowx/`：规范化 / 主代理组推断 / 规则生成（`state/custom_rules.dart`，域名出 `DOMAIN` / `DOMAIN-SUFFIX`，IP 出 `IP-CIDR(6),…/32|/128,…,no-resolve`；域名标签允许 `_`、IPv6 统一成标准写法、IPv4-mapped 转 IPv4，上限 1000 条）、「我的 › 设置 › 流量控制 › 自定义规则」子页（`pages/settings/custom_rules_page.dart`）、动态页连接详情的「这个域名走：直连 / 代理 / 拒绝」（`pages/connections/conn_rule_card.dart`，点了把这条挪到最前、立即生效）。改了规则时连着就 `applyProfileDebounce` 重新套用配置（同绕过代理）。与 iOS / macOS 同一功能、同一口径。

## 2026-10-21 · TLS 依赖与 Go 版本（安全更新）
- `core/Clash.Meta/go.mod`、`core/go.mod`（及 go.sum）：`github.com/metacubex/tls` v0.1.8 → v0.1.9，同上游 mihomo「fix: CVE-2026-97031 for crypto/tls」。mihomo 用的是这份 crypto/tls 的副本，升 Go 修不到它。
- `.github/workflows/build.yaml`：`GO_VERSION` 1.25.x → 1.26.10（CVE-2026-111943：旧版 crypto/x509 仍接受已被撤销信任的中间 CA 签的证书，1.25 不再出修复）。

## 2026-10-22 · 内核同步上游 mihomo v1.19.33
- `core/Clash.Meta/`：底子从上游 mihomo Alpha 的 fbb67422（2026-09-16，介于 v1.19.31 与 v1.19.32 之间，即 Bettbox v1.19.2 带来的那份）换成 **v1.19.33** 标签（26 个上游提交：tun `dns-mode`、sudoku 重构、openvpn / loadbalance 修复等）。做法：在上游历史上把「Bettbox 对上游的补丁」（Android 相关的 patch*.go、features/android.go 等约 40 个文件）与「本项目对 Bettbox 的修改」（Miu、Snell v6、AnyTLS + REALITY、测速包、tls v0.1.9 等）两个提交依次重放到 v1.19.33 上；只有 go.mod / go.sum 冲突，取上游版本（上游已是 `metacubex/tls` v0.1.9、`utls` v1.8.8）。
- `core/go.mod`、`core/go.sum`：随内核 `go mod tidy`。
- 验证：android/arm64、windows/amd64、linux/amd64、darwin/arm64 交叉编译通过；`transport/miu`、`transport/snell`、`component/speedtest`、`adapter/outbound`、`config`、`rules`、桥接层 `core` 测试通过。

## 2026-10-22 · Android 用几小时后断网（三星 One UI 实报，同机 NekoBox 正常）
- 新增 `core/third_party/sing-tun`（vendored `metacubex/sing-tun` v0.4.28，GPL-3.0，`core/go.mod` 用 replace 引入）：只改 `stack_system.go` 的 `acceptLoop`——上游 Accept 出任何错就退出，此后经 TUN 的 TCP 全部挂住（DNS / UDP 照常），要关掉重开重建栈才恢复；改成监听关闭或 ctx 取消才退出，其它错误（如 fd 用尽）记日志、退避后继续。附单测 `meow_accept_test.go`。mixed 栈的 TCP 与 Windows 都走这份。
- `core/Clash.Meta/component/keepalive/tcp_keepalive.go`：Android 上不再强制关闭 TCP keepalive（上游为省电一律关），idle / interval 不低于 60 秒；换网 / NAT 超时死掉的连接能被发现、释放。
- 换网重置：新增 `android/.../services/UnderlyingNetworkTracker.kt`（VPN 建好时由 `BettboxVpnService` 启动、stop 时停）跟踪最佳非 VPN 网络，变了就 `setUnderlyingNetworks`，换成另一个网络时去抖 1 秒调 `Core.onUnderlyingNetworkChanged`（`core.cpp` JNI → `core/meow_netreset_android.go` 的 `networkChanged`）：清网卡缓存、DNS 上游连接与缓存、统计表里全部连接、各协议空闲连接池，再重测自动组。以前只有系统 DNS 字符串变了才通知内核，Wi-Fi 与移动数据同时在线时来回切往往不变。新增 `core/Clash.Meta/component/netreset` 钩子，Miu 空闲通道（`transport/miu/client.go`）与 Snell v6 复用池（`transport/snell/v6.go`、`v6_reuse.go` 的 `closeIdle`）接上。
- 拣选上游 Bettbox `60c9862e`（Improve Android service lifecycle）的一部分：`VpnPlugin.kt` 连上后 `startStickyService`（VPN 服务成为 started + START_STICKY，被系统杀掉后拉起并以 quick 参数重连）、`restoreNotification` 改成直接调服务方法（`ServicePlugin.kt` / `BettboxVpnService.kt`）、`core/lib_android.go` 的 quickStart 初始化失败后 return。MainActivity 的高刷新率改动没拣。
- `lib/meowx/state/battery_prompt.dart` + `app/meow_root.dart`：Android 第一次连上后，App 不在「忽略电池优化」白名单里就提示一次（附三星「永不休眠的应用」「电池 › 不受限制」的设置位置），只提示一次。

## 2026-10-27 · Android 上残留的 Bettbox 字样
- `services/BaseServiceInterface.kt`：前台服务通知的缺省标题 `Bettbox` → `MeowX`；三个通知渠道的名字（系统设置 › 通知里看得到）`Bettbox Service` / `Bettbox High Priority Service` / `Bettbox Suspended Service` → `MeowX …`，旧版本已经建好的渠道按同一 ID 重新提交一次改名（渠道 ID 不变，用户对渠道的设置保留）。
- `services/BettboxVpnService.kt`：VPN 会话名 `setSession("Bettbox")` → `MeowX`（系统 VPN 状态里显示）。
- `plugins/VpnPlugin.kt`：智能启停的两条 Toast `Bettbox Suspended` / `Bettbox Connected` → `MeowX …`。
- `android/app/src/debug/AndroidManifest.xml`：debug 包的应用名与快捷开关名 `Bettbox Debug` → `MeowX Debug`。
- 包名、类名、渠道 ID 等内部标识不动。

## 2026-10-27 · Wi-Fi 智能开关（只 Android）
- 新增 `plugins/wifi_ssid`：移植自 FlClash 的同名插件（MIT，© 2025 FlClash，LICENSE 随插件），只保留 Android。读 SSID（Android 12+ 经带 `FLAG_INCLUDE_LOCATION_INFO` 的 Wi-Fi 网络回调取 `WifiInfo`，更早的系统用 `WifiManager`）与定位权限申请（前台 → 后台「始终允许」分两步）原样保留；MeowX 加了 `getNetworkState`（非 VPN 网络里有没有 Wi-Fi / 蜂窝 / 有线、精确 / 后台定位权限、定位服务开关）、`openAppSettings`、`openLocationSettings`。插件清单经清单合并给 App 加上 `ACCESS_WIFI_STATE`、`ACCESS_COARSE_LOCATION`、`ACCESS_FINE_LOCATION`、`ACCESS_BACKGROUND_LOCATION`（App 自己的 AndroidManifest 没改）。
- `pubspec.yaml`：加 `wifi_ssid`（path 依赖）。
- `android/.../plugins/VpnPlugin.kt handleSmartStop`：暂停时的 Toast 由「Bettbox Suspended」改成「MeowX 已暂停代理」（Wi-Fi 规则断开时用户会看到它）。
- `lib/models/meow.dart MeowSettings`：`wifiSwitchEnabled`、`wifiRules`（`MeowWifiRule{ssid, action}`）、`wifiOtherAction`（`MeowWifiAction`：不变 / 连接代理 / 断开代理，缺省连接）。
- 其余在 `lib/meowx/`：规则判定与执行（`state/wifi_switch.dart`）、「我的 › Wi-Fi 智能开关」页（`pages/settings/wifi_switch_page.dart`，手机是入口行、宽屏是一个分组）、`app/meow_root.dart` 接线、首页主卡的「已暂停」、电源键在暂停中点 = 恢复（`state/connection.dart`）。断开 / 连接复用 Bettbox 已有的智能启停（`smartStop` / `smartResume`，VPN 服务留着、核心挂起）：规则只暂停 / 恢复正在用的代理，不打开用户自己关掉的；打开本功能时关掉「高级」里 Bettbox 按 IP / 网关的「智能启停」（两者共用一个暂停状态）。与 iOS / macOS 的 Wi-Fi 规则同一思路：SSID 第一条命中，其余走「其它网络」，只在网络变化时触发，手动开关后换网前不再干预；读不到 SSID 时不切换并写明原因。

## 2026-10-27 · 液态玻璃主题：选底色，内容卡片变玻璃
- 只改 `lib/meowx/`，Bettbox 底层不动。液态玻璃主题下「卡片颜色」改叫「底色」（仍存在 `MeowSettings.cardColor`，旧配置照常生效）：铺成整页的底（浅色同色相饱和度 ≤ 0.6、亮度 0.925 → 0.885 的轻渐层，深色饱和度 ≤ 0.32、亮度 0.12 → 0.07；选「白」保持 #F5F1EC / 纯黑）；内容卡片变成半透明 + 亮边 + 顶边内高光的玻璃（`theme/card_surface.dart`，不挂实时模糊），页面底按整屏位置画渐层（`theme/page_background.dart`，转场与展开代理组时盖的那层底色同一套）。对话框、弹出菜单、Bettbox 原页面的 Material 用叠好的不透明卡片底（`MeowTokens.elevSolid`）。经典主题不变。
- 同日补充：底色可选「渐变」——两种颜色左上 → 右下的斜向渐变（6 组预设 + 自定义起始色 / 结束色），整屏连续（转场与 Tab 平推时页面底画在 RepaintBoundary 外面、按屏幕位置取色）。`lib/models/meow.dart MeowSettings` 增加 `bgStyle`（单色 / 渐变，缺省单色、认不出的值回到单色）、`bgGradientFrom`、`bgGradientTo`；老配置没有这几项时照旧是单色底色。

## 2026-10-27 · 液态玻璃：光斑 / 插画背景 + 磨砂玻璃卡片
- `lib/models/meow.dart MeowSettings`：增加 `bgPattern`（平涂 / 光斑 / 插画，缺省光斑，认不出的值回到光斑）与 `glassFrost`（磨砂强度 0–1，缺省 0.5）；老配置缺这两项按缺省。
- `assets/images/glass_art_light.jpg` / `glass_art_dark.jpg`：插画背景用的品牌插画（design/brand/icon-art-*.png 缩到 900px）。
- 其余在 `lib/meowx/`：背景与磨砂参数（`theme/backdrop.dart`），背景宿主（`app/backdrop_host.dart`：换设置 / 改尺寸时防抖、一次性渲染整屏清晰背景与 1/4 分辨率的预模糊图，挂在 `app/glass_host.dart` 里），磨砂玻璃卡片（`theme/card_surface.dart` 的 `MeowFrostBox` / `MeowCard`：按卡片在屏幕上的位置裁预模糊图当底，不逐帧实时模糊），外观设置的「背景」与「磨砂强度」两行。经典主题与底栏玻璃不变。

## 2026-10-28 · 液态玻璃：透明段、罩色、取样分辨率、自己的插画图片、卡片一致、按钮不实色（同 MeowX iOS）
- `lib/models/meow.dart MeowSettings`：增加 `glassArtImage`（插画背景用自己选的图片的编号，可空；老配置没有 = 还没选，插画先按光斑画）。
- 删掉 `assets/images/glass_art_light.jpg` / `glass_art_dark.jpg`：插画只用自己选的图（同 iOS），不再内置品牌插画。
- 其余在 `lib/meowx/`：磨砂强度 0.5 以下往透明走（填充、模糊、提饱和、对比度垫层上限一起降，次级字与强调色仍按 0.5 那档修正）；插画罩色与选中态的底跟着磨砂淡掉；背景宿主的清晰图插画按像素比、光斑半个像素，预模糊图的分辨率跟着模糊半径走，两张都不超过 420 万像素，插画按需要的大小解码、画完释放；自己的图片存在数据目录 `meowx/`（`theme/glass_art.dart`：安卓用 image_picker 从系统相册选、原生端缩到 3200，Windows 用 file_picker）。
- 全部卡片一致：液态玻璃下连接主卡连上也是玻璃卡（不再是启动卡片颜色的斜向渐变，`heroGradient` 一并删掉），账户卡、代理组卡、应用代理主卡、测速记录汇总卡、订阅「当前」档不再填启动卡片颜色 / 淡粉；启动卡片颜色在玻璃下只给电源键的液面。
- 按钮不再是实色（`theme/button_fill.dart`）：玻璃下 = 次级块那档白 + 一点主题色 + 0.8 细亮边，静态、不做实时模糊；经典照旧。`theme/meow_theme.dart` 的全局 `filledButtonTheme` 也走它，所以 Bettbox 原页面（`lib/views`）在液态玻璃主题下的 FilledButton 也跟着变，经典主题不变。电源键在玻璃下没有墨色实心底、液面 55%、图标墨色，玻璃改用圆钮那一档。

## 2026-10-29 · GGY（咕咕云）客户端 IP 加白
- `lib/models/meow.dart MeowSettings`：增加 `ggyEnabled`（缺省关）与 `ggyTokens`（GGY 白名单分享链接里的 token，规范化后的原文、去重、最多 20 个）。本机偏好，退出登录不清；老配置没有这两项 = 关、没有 token。
- 上报复用 po0 的 `meowPo0Report` 通道（参数多一个 `kind: "ggy"`），`core/constant.go` / `core/action.go` / `lib/enum/enum.dart` 都不用改：`core/meow_ggy.go` 用同一个直连 dialer 发 GET（头只有 Accept: application/json 与 Connection: close），证书照常校验（系统根证书 + mihomo 内置根证书）。
- 其余在 `lib/meowx/`：token 解析（裸 token 或整条分享链接）/ 脱敏 / 应答判断（看 JSON 里的 `status`，HTTP 200 + status 400「无效或已失效」= token 失效）在 `panel/ggy.dart`，调度（启动、开关打开、新增 token 时立刻报，网络变化，每 10 分钟）在 `state/ggy_reporter.dart`，「我的 › 订阅同步」po0 那两行后面加「GGY 加白」开关与「GGY token」子页（`pages/settings/ggy_tokens_page.dart`）。不加分流规则。与 iOS / macOS / OpenWrt 同一套规则。

## 2026-10-29 · 测速：Microsoft 测速源 + 测速记录分享图
- `core/Clash.Meta/component/speedtest`（我们加的内核包）：加第五个测速源 `microsoft`（微软下载站上 VS Code 1.98.2 的 Windows 安装包，107,513,920 字节），做法同 Google：只测下载，32MB 一段 Range、按「连接序号 + 轮次」轮流取（文件只有 3 段完整的 32MB，到尾回头），延迟用同一地址的 `Range: bytes=0-0`；与 Google 共用 `speedRangeEndpoints`。旧界面不会发这个值。
- 界面只在 `lib/meowx/`：测速源多一项（手机宽度一排五段放不下，分两排：Google / Microsoft、Apple / Speedtest / Cloudflare）；测速记录详情页加「保存分享图」，画一张 1080 × 1350 的 PNG（固定浅色经典配色，出口只写 ASN / 运营商、不写 IP），经 Bettbox 原有的 `picker.saveFile` 存（`lib/common/picker.dart` 没有改；不加分享插件）。安卓同日改走系统分享，见下一节。

## 2026-10-29 · 测速记录分享图：安卓走系统分享
- `pubspec.yaml`：加 `share_plus: ^12.0.2`（BSD-3-Clause；新拉进来的只有它和 `share_plus_platform_interface` 6.1.0，其余依赖的锁定版本不变。13.x 要 `win32 ^6`，与现有的 `win32 ^5.15.0` 冲突，所以停在 12）。原因：用户要求安卓上测速记录分享图像 iOS 一样弹系统分享面板，而不是「另存为」。插件经清单合并给 App 加上它自己的 `ShareFileProvider`（`${applicationId}.flutter.share_provider`，与更新用的 `${applicationId}.update` 不冲突）和接收选择结果的广播接收器，App 自己的 AndroidManifest 没改；`windows/flutter/generated_plugin_registrant.cc`、`generated_plugins.cmake` 与 `macos/Flutter/GeneratedPluginRegistrant.swift` 是 `flutter pub get` 随之重新生成的（Windows 包里也会带上这个插件，但 Windows 不调用它）。
- 界面只在 `lib/meowx/`（`pages/speedtest/speed_test_history_page.dart`）：安卓的按钮改叫「分享」，PNG 经 `SharePlus.instance.share` 交给系统分享面板（只带这张图、不带文字，文件名同前 `MeowX-speedtest-YYYYMMDD-HHmm.png`）；Windows 仍是「保存分享图」经 `picker.saveFile` 另存新档。`lib/common/picker.dart` 没有改。

## 2026-10-29 · 测速记录记网络类型（Wi-Fi / 5G / 4G …）
- `plugins/wifi_ssid`（MeowX 移植的插件，Bettbox 自己的 `android/app` 没有改）：`getNetworkState` 的返回多一个 `cellularSubtype`——在它原本就遍历的非 VPN、能上网的网络里，取蜂窝网络的 `ConnectivityManager.getNetworkInfo(network).subtype`（`TelephonyManager.NETWORK_TYPE_*`，没有蜂窝 = null）；Dart 侧 `WifiNetworkState` 多一个同名字段（`lib/wifi_ssid_manager.dart`）。挂在已有的 `wifi_ssid` 通道上，没有新建通道。原因：测速记录要显示是 5G / 4G / 3G / 2G 哪一代。**不加任何权限**：`getNetworkInfo` 已废弃但只要 App 原本就有的 `ACCESS_NETWORK_STATE`（加了 `@Suppress("DEPRECATION")`），不申请 `READ_PHONE_STATE`；代价是 5G NSA 报成 LTE、显示 4G（用户接受）。Windows 不调原生，只分 Wi-Fi / 有线网络。
- 其余在 `lib/meowx/`：点「开始测速」时用 connectivity_plus 取本机物理网络（开着 VPN 时结果是 `[vpn, wifi]` 这类，VPN 不算；Wi-Fi > 有线 > 蜂窝），蜂窝再按上面的制式码分代、分不出写「移动数据」（`state/speed_test_network.dart`）；记进测速记录（`SpeedTestRecord.network`，JSON 字段 `network`，旧记录没有 = 不显示），显示在记录详情的参数表、分享图的信息卡（「测速源」之后），测速页「已用」那一行写成「Wi-Fi · 已用 110.5 MB」。与 iOS / macOS 同一组文字。

## 2026-10-29 · 测速榜（测完经同意上传，超越比例 / 结果链接）
- `core/Clash.Meta/component/speedtest`（我们加的内核包）：新增 `board.go`——`BoardSend` 经测速用的同一个出站（节点名或 DIRECT，`FindNode` 同测速）发一次 POST / DELETE 到许可证服务（正文按 base64 原样传、原样发，保证与申请上传凭证时算 sha256 的字节一致），按系统根证书校验证书，整次 10 秒超时，回状态码、`Retry-After` 与响应正文；找不到出站回 `noProxy`。测速进度测完时多一个 `durationMs`（从测延迟开始到测完，旧界面忽略）。测试 `board_test.go`。
- 桥层（Bettbox 层，最小改动）：`core/constant.go` 加 `meowSpeedTestBoardMethod`、`core/action.go` 加一个 case（goroutine 里发完回调，见 `core/meow_speedtest.go` 的 `handleMeowSpeedTestBoard`）；`lib/enum/enum.dart` 的 `ActionMethod` 加 `meowSpeedTestBoard`，`lib/models/generated/core.g.dart` 的枚举映射手动补一行（与 build_runner 输出一致）。旧内核不认识这个方法 → 界面记为上传失败「内核版本过旧」。
- 其余都在 `lib/meowx/`：上传正文 / 应答与重试 / 删除（`state/speed_board.dart`），测速记录多存 `protocolCode` / `durationMs` / `board`（`state/speed_test.dart`，旧记录照常读），同意与本机随机 ID 存 SharedPreferences（`meowx.speedTest.upload` / `meowx.speedTest.installId`，退出登录不清），已登录主控时经加密 RPC `/user/speedtest/grant` 要上传凭证（`panel/client.dart`），界面在 `pages/speedtest/`（同意卡片、设置开关、「超越了 x%」条、记录详情「测速榜」一组、分享菜单、分享图的超越比例与链接）。与 iOS / macOS 同一份规格（miaomiaowuC `Design/speedtest-board.md`）。

## 2026-10-31 · Android 桌面小组件（同 MeowX iOS）
- 新增 `android/app/src/main/kotlin/com/appshub/bettbox/meowx/`（`MeowXWidget.kt` 画法 / 数据 / 小号与中号两个 Provider / 不导出的按钮接收器，`MeowXWidgetPlugin.kt` 通道「meowx/widget」与切模式的跳板 Activity）、`res/layout/meowx_widget_{small,medium}.xml`、`res/xml/meowx_widget_*_info.xml`、`res/drawable/meowx_w_*.xml`、`res/values{,-night}/meowx_widget_colors.xml`、`res/values/meowx_widget_strings.xml`；Dart 侧 `lib/meowx/state/home_widget.dart`（挂在 `MeowRoot`）。
- `AndroidManifest.xml`：注册两个小组件 Provider（导出，系统要发 APPWIDGET_UPDATE）、按钮接收器（不导出，别的 App 开关不了 VPN）与跳板 Activity（不导出）。
- `MainActivity.kt`：界面引擎多挂一个 `MeowXWidgetPlugin`。
- `GlobalState.kt updateRunState`：起停时通知小组件重画（App 没开、从磁贴 / 小组件起停时也准）。

## 2026-11-03 · 动态页「已关闭」：最近关闭的 50 条连接（同 iOS）
- `lib/meowx/state/traffic_kind.dart`：类型筛选加「已关闭」，排在「全部」后面（一行放不下时不用横向滑才看得到）；只作用于连接，日志按「全部」显示。
- 新增 `lib/meowx/state/closed_connections.dart`：内核只给活动连接，关没关由客户端比两轮快照得出——上一轮有、这一轮没有的记下（按上一轮看到的那份、关闭时刻为本轮），最多 50 条、新的在前；中间隔了一段没拉（切 Tab、退后台、刚连上 / 内核重启）时只拿这一轮当新基准，不误记。测试 `test/meowx/state/closed_connections_test.dart`。
- `lib/meowx/pages/connections/connections_page.dart`：记录放在页面外，页面重建 / 离开再回来都还在，断开代理、内核重启时清空；手动关掉的也进「已关闭」。已关闭的行显示「用时 X · 关闭时刻」、没有关闭按钮，详情里「已持续」换成用时与关闭时刻；「已关闭」下不放「全部关闭」。测试 `test/meowx/pages/connections_page_test.dart`。

## 2026-11-03 · Wi-Fi 智能开关：离开 Wi-Fi 时漏判、没恢复代理
- 现象：在规则里设了「断开」的 Wi-Fi 上暂停了代理，走出信号范围后代理没恢复。Wi-Fi 信号变弱时系统先把默认网络切到蜂窝、Wi-Fi 还连着（这一刻读到的仍是那个 Wi-Fi，不切换）；等 Wi-Fi 真断开，默认网络没变，connectivity_plus 与 VPN 插件一个事件都不发。
- `plugins/wifi_ssid`（Kotlin `WifiSsidPlugin.kt` + Dart `wifi_ssid_manager.dart`）：Wi-Fi 连上 / 断开 / 名称变了时向 Dart 发 `networkChanged`（按网络记上次报过的名称，只在出现、消失、改名时报，去抖 500ms），Dart 侧 `WifiSsidManager.networkChanges`；只在 Android 12+ 且有定位权限时有事件。
- `lib/meowx/state/wifi_switch.dart`：网络事件多接上插件这一路；规则暂停期间每 30 秒兜底重读一次网络（插件事件不可用时也恢复得了；已经暂停着的也接着盯，如界面进程重启后），恢复或关掉开关就停；暂停 / 恢复失败不记成已决策，同一网络的下一个事件或定时重读再试。测试 `test/meowx/state/wifi_switch_test.dart`。

## 2026-11-03 · 内核拆成独立仓库 meowx-core（子模块）
- `core/Clash.Meta/`：改为 git 子模块 https://github.com/mmwx-group/meowx-core（固定在 `v0.4.7`）。内核原样拆出、历史保留，与 OpenWrt 版（meowx-openwrt 的 `meowx-core` 包）从此共用同一个仓库；以后改内核在子模块里提交、打 tag，这里只提交子模块指针。拉代码：`git clone --recursive`，或已有的仓库里 `git submodule update --init`。
- `core/third_party/sing-tun`：移进内核仓库（`Clash.Meta/third_party/sing-tun`，OpenWrt 版也用上了这份补丁）；`core/go.mod` 的 replace 跟着改路径。
- `v0.4.7` 相对原来的 `core/Clash.Meta` 多了：OpenWrt 原先以补丁形式加的两处（独立程序运行时由 ApplyConfig 起监听端口与 TUN，只在 `main` 里打开，库模式不变；`main` 包的 `panel` 子命令，库模式不编进去），以及 Miu 修复——下行换通道失败后上行再写时拿到空通道，整个内核崩溃。
- `.github/workflows/build.yaml`：android / windows 两个作业检出时带上子模块。

## 2026-11-06 · Linux 桌面版（先只在手动构建里出包）
- `linux/CMakeLists.txt` / `linux/my_application.cc`：可执行文件 Bettbox → MeowX、GTK 应用 ID `com.appshub.bettbox` → `com.miaomiaowux.app`、窗口标题、单实例控制 socket（`MeowX.control.sock`，与 Dart 侧 `AppPath.controlSocketPath` 同名，以前对不上）、随包内核 `BettboxCore` → `MeowXCore`（`setup.dart` 早就按 MeowX 命名输出，CMake 没跟上）。
- 新增 `linux/packaging/package_linux.sh`：把 `flutter build linux` 的产物打成 deb（程序目录 `/usr/share/meowx/`，内核 root 所有 + setuid，装完就能开 TUN）与 AppImage（只读镜像，只能用系统代理）。`linux/packaging/{deb,appimage,rpm}/make_config.yaml`（`setup.dart linux` 走 flutter_distributor 的旧路径，仍是 Bettbox 命名）没改、CI 不用。
- `lib/meowx/state/connection.dart` / `lib/meowx/app/window_controls.dart`：Linux 与 Windows 同用桌面版式、窗口按钮并进标题行（两端都是无边框窗口；`flutter test` 里不算，单测在 Linux 构建机上跑、按非桌面形态写）。`lib/meowx/panel/client.dart`：发给主控的 UA 写 Linux。`lib/common/request.dart`：检查更新认 `linux` 平台条目（latest.json 还没有时当作没有新版）。
- `.github/workflows/build.yaml`：手动构建多一个 `linux` 选项，amd64（ubuntu-22.04）与 arm64（ubuntu-22.04-arm）各出 deb + AppImage，在干净的 Ubuntu 22.04 / 24.04 容器里装一遍、检查缺库、在虚拟显示里起一次截图；不进 release / CDN。
- `pubspec.yaml` 的 `hotkey_manager_linux` 覆盖：改从上游 leanflutter/hotkey_manager 拉 PR #66 的提交 `1b31e3c`（PR 关了没合）。原来指向 fork gepbird/hotkey_manager 的 `fix-build-failure` 分支，那个分支 2026-11 已删、提交不在 fork 的 main 上——各端 CI 靠 pub 缓存没暴露，干净环境（Linux arm64 第一次构建）`pub get` 失败。
- Linux 首轮实测（干净 Ubuntu 22.04 / 24.04 容器 + 虚拟显示）补的：deb 依赖加 `libegl1`、`libgles2`（Flutter 引擎启动时 dlopen，没有就 abort）；`lib/meowx/theme/tokens.dart` 的 `linuxCjkFallback`（系统 Noto Sans CJK SC → 随包 HarmonyOS Sans），主题与 `meowRounded` / `MeowFont.monoFallback` 在 Linux 上接上它（以前中文全是方框：linux-arm64 的 Flutter 不会自己回落到系统字体，amd64 会；其它平台不变，`meowRounded` / `monoFallback` 因此从 const 改成 final）；`MeowSegment` 与变形菜单里另起一份、不继承主题的文字样式也带上 `linuxTextFallback`。
- 正式发布接上 Linux：`build.yaml` 的 linux 作业在打 tag、手动选 all / linux 时都跑，`release` 与 `publish-cdn` 等它（冒烟结果改名 `smoke-linux-*`，不进 Release / CDN）；`scripts/publish_cdn.py` 认 `MeowX-<ver>-linux-<arch>.deb|.AppImage`（latest.json 的 `linux` 段，kind `deb` / `appimage`）；Release 模板加 Linux 四个包与安装说明；`lib/common/request.dart` 检查更新时 AppImage（运行时有 `APPIMAGE` 环境变量）挑 AppImage 包。
- `lib/meowx/pages/me/account_card.dart`：Linux 上未登录时的说明改成「用主控地址、用户名和密码登录 / 导入订阅」——Linux 还没注册 `miaomiaowu://` 深链，网页上的「登录客户端」唤不起 App（以前照搬 Windows 的说法）。

## 2026-11-06 · Linux 深链
- `linux/my_application.cc`：GTK 应用带上 `G_APPLICATION_HANDLES_COMMAND_LINE`；被深链（`miaomiaowu:` / `clash:` / `clashmeta:`）拉起而已经有一个 MeowX 开着时，`local_command_line` 只留网址这一个参数、返回 FALSE，由 GApplication 经 D-Bus 转给开着的那个（那边 `gtk` 插件交给 app_links 的 Linux 实现），转完就退出、不开第二个窗口；其余照旧走 activate。补一个 `command_line` 兜底（插件没接上时把窗口叫出来、返回 0）。
- `lib/common/link.dart` / `lib/main.dart`：App 没开着、被深链拉起时网址在启动参数里（app_links 的 Linux 实现只收别的进程转来的），`linkManager.initLinux` 记下、`initAppLinksListen` 时处理；app_links 的 Linux 接收端也在 main 里就挂上（它第一次用到才注册，首次启动免责声明没同意前 `initLink` 还没跑，转来的深链会丢）；Linux 上收到别的进程转来的深链先把窗口叫到前面（Windows 由 app_links 自己做）。
- `linux/packaging/package_linux.sh`：桌面入口 `Exec=… %u` + `MimeType=x-scheme-handler/miaomiaowu;…/clash;…/clashmeta;`（deb 装完由 update-desktop-database 登记）。
- 新增 `lib/meowx/app/linux_url_scheme.dart`：AppImage 没有安装步骤，每次启动（`Window.init`）写 `~/.local/share/applications/meowx-appimage.desktop`（只管深链、`NoDisplay`、带 `TryExec`：AppImage 删了桌面环境自己忽略），挪了位置下次启动跟着改。
- `lib/meowx/pages/me/account_card.dart`：Linux 未登录时的说明改回与 Windows 相同（网页「登录客户端」唤起 App）。
- 冒烟测试挪进 `linux/packaging/smoke_linux.sh`，多验三项：开着时 `xdg-open clash://…` 由第二个进程转交、开着的实例收到；没开着时 `xdg-open miaomiaowu://login…` 拉起 App 并拿到网址；AppImage 启动后登记了 `miaomiaowu://` 处理程序。

## 2026-11-06 · 喵窝 / MeowNest（主控内置的组网）与「组网」三选一（同 MeowX iOS / macOS）
- `lib/state.dart patchRawConfig`：写回规则表之前调 `applyNetworkingToConfig`（`lib/meowx/state/mesh.dart`）——喵窝开着或「组网」选了关闭时去掉订阅里 `type: tailscale` 的组网节点（指向它们的规则改 DIRECT、代理组里的引用去掉、删空的组补 DIRECT、`ts://<节点>` 的 DNS 策略去掉，配置照样合法）；喵窝开着时注入「喵窝」节点（`type: tailscale`，控制地址用主控 `mesh/status` 回的 `control_url`，`state-dir: meowx-mesh`，`accept-routes: true`；入网 key 只在这台设备还没登记时带、只在内存里）、喵窝的规则（100.64.0.0/10、MagicDNS 后缀、本账号站点网段）写进内核的 `priority-rules`（先于出站模式匹配，见下）、MagicDNS 后缀的 `ts://喵窝` 策略（fake-ip 时加进 fake-ip-filter）、TUN 路由放行喵窝网段。
- `lib/state.dart getCoreState`：安卓 VPN 的代理排除清单经 `meshNarrowBypass` 收窄（见下一条）。
- `lib/providers/state.dart`：
  - `updateParams` 的 TUN 经 `meshAdjustTun` 调整路由（安卓「绕过私有网络」时把喵窝的站点网段补进路由，桌面从排除的私网段里挖掉，否则 Windows TUN 下访问不了家里的局域网）；
  - `proxyState` 的系统代理排除清单经 `meshNarrowBypass` 收窄：喵窝开着时，盖住站点网段（含映射段）的按段通配条目（`192.168.*`、`10.*` 这类）换成不含站点那一段的十进制前缀通配（如 `192.168.*` 去掉 192.168.1.0/24 → 19 条），站点网段经系统代理交给喵窝；只在设置系统代理那一刻算，不改存着的清单，喵窝关掉自然恢复；和本机局域网重叠的站点本来就不接入，不会把用户的局域网推进代理；
  - `coreState` 带上系统代理排除清单（同样经 `meshNarrowBypass`）：Bettbox 这里原来没传 `bypassDomain`，`CoreState` 缺省是空列表，provider 一变化（ClashManager 监听后 `setState`）就把 `getCoreState` 设好的那份盖掉，安卓 VPN 的系统代理（`setHttpProxy` 的排除清单）实际一条都不排除、私网也走代理；喵窝关着时就是用户存着的清单（安卓上没有编辑入口，是缺省清单或备份恢复来的）；
  - `getVisibleGroups` 全局模式下 GLOBAL 不列 Tailscale 类型的节点（喵窝 / 订阅组网节点只被规则与 DNS 引用，选成全局出口就上不了网）。
- `lib/models/meow.dart`：`MeowSettings` 加 `mesh`（`MeowMesh`：开关、控制地址、MagicDNS 后缀、站点网段、设备名、主控里的设备编号、上次主控的回答）与 `tailscaleNodes`（订阅组网节点开关，缺省开）。
- `lib/enum/enum.dart` 的 `ActionMethod` 加 `meowTailscaleStatus`，`lib/models/generated/core.g.dart` 的枚举映射手动补一行（与 build_runner 输出一致）。
- 桥层：`core/constant.go` 加 `meowTailscaleStatusMethod`、`core/action.go` 加一个 case（goroutine 里取完回调），实现在 `core/meow_tailscale.go`：按出站名取内核里 tailscale 出站的状态（没启动的会先启动）。
- 内核子模块 `core/Clash.Meta`（已合进 meowx-core main 1bed399）：
  - 顶层可选 `priority-rules`（写法同 rules）：规则 / 全局 / 直连三种模式下都在 `resolveMetadata` 里先匹配，命中就用它的出站，没命中照旧按模式走；不写时行为不变（OpenWrt 版同样）。新文件 `tunnel/priority_rules.go`，`tunnel.go` 只多一处调用，`config.go` 多一个字段与解析，`executor.go` 多一处更新。
  - `outbound.TailscaleStatusByName`（`adapter/outbound/tailscale_status*.go`）：本机状态 / 地址、各对端（编号、地址、在线、直连地址 `CurAddr`、中继 `Relay`）；`tailscale.go` 只多登记 / 注销一行。不带 tailscale 的构建有空实现。
- `arb/*.arb` + `lib/l10n/`（`intl_utils:generate` 重新生成）：加 `meowNest`（简体「喵窝」、繁体「喵窩」、其它语言「MeowNest」）。
- 其余都在 `lib/meowx/`：主控接口（`panel/mesh.dart`：`mesh/status`、`mesh/enroll`、`mesh/devices`、`DELETE mesh/devices/{id}`，经加密通道）、配置改写 / 路由计算 / 排除清单收窄（`config/mesh_config.dart`，纯函数）、状态与入网（`state/mesh.dart`，内核状态 `state/tailscale_status.dart`）、「组网」页（`pages/settings/networking_page.dart`，含 Tailscale 组网节点的状态与直连 / 中继）、首页喵窝卡（`pages/dashboard/mesh_card.dart`）、「我的」入口、退出登录时关掉喵窝（`panel/account.dart`）。测试 `test/meowx/config/mesh_config_test.dart`、`test/meowx/pages/networking_page_test.dart`；内核测试 `tunnel/priority_rules_test.go`、`hub/executor/priority_rules_test.go`、`adapter/outbound/tailscale_status_test.go`。

## 2026-11-08 · 连接详情按嗅探域名加自定义规则（2026-10-22 写的分支，这天合入）
- `lib/models/common.dart Metadata`：多一个 `sniffHost`（内核 `/connections` 本来就带，旧模型丢掉了；生成文件 `common.freezed.dart` / `common.g.dart` 随之更新）。用户实报 Windows 上连接详情点「这个域名走 → 代理」后还是 DIRECT：TUN + redir-host 下 `host` 是按目标 IP 反查的 DNS 映射（同一 CDN IP 上最近被查的域名，浏览器自己走 DoH 时更对不上），默认嗅探（TLS 不改写目标、`force-dns-mapping` 开）把 SNI 记进 `sniffHost`，内核的域名规则只按它匹配（mihomo `RuleHost()`），照 `host` 加的规则永远不命中。
- 其余在 `lib/meowx/`：`connRuleHost`（`state/custom_rules.dart`）；动态页连接的主机、搜索、详情的「这个域名走」改按嗅探域名，两者不同时详情多一行「DNS 映射」（`pages/connections/connections_page.dart`）。

## 2026-11-08 · AkileCDN 白名单 + 「辅助功能」（五端同一份规格，MeowX 仓库 `Design/akile-whitelist.md`）
- `lib/models/meow.dart`：`MeowSettings` 加 `akileEnabled`（缺省关）、`akileKey`（AkileCDN 开放接口的 API Key）、`akileNodes`（新类型 `MeowAkileNode`：`{name, port, rule_id, label}`，按规则去重、最多 20 个）。本机偏好，退出登录不清；老配置没有这几项 = 关、没有 Key、没有节点。
- `lib/enum/enum.dart` 的 `ActionMethod` 加 `meowAkile`，`lib/models/generated/core.g.dart` 的枚举映射手动补一行（与 build_runner 输出一致）。
- 桥层：`core/constant.go` 加 `meowAkileMethod`、`core/action.go` 加一个 case（goroutine 里做完回调），实现在新文件 `core/meow_akile.go`：`op=rules` 用 Key 查 `GET /rules?listen_port=`（规格 §1.1 的宽松解析 + 按端口再过滤）；`op=report` 一轮上报——并发问 `ip.3322.net` / `myip.ipip.net` 查本机直连出口 IPv4（只按 IPv4 连、过滤私网 / 保留段），再对每个节点依次 `PUT /rules/<id>/entry-whitelist`，定时轮里出口 IP 与上一次成功写入的相同就跳过，429 / 401 / 403 时本轮剩下的不再发。全部请求走与 po0 / GGY 同一个 mihomo 直连 dialer（Android 经 socket protect 出 VPN、Windows TUN 下绑物理网卡），接口证书照常校验；结果与核心日志里的 Key 一律脱敏。测试 `core/meow_akile_test.go`（回环上的假服务器，只用假 Key）。
- 其余在 `lib/meowx/`：Key 解析 / 脱敏、节点、核心回包解析与文字在 `panel/akile.dart`，调度（启动、开关打开、换 Key 全部报；新加节点只报它；网络变化、回前台全部报；10 分钟定时轮）在 `state/akile_reporter.dart`，`app/meow_root.dart` 监听设置变化；新的「辅助功能」（`pages/settings/assist_page.dart`：手机是「我的」里一个入口行、宽屏是一个分组）把 po0 加白 / 自定义 po0 服务器 / GGY 加白 / GGY token 从「订阅同步」挪进来，加「AkileCDN 白名单」开关与「AkileCDN 节点」子页（`pages/settings/akile_nodes_page.dart`：API Key、节点与上一次结果、从当前订阅选节点再按端口查规则）；说明收进组标题旁的 ⓘ（`pages/me/me_kit.dart` 的 `MeSection.info`）。

## 2026-11-08 · 喵窝自定义设备名（同 MeowX iOS / macOS）
- `lib/models/meow.dart`：`MeowMesh` 加 `customHostname`（用户自定义的设备名，规范化过的；空 = 自动名：安卓机型 / 计算机名）。本机偏好，退出登录 / 退出喵窝都不清；老配置没有这一项 = 自动名。
- 其余在 `lib/meowx/`：校验 / 生效名字 / DNS 名预览是 `config/mesh_config.dart` 的纯函数（`parseMeshCustomHostname` / `meshEffectiveHostname` / `meshDnsName`）；入网与生成运行配置时自定义名优先，保存时喵窝开着就重新应用配置（内核重建喵窝节点，新节点启动时把新名字作为 Hostname 报给控制服务器，Headscale 跟着改设备名、撞名自动加 -1）（`state/mesh.dart` 的 `setCustomHostname`）；「组网」页「设备名」一行可就地修改（`pages/settings/networking_page.dart` 的 `MeshHostnameRow`，没开喵窝时在「喵窝设备名」分组里先设好）。没动 Bettbox 底层与内核。

## 2026-11-16 · 入口即时切换 + 订阅自动更新（五端同一份规格，MeowX 仓库 `Design/entry-realtime.md`）
- 主控实时通道从 Dart 挪进内核（子模块升级到 meowx-core `efe7527`：`component/panelrt` 的加密 WS 通道 + `component/entryoverride` 入口覆盖表，所有节点拨号路径都认、下线的入口 IP 当场关连接、落盘 `entry-overrides.json`）。安卓上界面被收、VPN 服务在后台跑时通道照样活着；以前 Dart 的 `RealtimeClient` 去掉（同一主控只连一条，主控每个用户最多 16 条）。
- 桥层：`core/action.go` 加一个 case，实现在新文件 `core/meow_realtime.go`（动作 `meowRealtime`：configure / status / entries / note / clear / kick / pending / ack；常量也在这个文件里）。Dart 交来的通道配置落盘 `<数据目录>/meowx-realtime.json`（0600），只在代理运行时接到内核上：`core/hub.go` 的 `handleStartListener` / `handleStopListener` 各多一行 `meowRealtimeSetRunning`；磁贴 / 开机直接起 VPN、界面没开过时用落盘的那份。内核的订阅变更回调记进待更新队列（落盘 `<数据目录>/realtime-pending.json`）并推一条 `meowSubChanged` 消息，Dart 处理完再 ack——界面不在时消息没人收，队列留着，界面回来（启动完成 / 回前台 / 下一条消息）时补上。安卓换网由 VPN 服务的换网回调经 netreset 直接叫醒通道（`netreset.Register(panelrt.Kick)`），不经 Dart。测试 `core/meow_realtime_test.go`。
- `lib/enum/enum.dart` 的 `ActionMethod` 加 `meowRealtime`，`lib/models/generated/core.g.dart` 的枚举映射手动补一行（与 build_runner 输出一致）。
- `lib/clash/message.dart`：`meow` 开头的消息类型不进 `AppMessage.fromJson`（`AppMessageType` 不认识会抛错），由 `lib/meowx` 直接听 `controller.stream`。
- `lib/common/request.dart`：`getFileResponseForUrl` 多一个可选的 `extraHeaders`（推送触发的重拉带 `mmwx-refresh: push`）。
- `lib/models/profile.dart`：`Profile.update` 多一个可选的 `requestHeaders`；内容写盘后记下主控的应答头 `mmwx-sub-key` / `mmwx-sub-rev` / `mmwx-realtime-url` / `mmwx-realtime`（没有就记空；订阅键只认应答头，不从地址猜），存 `<数据目录>/meowx-sub-meta.json`（不进偏好、不跟 WebDAV 备份走）。
- 其余在 `lib/meowx/`：纯逻辑 `config/subscription_meta.dart`（主控地址规范化、要连哪些主控：登录了用会话 token，没登录的主控用订阅给的只读凭证、一个主控一条、优先当前在用的订阅；一条订阅变更要重拉哪些档）；`state/subscription_meta_store.dart`（应答头落盘）；`state/realtime_sync.dart`（登录状态 / 订阅档 / 应答头变了就重配内核通道，不再连的主控清掉它指定的入口；订阅待更新队列：逐个重拉、内容真变了且是当前档才按 `setProfileAndAutoApply` 应用，同一档 30 秒内只拉一次，失败的按 1、2、4… 分钟重试；桌面换网叫醒通道；节点页看得见时每 30 秒取一次入口覆盖表）；`panel/realtime.dart`（内核调用与回包解析）；退出登录时清掉这个主控指定的入口（`panel/account.dart`）；节点格上「主控指定入口」小标（`pages/proxies/entry_badge.dart`，点开 / 悬停看「主控指定入口 IP · 切换时间」）。测试 `test/meowx/config/subscription_meta_test.dart`、`test/meowx/panel/realtime_test.dart`、`test/meowx/state/realtime_sync_test.dart`；删掉旧 Dart 通道的 `test/meowx/panel/realtime_backoff_test.dart`。

## 2026-11-17 · M3 Expressive 改版 + 删除 Bettbox 原界面 + 可选「X」图标
- 界面整体按 Material 3 Expressive 重做（底栏液态玻璃保留），都在 `lib/meowx/`；Bettbox 的提示条（`lib/manager/message_manager.dart`）配色改成 M3 snackbar（inverseSurface 底），进出动画由 `animations` 包的 FadeThroughBox 换成 `AnimatedSwitcher`。
- **删除 Bettbox 原界面**：`lib/views/`、`lib/pages/`、`lib/widgets/` 整个删掉（MeowX 的「高级」页早已取代它们）。底层还在用的部分：
  - 代理测速调度（`DelayTestCoordinator` / `delayTest` / `proxyDelayTest`，原 `lib/views/proxies/common.dart`）挪到 `lib/common/delay_test.dart`，只给旧代理页排版用的几个函数没搬；
  - 通用对话框 `CommonDialog`（`controller.dart` / `state.dart` 的提示框用）、代码编辑页、录快捷键、网络图标、IP 详情、跟到底的列表挪进 `lib/meowx/`（编辑页外壳换成 Scaffold / PopupMenuButton / PopScope / ListTile，编辑器本体与查找面板照旧）；
  - `lib/common/system.dart`：Linux 提权时的管理员密码框换成文件内一个最简的 `_PasswordDialog`（原 `InputDialog`）；`lib/common/scroll.dart` 的桌面滚动条直接写 `Scrollbar`（原 `CommonScrollBar`）；`lib/common/context.dart` 去掉 `commonScaffoldState`；
  - `lib/common/navigation.dart`：只剩 toPage 要 push 的几页（请求记录 / 资源 / 脚本 / 高级），都是 MeowX 自己的页面；`lib/manager/app_manager.dart` 删掉 Bettbox 桌面侧栏 `AppSidebarContainer`（MeowX 壳自带导航，它一直原样返回子组件，却在每次导航状态变化时重建），`lib/application.dart` 跟着去掉这一层；
  - `lib/controller.dart` 删掉只给旧覆写页用的 `handleAddOrUpdate`；`lib/enum/enum.dart` 的 `DashboardWidget` 不再带对应的仪表盘组件，只留取值（设置里存着它们）。
- **内存 / 后台**：Bettbox 首页「网络检测」「流媒体解锁」格子没有了，`lib/state.dart` 的 `hasNetworkDetectionWidget` / `hasMediaUnlockWidget` 一律为 false，`app_manager.dart` 不再在启动 / 回前台 / 换节点时触发这两项后台检测（首页出口 IP 是 MeowX 自己的）；`lib/main.dart` 不再在启动 5 秒后预载代码编辑器的 Rust 库（进编辑页时才加载）。模拟器冷启动 PSS 约 217MB → 213MB，Dart 代码 17.6MB → 15.6MB。
- `pubspec.yaml`：去掉只给旧界面用的 `animations`、`emoji_regex`、`defer_pointer`、`google_nav_bar`、`web_socket_channel`；删掉关于页的贡献者头像 `assets/images/avatars/`。
- **可选 App 图标「X」三款**（双色 / 墨底 / 渐变，设计稿 `design/brand/icon-x.svg`）：`AndroidManifest.xml` 加 `MainActivityXDuo` / `XInk` / `XGradient` 三个默认停用的 alias（同 M 图标）；`AppPlugin.kt` 的图标表、`NotificationComponentCache.kt` 的通知入口各加三项；自适应图标资源由 `scripts/make-x-icons.py`（几何在 `scripts/x_icons.py`，MeowX iOS 用同一份）生成：位图背景层 + 前景层 + 单色层。
- 首页「喵窝」卡用普通卡片底色，并可在「首页卡片」里关掉（`lib/models/meow.dart` 的 `HomeCard` 加 `mesh`）；入口覆盖小标按 server + 端口认（主控新字段 `ports`，内核对应改动在 meowx-core 分支 `feat/entry-ports`），只有一个入口 IP 时不显示。

## 2026-11-18 · 界面与 iOS 对齐（分支 feat/ios-align）
- `setup.dart`：打包时取内核子模块的 `git describe --tags --always`，以 `--build-dart-define=MEOWX_CORE_VERSION=…` 传进来，「关于」页显示「核心版本」（内核本身没有版本号接口，`constant.Version` 为空）。取不到就不传、不显示。
- `lib/models/meow.dart`（MeowX 的设置模型）：`NodeCardSize` 加回 `compact`（生成文件 `meow.g.dart` 的枚举表跟着重新生成）；`HomeCard` 里下载排到上传前面（只影响「首页卡片」设置里的顺序，存的是名字）。
- 「记录日志」改成只调内核日志等级（开 = debug、关 = warning），内核日志一直订阅：没有改 Bettbox 的订阅逻辑，而是在 `lib/meowx/app/meow_root.dart` 启动时把 `appSetting.openLogs` 置为 true（老用户关着开关时日志等级从缺省的 error 放到 warning）。
- 其余都在 `lib/meowx/`；拨号失败记录靠解析内核 warning 日志，未改内核。

## 2026-11-20 · 拉订阅换路重试（分支 feat/sub-fetch-retry）
- `lib/common/request.dart`：拉订阅（`_getResponseForUrl`，导入 / 刷新 / 账户订阅 / 主控推送重拉 / 到期同步与脚本、规则文本都经它）不再自己持有两个 Dio，改调 `lib/meowx/net/subscription_fetch.dart` 的 `SubscriptionFetcher`：连接层失败（握手被掐、连接被重置 / 关闭 / 拒绝、超时）依次换「经本机代理 → 直连 → 加密 DNS 解析后按 IP 直连（SNI 与证书校验按原域名）」，连接阶段合计 25 秒；全部失败抛给人看的一句话（以前是 `DioException [unknown]: null`）。删掉了 `_clashDio` / `_directSubscriptionDio` / `_isNetworkFailure`（以前握手被掐不算网络失败，连「经内核失败 → 直连」那一次都不重试）。经本机代理 / 直连两条路照旧接受任何证书（全局 `BettboxHttpOverrides` 的行为，没改）。起因是 Windows 用户在「直连」档下导入订阅报 `HandshakeException: Connection terminated during handshake`。

## 2026-11-21 · 喵窝白名单直连（分支 feat/mesh-whitelist-direct，规格 MeowX 仓库 `Design/meshnet-whitelist-direct.md`）
- `lib/models/meow.dart`（MeowX 的设置模型）：`MeowMesh` 加 `whitelistViaMesh`（「白名单节点经喵窝连线」，缺省开，老配置没有这个键也算开；本机偏好、退出登录不清）。
- `lib/models/profile.dart`：`Profile.update` 发请求前经 `meowSubscriptionRequestHeaders`（`lib/meowx/state/mesh_whitelist.dart`）补请求头：登录过的主控的订阅（同主机、上次应答头里的实时通道地址是这台主控、或没有那个应答头时路径像主控订阅）带 `X-MeowX-Mesh: on|off`，别家订阅原样。
- 其余在 `lib/meowx/`：纯逻辑 `config/mesh_whitelist.dart`（on 的条件、本主控订阅的认法、运行配置里 `_mmwx-mesh` 节点：on 时加 `dialer-proxy: 喵窝`（已有的不覆盖），off 时拿掉并摘掉分组成员、空组补 DIRECT、rules / sub-rules 里目标是它们的规则（含 AND / OR / NOT）整行删掉，两种都去掉私有字段）；`state/mesh.dart`（生成运行配置时接在「组网」改写之后；on / off 变了重拉当前在用的本主控订阅，拉不到就按新状态重新生成配置；喵窝管理接口按 HTTP 码分别处理：401 登录续期、403 / 409 重查 status、429 / 503 退避、502 只提示不清状态）；`panel/client.dart` 加 `rpcWithStatus`（带回 RPC 保留的业务状态码）；`panel/mesh.dart`（status 的 `access_scope` / `device_limit` / 预留的 `servers`，共享设备的 `dns_name` / `pending_routes` 与站点路由器）；「组网」页的访问范围、设备上限、站点路由器、可用服务器与开关（`pages/settings/networking_page.dart`），节点格的「喵窝」小标（`pages/proxies/mesh_badge.dart`）。没动内核。
- 2026-11-25 拉本主控订阅不被自己的代理卡住（同 MeowX Android Rust 版 344b896）：关掉「白名单节点经喵窝连线」后，账号的节点又全是只认白名单 IP 的服务器时节点全连不上，App 自己的请求也在 VPN / 虚拟网卡里、被内核按规则送进这些节点，拉订阅的「直连」那一路跟着连不上，再打开开关也拉不回喵窝版节点（只能先断开）。
  - `lib/common/request.dart`：`SubscriptionHttp` 传 `bypassDirect`（`_vpnBypassDirect`）：「直连」那一路 Android 上 VPN 开着时交给原生层、Windows / Linux 内核起着时交给内核发；都不适用时照常 Dart 直连。请求头没有 UA 时补 `globalState.ua`（这一路不经 HttpClient，不补就发系统缺省 UA，主控不给官方内核才支持的节点）。
  - `lib/plugins/vpn.dart`：静态 `Vpn.directFetch`，用一个不设 handler 的 `vpn` 通道（界面引擎里没有 `vpn` 实例，也不能 new `Vpn`）。`lib/enum/enum.dart`：`ActionMethod.meowDirectFetch`。
  - `android/…/plugins/VpnPlugin.kt`：`directFetch` 方法（VPN 服务在跑时挑一个物理网络，已验证的优先，复用原有的 `getActivePhysicalNetworks`）；新文件 `DirectFetch.kt`（`Network.openConnection`，DNS 一起走物理网络）。
  - `core/action.go`：`meowDirectFetch` 动作；新文件 `core/meow_direct_fetch.go`（与 po0 上报同一条直连路：mihomo 直连 dialer + `DirectHostResolver`）。
  - `lib/meowx/net/subscription_fetch.dart`：`bypassDirect` 钩子与原生 / 内核应答转 `Response`（`nativeResponse` / `coreResponse`）。

## 2026-11-28 · 喵窝设备中继：路径上报与展示、远程开关中继（分支 feat/mesh-peer-relay，MeowX 仓库 `Design/mesh-peer-relay.md` §2 / §4）
- `arb/intl_zh_CN.arb`、`intl_zh_TC.arb`、`intl_en.arb` + `lib/l10n/`（`intl_utils:generate` 重新生成；别的语言回落英文）：加 `meshPath*` / `meshDevice*` / `meshRelay*` 等约 65 条（路径文字、设备详情、中继设置）。生成器顺带给已有的带参数消息重新编号（`m7` → `m16` 这类），内容不变。
- 内核子模块 `core/Clash.Meta`（meowx-core 分支 `feat/mesh-peer-relay-status`）：`TailscalePeerStatus` 多带 `peerRelay`、`rxBytes`、`txBytes`、`lastHandshake`（从 `ipnstate.PeerStatus` 原样取，零值不输出）；桥层 `core/meow_tailscale.go` 不用改。
- 其余都在 `lib/meowx/`：带 HTTP 状态码的加密 RPC（`panel/client.dart` 的 `rpcWithStatus`，`rpc` 改为它的包装）、设备中继接口与解析（`panel/mesh_relay.dart`：`POST/GET /user/mesh/paths`、`GET /user/mesh/relay`、`PUT /user/mesh/devices/{id}/relay`，404 后同一主控 1 小时内不再调）、`mesh/status` 的 `device_relay`（`panel/mesh.dart`、`state/mesh.dart`）、路径上报（`state/mesh_path_reporter.dart`，`app/meow_root.dart` 按喵窝运行状态启停）、读取与中继设置（`state/mesh_relay.dart`）、界面（`pages/settings/mesh_relay_pages.dart`、`networking_page.dart` 的设备行，文案 `mesh_relay_text.dart`）、`state/tailscale_status.dart` 的新字段与路径顺序（设备中继 > 直连 > 中继服务器）。测试 `test/meowx/panel/mesh_relay_test.dart`、`test/meowx/state/mesh_path_reporter_test.dart`、`test/meowx/pages/mesh_relay_pages_test.dart`；内核测试 `adapter/outbound/tailscale_status_test.go`。

## 2026-11-28 · 喵窝：中继设备显示名字、节点喵窝小标的链路气泡（分支 feat/mesh-peer-relay，MeowX 仓库 `Design/mesh-peer-relay.md` §2.4）
- 内核子模块 `core/Clash.Meta`（meowx-core `feat/mesh-peer-relay-status` f002efa）：走设备中继的对端多带 `peerRelayVia`（中继 IP 对本机设备列表里各设备上报的端点认出的设备名；同一公网 IP 后面不止一台时只认授权给本机的中继，仍不止一台就为空，不看端口）。桥层不用改。
- `arb/intl_zh_CN.arb`、`intl_zh_TC.arb`、`intl_en.arb` + `lib/l10n/`（`intl_utils:generate` 重新生成）：加 `meshVia*`（气泡文案），去掉 `meshPathViaRelayAddr`（认不出中继设备时只写「经设备中继」、不带 IP）。
- `lib/meowx/theme/meow_dialog.dart`：`showMeowPopover` 加可选的 `titleLeading`（标题前的小图标）。
- 其余在 `lib/meowx/`：`state/tailscale_status.dart`（`peerRelayVia`、`meshShortName`）、`state/mesh_relay.dart`（中继名本机认出的优先、再用主控的；本机有这台但判不出时写「空闲」，不再拿主控旧记录顶上）、`panel/mesh_relay.dart`（`linkToIp`：本机到某台服务器的主控记录）、`config/mesh_whitelist.dart` + `state/mesh.dart`（记下白名单节点的 server、`pollEngine`）、`pages/proxies/mesh_badge.dart`（小标点开看链路的气泡）。测试 `test/meowx/pages/mesh_badge_test.dart` 等。

## 2026-12-02 · 主控通知：实时通道的事件发成系统通知（分支 feat/panel-notices，五端同一份规格，MeowX 仓库 `Design/panel-notices.md`）
- 内核子模块 `core/Clash.Meta`（meowx-core 分支 `feat/panel-notices` 479fa3c）：`component/panelrt` 新增 `SetNoticeCallback`——经 WS 推来、换上了的 `entry_failover`（带 IP 变没变 / 端口变没变 / 键在不在当前配置里）与带标题的不认识的消息交给外壳；连上时的快照、拉取来的不交。`entryoverride.Result` 多三项。
- 桥层 `core/meow_realtime.go`：注册这个回调，推一条 `meowPanelEvent` 消息给 Dart（`type` 以 meow 开头，Bettbox 的消息分派不管它）。
- `plugins/tray_manager/windows/tray_manager_plugin.cpp`：加方法 `displayBalloon`（托盘图标的气泡通知，Windows 10 起系统显示成 Toast；标题 63 字 / 正文 255 字以内）。Dart 侧不改插件，直接调它的通道。
- `android/app/src/main/kotlin/com/appshub/bettbox/MainActivity.kt`：界面引擎多挂一个 `MeowXNoticePlugin`（新文件 `meowx/MeowXNoticePlugin.kt`：通道 `meowx/notice`，发到通知渠道「主控通知」（重要性：默认），点通知打开 App；`requestPermission` 弹安卓 13+ 的通知权限框）。`POST_NOTIFICATIONS` 清单里本来就有。
- `pubspec.yaml`：`dbus` 从间接依赖写成直接依赖（Linux 上经会话总线调 `org.freedesktop.Notifications`，版本不变）。
- `lib/models/meow.dart`：`MeowSettings.panelNotices`（缺省开）。
- 其余在 `lib/meowx/`：纯逻辑 `panel/panel_notice.dart`（哪些事件通知、文字、同一个键 5 分钟一次的节流）；`state/system_notifier.dart`（各平台的出口）；`state/panel_notices.dart`（开关、接 `meowPanelEvent`、拨开开关时申请通知权限——安卓每次启动底层已申请过一次，不再自动弹第二次）；`state/realtime_sync.dart`（主控推送触发的重拉内容真变了就发「订阅已更新」）；「订阅同步」里的开关行「主控通知」（`pages/me/settings_rows.dart`）。界面不在时（安卓上 VPN 服务在后台跑）入口切换不通知；订阅变更等界面回来重拉后照样通知。测试 `test/meowx/panel/panel_notice_test.dart`、`test/meowx/state/panel_notices_test.dart`。

## 2026-12-02 · 本地规则：连接里选「代理 ▾ 代理组」+ 同步到主控（分支 feat/local-rules，五端同一份规格，MeowX 仓库 `Design/local-rules.md`）
- `lib/models/meow.dart`（MeowX 的设置模型）：`MeowCustomRule` 加可选的 `group`（只对「代理」有意义；null = 跟随主代理组，不带组的不写这个键，旧数据不用迁移）。键名 `customRules` 沿用，界面上「自定义规则」改叫「本地规则」。
- 没动 Bettbox 的其它文件、没动内核：`lib/state.dart` 里原有的 `captureMainProxyGroup` / `meowRuleTable` 两处调用不变，新逻辑在它们里面（`lib/meowx/`）。
- 其余在 `lib/meowx/`：
  - `state/custom_rules.dart`：`localRule`（建规则，别的动作清掉组）、`resolveCustomRule`（去向：指定的组不在当前配置里 = 不生效、不退回主代理组）、`customRuleLine(s)` 多一个 `groupExists`、`selectableProxyGroups`（菜单里可选的组：订阅顺序，去掉 `hidden: true` 与 GLOBAL）/ `proxyGroupNames`、`customRuleDisplay`（界面上的去向与不生效的原因）；`captureMainProxyGroup` 顺带记下交给内核的那份代理组（`appliedProxyGroups`）。
  - `config/meow_patch.dart`：生成前置规则时按交给内核的那份 `proxy-groups` 校验指定的组，不在的不生成（mihomo 遇到不存在的规则目标整份配置失败）。
  - `panel/local_rules.dart`（纯逻辑）：线上格式与请求体、`preview` / `sync` 应答的宽松解析（含 `template_only`、`template.skipped`、`rules[].reason`）、HTTP 状态码到提示的映射（404 = 主控太旧、401 = 登录过期）、本机同步状态（按「主控主机|订阅键」，指纹 = `动作|组`）、能不能同步的判断与原因、同步页上的文字。
  - `panel/client.dart`：`rpcWithStatus` 遇到内层应答不是 JSON（老主控对不认识的路径回纯文本 404）不再抛 FormatException，带回状态码与空 body。
  - `state/local_rules_sync.dart`：预览 → 确认 → 写入的状态机、只带 `remove` 的删除、同步状态存 SharedPreferences（`meowx.localRulesSync`，本机偏好）。订阅键取拉订阅时记下的 `mmwx-sub-key`（`subscriptionMetaStore`），「是不是登录的这台主控的订阅」用喵窝白名单那套认法（`isOwnPanelSubscription`）。
  - 界面：`pages/settings/custom_rules_page.dart`（本地规则页：同步行、去向 / 已同步 · 未同步、编辑框里「代理组」、删已同步的规则时问要不要也从主控删）、新文件 `pages/settings/local_rules_sync_page.dart`（同步到主控）、`pages/connections/conn_rule_card.dart`（「代理 ▾」点开组菜单，按钮下小字是实际走的组；「当前规则 X → 去向」）、`pages/me/settings_rows.dart`（入口改名）。文字与 iOS / macOS 逐字一致，不走 intl。
  - 测试 `test/meowx/panel/local_rules_test.dart`（对照 MeowX 的 `LocalRulesTests`，含主控真实应答原文）、`test/meowx/state/local_rules_sync_test.dart`、`test/meowx/pages/custom_rules_test.dart`。
- 2026-12-02 追加（同一分支）：
  - `arb/intl_zh_CN.arb`、`intl_zh_TC.arb`、`intl_en.arb` + `lib/l10n/`（`dart run intl_utils:generate` 重新生成；别的语言回落英文，生成器顺带给已有的带参数消息重新编号、内容不变）：加 `localRules*` 101 条——本地规则页、同步到主控页、连接详情「这个域名走」三处的全部文字。简体逐字等于 MeowX，英文照 MeowX 的 `Localizable.xcstrings`，繁体按简体对转。
  - `lib/meowx/pages/settings/local_rules_text.dart`（新）：`LocalRulesText`，同喵窝设备中继的 `MeshRelayText`（走 arb，多语言没加载时用简体回落）。纯逻辑不再出给用户看的句子：`panel/local_rules.dart` 的不能同步原因是 `LocalRulesUnavailable`、出错是 `LocalRulesFailure`，去向 / 说明 / 小结都由 `LocalRulesText` 按值拼（不要 BuildContext 也能验）。日志里的那一行仍是简体。
  - 编辑框（`showCustomRuleEditor`）：文字逐字同 MeowX 的 `CustomRuleEditor`（输入框提示与说明、「匹配方式」及其说明、「动作」、「代理组」、不合法的提示、取消 / 保存，没输入时保存不可点）；编辑时多一个「删除规则」（已同步的同样问要不要也从主控删）。`state/custom_rules.dart` 的 `customRuleHostInvalidMessage` 随之删掉。
  - 编辑框内容定宽 400（`customRuleEditorWidth`）：AlertDialog 按固有宽度排版，而分段里的 LayoutBuilder 报不出固有宽度，debug 包在屏宽超过 360 时会抛「LayoutBuilder does not support returning intrinsic dimensions」（release 不抛）。窄屏上照旧是屏宽 − 80。
  - 测试：`test/meowx/pages/local_rules_text_test.dart`（简体回落逐条等于 arb 的 zh_CN、三种语言都接上了、由值拼出来的句子），`custom_rules_test.dart` 加编辑框在 400 / 412 / 840 / 1280 宽下不抛例外、编辑框里删除、英文界面。
  - 2026-12-03：连接详情与编辑框里「匹配方式」分段的顺序统一成 MeowX 的——「含子域名」在前（缺省选它）、「仅此域名」在后（以前相反）；文字不变。

## 2026-12-03 · 允许喵窝里的设备访问这台电脑（Windows / Linux；对应 OpenWrt 版「允许喵窝里的设备访问路由器本身」）
- 起因：内核里的喵窝是用户态的 tsnet，没有系统网卡——别的设备连这台电脑的喵窝地址，连接到了 tsnet 的协议栈却没有人接，连不上。
- `lib/models/meow.dart MeowMesh`：加 `acceptInbound`（缺省关；本机偏好，退出登录 / 退出喵窝都不清；老配置没有这个键 = 关）。
- 其余都在 `lib/meowx/`：
  - `config/mesh_config.dart`：`MeshInjection.acceptInbound`——开着时注入的喵窝节点多一个键 `accept-inbound: true`；`meshAcceptInboundOn`（只在桌面且开关开着时生效，安卓设置里就算有值也不带）。
  - `state/mesh.dart`：`MeshRuntime.acceptInboundSupported`（Windows / Linux；单测里一律当没有，同 `isLinuxDesktop` 的做法）、`meshAcceptInboundSupportedProvider`、`MeshController.setAcceptInbound`（写设置；喵窝开着时重新应用配置，内核按新配置重建喵窝节点，同改设备名）。
  - `pages/settings/networking_page.dart`：「组网」页选了喵窝时、「本机地址 / 设备名」那一节下面多一个开关「允许喵窝里的设备访问这台电脑（远程桌面、SSH、文件共享…）」与一行说明（`MeshAcceptInboundSection`，只 Windows / Linux 显示；文字写死简体，同这一页别的行）。别的设备连的就是上面「本机地址」那一行，不另外重复显示。
- 内核（meowx-core，子模块）：tailscale 出站认 `accept-inbound`——别的设备发到本机喵窝地址（v4 / v6）的 TCP / UDP 转到**本机物理网卡地址**的同一端口（不转到 127.0.0.1：只绑回环的服务不暴露），内核自己监听的端口（代理入站、控制接口、DNS）不转，本机没人监听时对端直接收到 RST；同时在转的 TCP / UDP 各 256 条为限。旧内核不认识这个键、忽略它（开关拨了也不生效）。
- 测试：`test/meowx/config/mesh_config_test.dart`（节点带不带这个键、安卓不带、设置读写）、`test/meowx/state/mesh_accept_inbound_test.dart`、`test/meowx/pages/networking_page_test.dart`（桌面显示并能拨、安卓不显示、没选喵窝不显示）。

## 2026-12-03 · 节点改名后记住选择：按节点标识认回（分支 feat/selection-identity，与 MeowX（Swift）同一套规则）
- 起因：主控把流量 / 到期写进节点名、名字天天变；组的选择按名字记，订阅一更新各组就跳回第一个成员。2026-11-27 的 `fix/selection-rename`（9a65d2b）在保存订阅文件时按「位置 / 内容指纹 / 类型+服务器+端口 / 去掉尾缀的名字」四步比对新旧两份订阅迁名字，这次换成 MeowX 定下的「节点标识」一套机制，那四步比对整个删掉。
- `lib/models/profile.dart`：
  - `Profile` 加 `selectedNodeIds`（JSON 键 `meow-selected-node-ids`，节点名 → 标识；老数据没有这个键 = 空），`generated/profile.freezed.dart` / `profile.g.dart` 随之重新生成。
  - `saveFile` 与 `saveFileWithString`（以前只有前者）写盘前经 `_meowResolveSelections`：读旧文件、在后台 isolate 跑 `resolveSelections`，选择与标识一起写回档案。
- 其余在 `lib/meowx/state/`：`node_identity.dart`（新，标识算法，逐字同 Swift `OutboundManager.nodeIdentities`：`类型|服务器|端口`，撞入口时带凭据 SHA-256 前 4 字节 `|k…`，凭据也一样才带名字）、`selection_sync.dart`（`renamedNodes` / `remapSelections` / `baseNodeName` 删掉，换成 `resolveSelections`；`syncSelectionsFromCore` 不变）。
- 9a65d2b 里「保存的节点不在组里时不写回第一个成员」那部分（`syncSelectionsFromCore`、`GroupExt.remembers` / `currentSelected`、`core/meow_select.go`）保留：节点下架时选择原样留着，靠它不被第一个成员盖掉。
- 行为变化：同一个入口、凭据也相同、只靠 SNI 分流（或内容完全一样）的几个节点，以前「整份只差名字时按位置认」「按去掉尾缀的名字认」，现在不认、保持原样（与 MeowX 一致）。
- 测试：`test/meowx/state/node_identity_test.dart`（夹具与期望值来自 Swift 实跑）、`test/meowx/state/selection_sync_test.dart`。

## 2026-12-04 · Windows / Linux：窗口按钮挪回顶上单独一条窗口栏
- 起因：按钮并进页面标题行时（2026-10，见上面 Linux 那条），窗口缩小再往下滚，首页电源键滚到标题行右边、正好在最小化 / 最大化按钮底下，点击互相抢。
- `lib/manager/window_manager.dart`：`WindowHeaderContainer(merged:)` 换成 `desktopControls:`，开着时用 `DesktopWindowFrame`（`lib/meowx/app/window_controls.dart`）包住整个 App：顶上一条 40 高、可拖动的窗口栏，按钮在右端，页面在它下面；`WindowHeader(merged:)` 改名 `controlsOnly:`。按钮样式是 2026-11-21 的桌面打磨版（36×32、悬停底色、关闭键悬停变红）；按钮在 Navigator 外面、上面没有 Overlay，所以不带提示文字。
- `lib/application.dart`：桌面传 `desktopControls`；Android 模拟器的桌面预览（`MEOWX_PREVIEW_DESKTOP`）同样包这条栏（按钮是假的）。
- `lib/common/navigator.dart`：二级页不再包 `WindowPageFrame`（已删）。
- 其余在 `lib/meowx/`：页面标题行不再给按钮让位置（`windowControlsReserve` 等常量删掉），仍可拖动窗口；栏的底用 `MeowPageBackground`（与页面底同一套 token，跟着亮 / 暗与视觉主题）。
- 测试：`test/meowx/pages/dashboard_page_test.dart`（缩小窗口、把电源键滚到列表顶边，电源键与最小化按钮各自只响应自己的点击；栏的底在亮 / 暗 × 三个视觉主题下都等于页面底）。

## 2026-12-04 · Android：VPN 被系统收掉后能恢复、起停失败收干净、「休眠时暂停」缺省关（与 meowX-android 同一组改动）
- 「休眠时暂停」（`dozeSuspend`）缺省从开改成关：`lib/models/config.dart` 的 `VpnProps` 与 `generated/config.freezed.dart` / `config.g.dart`（build_runner 结果，只改了这一个缺省值）。新装与没存过这一项的旧配置都按关、锁屏进 Doze 后保持连接；存过的偏好照旧。
- `modules/SuspendModule.kt`：开着时也只在「屏幕关、设备进入 Doze、且 MeowX 没有被加进电池优化白名单」时才暂停；去掉 API 23 的版本判断（minSdk 26）。
- 被杀后恢复：上面 2026-10-22 拣选的上游 `60c9862e` 做法（连上后对 `BettboxVpnService` 再 `startService`）换掉——TUN 一没 Android 就解绑 VpnService，START_STICKY 实际救不回来。现在 `VpnPlugin.kt` 连上后另起 `BettboxService` 作 started 服务（`startVpnCoreService`）；`services/BettboxService.kt` 的 `onStartCommand` 在被系统重启时按 quick 启动重新拉起服务引擎（正在停止或 VPN 权限已被收回时不拉起、`START_NOT_STICKY` 结束），`fairMemoryHelper` 挪到 `onBind` 注册，`onDestroy` 只在起过前台时 `stop()`。
- `lib/main.dart`：quick 启动时没有当前订阅就把 VPN 停掉（以前直接 return，服务与通知留着）。
- 起停失败收干净：启动途中发现 VPN 权限被收回、启动流程出错、拿不到 TUN，一律走 `handleStop` 并通知界面「启动失败」（以前只改状态；权限被收回时也不再弹授权框后自动重连）。
- `handleStop` 去掉 `force` 参数（`VpnPlugin.kt`、`GlobalState.kt`、`plugins/ServicePlugin.kt` 的调用处跟着改）：按「正在停止」（`isStopping`）去重，每次都停掉 `BettboxService` 与 VPN 服务，并清掉智能停止标记。
- 测试：`test/models/vpn_props_test.dart`（缺省、旧配置没有这一项、存过的值）。只编过 Kotlin（`./gradlew :app:compileDebugKotlin`），没在真机上验被杀后恢复。

## 2026-12-16 · po0 加白接口 v1 / v2 版本切换（规格 MeowX 仓库 Design/po0-v2-clients.md）
- `core/meow_po0.go`：`meowPo0Report` 按上报地址的形状分版本（`meowPo0IsV2`：路径以 `/firewall.php` 结尾、查询串有 serviceId 与 token = v2）。v1 照旧 POST + 跳过证书校验；v2 是 GET、证书照常校验、只按 IPv4 连、不跟跳转。失败不换另一版。桥接参数不变。
- 同文件的 `meowPo0Redact`：查询串 `token=` 与散落的 `pgnfw_…` 也换成脱敏写法（以前只换 `/api/firewall/<token>` 那段，v2 的 token 会原样进日志）。
- `lib/models/meow.dart`：`Po0CustomServer`、`Po0PanelOverride` 加 `version`（`Po0Version`）与 `serviceId`（JSON 键 `service_id`），都可以没有；没有的不写，老数据读写不变。
- 其余在 `lib/meowx/`：地址拼法 / 版本识别 / 粘整条链接 / v2 判定在 `panel/po0.dart`；`state/po0_reporter.dart` 收到内核的 `po0_changed`（`meowPanelEvent`）或订阅变更时重拉列表（30 秒内合并），日志文字改用 `Po0Result` 的结论；`pages/settings/po0_servers_page.dart` 加「接口版本」，自己添加的条目点一行改成整条可改（以前只能改备注）。
- `po0_changed` 要内核 meowx-core 带 `po0_v2` 能力的版本才有（子模块指针发版时升）；旧内核下靠每 10 分钟那轮重拉。

## 2026-12-16 · 批量测速在发请求之前排队：节点慢或死节点多时，正常节点不再被误判超时
- `lib/common/delay_test.dart`：`delayTest`（节点页「全部测速」、代理组测速钮、托盘菜单）不再按 `concurrencyLimit`（缺省 250）一批批发，改为共用 `DelayTestGate` 的 50 个名额，空出一个补一个；单独点一个节点不排队。原因：核心的测速并发就是 50（`core/common.go` 的 `mBatch`），多发的只在核心里排队，而 `asyncTestDelay` 的 6 秒从发出就算，排得久的还没开始测就被记成超时。名额要与 `mBatch` 保持一致。
- `lib/common/iterable.dart`：删掉没人用了的 `batch`。`ProxiesStyle.concurrencyLimit` 没有界面入口，现在也没有代码读它，字段留着（改它要动存档格式）。
- 模拟器实测（300 个本机假 SOCKS5 节点，误判 = 正常节点被记成超时，全部来自外层 6 秒）：每个 1.5–2 秒，误判 103 → 0，整轮都是 11.9 秒；每个 3–4 秒，误判 250 → 0，整轮 12.0 → 23.3 秒；前 60 个是死节点，误判约 70 → 0，整轮 6.9 → 10.1 秒；每 10 个一个死节点，整轮 11.3 → 7.5 秒；300 个全是死节点，整轮 12.0 → 30.5 秒。
- 测试：`test/common/delay_test_coordinator_test.dart` 加名额的用例。

## 2026-12-17 · 配置里的 `tun.route-exclude-address` 不再被 App 的清单盖掉
- `lib/state.dart`（`patchRawConfig`）与 `lib/providers/state.dart`（`updateParams`）：配置里写的排除网段与「绕过私有网络」那份合并；写错的网段、`0.0.0.0/0`、`::/0` 跳过。
- 安卓的 VPN 只认「要进隧道的网段」，没有排除：从那份里减掉（`subtractRoutes`）。
- 其余在 `lib/meowx/`：`config/mesh_config.dart` 的 `profileRouteExcludes`，`state/tun_routes.dart`。测试 `test/meowx/state/tun_routes_test.dart`。
