import 'package:bett_box/common/common.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:bett_box/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/window_controls.dart';
import '../../panel/client.dart';
import '../../state/connection.dart';
import '../../state/meow_settings.dart';
import '../../state/status.dart';
import '../../state/wifi_switch.dart';
import '../../theme/balanced_columns.dart';
import '../../theme/m3.dart';
import '../../theme/m3_kit.dart';
import '../../theme/page_title.dart';
import '../../theme/tokens.dart';
import '../../theme/two_pane.dart';
import '../../theme/widgets.dart';
import '../../update/update_state.dart';
import '../../state/mesh.dart';
import '../settings/assist_page.dart';
import '../../state/mkcloud.dart';
import '../settings/networking_page.dart';
import '../settings/proxy_apps_page.dart';
import '../settings/wifi_switch_page.dart';
import 'account_card.dart';
import 'appearance_parts.dart' show meowSystemColorAvailable;
import 'me_kit.dart';
import 'me_sheet.dart';
import 'platform_rows.dart';
import 'settings_rows.dart';
import 'subscriptions_card.dart';

/// 「我的」（原「配置」+「设置」两页）：账户 → 订阅 → 设置。
/// 手机：一页可滚，设置收成入口行，每行从底部升起一张设置卡片（设计稿 AMe；卡片见 me_sheet.dart）。
/// 宽屏：三列铺开——账户 + 订阅 | 设置分组 | 设置分组（设计稿 WSettings），分组按高度连续切到三列（账户 + 订阅下面也接）；平台专属分组用粉色标题。
class MePage extends ConsumerStatefulWidget {
  const MePage({super.key});

  @override
  ConsumerState<MePage> createState() => _MePageState();
}

class _MePageState extends ConsumerState<MePage> {
  String? _error;

  void _showError(Object e) {
    if (mounted) setState(() => _error = e is PanelException ? e.message : e.toString());
  }

  @override
  Widget build(BuildContext context) {
    final twoPane = ref.watch(isTwoPaneProvider);
    final rail = ref.watch(isWideLayoutProvider);
    // 扫一扫只有 Android 有（登录码 / 订阅链接 / 电视配对码）
    final scan = system.isAndroid
        ? RoundGlassButton(
            icon: Icons.qr_code_scanner_rounded,
            tooltip: '扫码登录 / 导入订阅 / 发到电视',
            onTap: () => scanLoginOrSubscription(context, ref, onError: _showError),
          )
        : null;

    final header = PageTitle(
      '我的',
      trailing: twoPane
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (scan != null) ...[scan, const SizedBox(width: 8)],
                MePill(label: '高级设置', height: 40, onTap: () => openAdvanced(context)),
              ],
            )
          : scan,
    );
    return DesktopPageToolbar.layout(
      context,
      header: header,
      leftInset: rail ? widePagePadding().left : 16,
      body: (title) => _content(context, rail, twoPane, title),
    );
  }

  Widget _content(BuildContext context, bool rail, bool twoPane, Widget? title) {
    final account = AccountCard(onError: _showError, compact: twoPane);
    final subs = SubscriptionsCard(onError: _showError, compact: twoPane);
    final cs = context.cs;
    final errorStrip = _error == null
        ? null
        : M3Card(
            radius: MeowShape.l,
            padding: const EdgeInsets.fromLTRB(14, 4, 0, 4),
            color: cs.errorContainer,
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, size: 18, color: cs.onErrorContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(_error!, style: TextStyle(fontSize: MeowFont.footnote, color: cs.onErrorContainer)),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded, size: 18, color: cs.onErrorContainer),
                  onPressed: () => setState(() => _error = null),
                ),
              ],
            ),
          );
    if (!twoPane) {
      return ListView(
        // 有侧栏（700–899 宽）时用宽屏的留白；手机底部要让出悬浮底栏
        padding: rail ? widePagePadding() : EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          ?title,
          const SizedBox(height: 14),
          account,
          const SizedBox(height: 16),
          subs,
          if (errorStrip != null) ...[const SizedBox(height: 12), errorStrip],
          const SizedBox(height: 16),
          const _EntryList(),
        ],
      );
    }

    // 代理与测速 + 同步间隔 + 主控通知：同 iOS「代理与测速」页的三张卡，当一个分组排（三列不从中间切开）
    const proxy = _SectionStack(
      title: '代理与测速',
      children: [
        MeSection(title: '代理与测速', children: [ProxyRows()]),
        MeSection(children: [SyncIntervalRows()]),
        MeSection(children: [PanelNoticeRows()]),
      ],
    );
    final traffic = MeSection(title: '流量控制', children: [TrafficRows(showProxyApps: system.isAndroid)]);
    final platform = <MeSection>[
      if (isDesktopUi) ...const [
        MeSection(title: '启动与窗口', note: '关闭按钮 = 收到托盘', accent: true, children: [StartupRows()]),
        MeSection(title: '接管方式', accent: true, children: [TakeoverRows()]),
        MeSection(title: '全局快捷键', accent: true, children: [HotkeyRows()]),
      ],
      if (system.isAndroid) ...const [
        MeSection(title: 'VPN 与系统', accent: true, children: [VpnSystemRows()]),
        MeSection(title: 'Wi-Fi 智能开关', accent: true, children: [WifiSwitchRows()]),
      ],
    ];
    final rest = <MeSection>[
      // 组网（喵窝 / Tailscale 三选一）：管理员账号、订阅里有组网节点或开着一个时才列
      if (ref.watch(networkingEntryVisibleProvider)) const MeSection(title: '组网', children: [NetworkingRow()]),
      const MeSection(title: '本地代理', children: [LocalProxyRows()]),
      // 辅助功能：po0 / GGY / AkileCDN 加白（说明收在标题的 ⓘ 里）
      const MeSection(title: '辅助功能 · $whitelistGroupTitle', info: whitelistInfo, children: [AssistRows()]),
      // 外观多了字体 / 文字缩放等几行（M3 改版并进来的），和「关于」拆成两组：三列按分组切，组太大切不匀
      const MeSection(title: '外观', children: [AppearanceRows()]),
      const MeSection(title: '日志 · 关于', children: [LogSwitchRow(), AboutRows()]),
    ];
    // 顺序：Windows / Linux 平台专属分组在前（同以前的第 2 列），平板没有那么多专属项、排在通用的「代理 / 流量」后面；
    // 整串按实际高度连续切成三段（接在账户 + 订阅下面 / 第 2 列 / 第 3 列），见 BalancedColumns
    final sections = <Widget>[if (isDesktopUi) ...[...platform, proxy, traffic] else ...[proxy, traffic, ...platform], ...rest];
    return Padding(
      padding: widePagePadding().copyWith(bottom: 0),
      // 窗口再宽内容也不跟着拉长（开关离标题太远）；靠左，标题与其它页对齐
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?title,
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: BalancedColumns(
                    lead: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        account,
                        const SizedBox(height: 12),
                        subs,
                        if (errorStrip != null) ...[const SizedBox(height: 12), errorStrip],
                      ],
                    ),
                    // 按标题认分组：「组网」时有时无，不带 key 的话后面各组的状态会错位
                    sections: [
                      for (final s in sections)
                        MeDense(key: ValueKey(s is _SectionStack ? s.title : (s as MeSection).title), child: s),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 宽屏里当一个分组排的几张卡（三列按分组切，不从它们中间切开）；[title] 只用来认分组。
class _SectionStack extends StatelessWidget {
  const _SectionStack({required this.title, required this.children});

  final String title;
  final List<MeSection> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 10), c],
    ],
  );
}

/// 设置入口行上的图标（设计稿的线性图标路径，24 网格）。
enum _Glyph {
  proxy('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18'),
  traffic('M6 3v6a6 6 0 0 0 6 6v6M18 3v6a6 6 0 0 1-6 6'),
  network('M12 3a2 2 0 1 0 0 4 2 2 0 0 0 0-4M5 16a2 2 0 1 0 0 4 2 2 0 0 0 0-4M19 16a2 2 0 1 0 0 4 2 2 0 0 0 0-4M12 7v5M12 12l-6 4M12 12l6 4'),
  apps('M5 4h5v5H5zM14 4h5v5h-5zM5 13h5v5H5zM14 17l2 2 4-4'),
  shield('M12 3l7 3v5c0 5-3 8-7 10-4-2-7-5-7-10V6z'),
  wifi('M2.5 9a14 14 0 0 1 19 0M5.5 12.5a9.5 9.5 0 0 1 13 0M8.5 16a5 5 0 0 1 7 0M12 19.5h.01'),
  window('M4 5h16v14H4zM4 9h16'),
  keyboard('M3 7h18v10H3zM7 11h.01M11 11h.01M15 11h.01M8 14h8'),
  server('M4 6h16v5H4zM4 13h16v5H4zM7 8.5h.01M7 15.5h.01'),
  // 扳手（Feather「tool」，MIT）
  assist('M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.77-3.77a6 6 0 0 1-7.94 7.94l-6.91 6.91a2.12 2.12 0 0 1-3-3l6.91-6.91a6 6 0 0 1 7.94-7.94l-3.76 3.76z'),
  log('M6 3h9l4 4v14H6zM14 3v5h5M9 13h7M9 17h5'),
  appearance('M12 3a9 9 0 1 0 0 18zM12 3a9 9 0 0 1 0 18'),
  advanced('M4 7h10M18 7h2M4 17h2M10 17h10M16 5v4M8 15v4'),
  about('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18M12 11v6M12 7.5h.01');

  const _Glyph(this.d);
  final String d;
}

/// 入口行图标的全部路径（测试拿它逐个核对画出来的形状）。
@visibleForTesting
List<String> get meEntryGlyphPaths => [for (final g in _Glyph.values) g.d];

/// 手机上的设置入口：每行 = 图标方块 + 名字 + 当前值摘要 + 箭头，点开设置卡片（「记录日志」只有一个开关，直接是开关行；
/// 「代理应用」「高级」整页推入）。
/// 平台专属的几行（Android：代理应用 / VPN 与系统；Windows：启动与窗口 / 接管方式 / 全局快捷键）用粉色图标方块。
class _EntryList extends ConsumerWidget {
  const _EntryList();

  static String _join(List<String> parts, {String empty = '未开启'}) => parts.isEmpty ? empty : parts.join(' · ');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meow = ref.watch(meowSettingProvider);
    final vpn = ref.watch(vpnSettingProvider);
    final app = ref.watch(appSettingProvider);
    final port = ref.watch(patchClashConfigProvider.select((s) => s.mixedPort));
    final allowLan = ref.watch(patchClashConfigProvider.select((s) => s.allowLan));
    final themeMode = ref.watch(themeSettingProvider.select((s) => s.themeMode));
    final bypassCount = meow.bypassDomains.length + meow.bypassCidrs.length;
    final availableUpdate = ref.watch(availableUpdateProvider);

    // 图标块：清透和谐的柔和粉彩色板（去掉深色下发脏发闷的暗土黄色块）
    final dark = context.isDarkMode;
    final tones = dark
        ? const [
            (Color(0xFF331D28), Color(0xFFFF8FB1)), // 樱粉
            (Color(0xFF192B38), Color(0xFF7CC8F8)), // 天青
            (Color(0xFF172E26), Color(0xFF6EE7B7)), // 薄荷
            (Color(0xFF28223A), Color(0xFFC4B5FD)), // 薰衣草
            (Color(0xFF32281A), Color(0xFFFCD34D)), // 琥珀
          ]
        : const [
            (Color(0xFFFCE7F0), Color(0xFFB8326A)),
            (Color(0xFFE6F4FE), Color(0xFF1D6FA5)),
            (Color(0xFFE6F7F0), Color(0xFF1D7A58)),
            (Color(0xFFF0ECFE), Color(0xFF5D46A8)),
            (Color(0xFFFEF3DC), Color(0xFFA66B14)),
          ];
    const shapes = [M3TileShape.circle, M3TileShape.rounded, M3TileShape.leafA, M3TileShape.leafB];
    var n = 0;
    Widget icon(_Glyph glyph, {bool platform = false}) {
      final i = n++;
      final (bg, fg) = platform
          ? (dark ? const Color(0xFF1B2B3A) : const Color(0xFFE7F2FD), dark ? const Color(0xFF8CC8FF) : const Color(0xFF2465A8))
          : tones[i % tones.length];
      return M3IconTile(
        shape: shapes[i % shapes.length],
        bg: bg,
        fg: fg,
        child: MeowIcon.path(glyph.d, size: 20, color: fg),
      );
    }

    Widget entry(_Glyph glyph, String label, String? value, VoidCallback onTap, {bool platform = false}) => MeRow(
      leading: icon(glyph, platform: platform),
      label: label,
      subtitle: value,
      subtitleMaxLines: 1,
      chevron: true,
      onTap: onTap,
    );
    // 从底部升起的设置卡片：一张白卡装这一组的行（「代理应用」「高级」内容多，仍整页推入）
    // [more] = 后面再接几张卡（每个一张，同 iOS 的分卡）
    VoidCallback page(String title, Widget rows, {String? caption, List<Widget> more = const []}) =>
        () => showMeSheet(
          context,
          MeSubPage.list(
            title: title,
            children: [
              MeSection(children: [rows]),
              for (final r in more) MeSection(children: [r]),
              if (caption != null) MeCaption(caption),
            ],
          ),
        );

    return MeSection(
      title: '设置',
      children: [
        // 同 iOS：「代理与测速」一页三张卡，后两张是同步间隔与主控通知
        entry(
          _Glyph.proxy,
          '代理与测速',
          '${meow.dnsMode.label} · ${meow.latencyMode.label}',
          page('代理与测速', const ProxyRows(), more: const [SyncIntervalRows(), PanelNoticeRows()]),
        ),
        entry(
          _Glyph.traffic,
          '流量控制',
          _join([
            if (vpn.disableQuic) '阻止 QUIC',
            if (meow.dnsHijack.isNotEmpty) '劫持 ${meow.dnsHijack.length}',
            if (bypassCount > 0) '绕过 $bypassCount',
          ], empty: '默认'),
          page('流量控制', const TrafficRows()),
        ),
        // 组网（喵窝 / Tailscale 三选一）：管理员账号、订阅里有组网节点或开着一个时才列
        if (ref.watch(networkingEntryVisibleProvider))
          entry(_Glyph.network, '组网', networkingSummary(context, ref), () => showMeSheet(context, const NetworkingPage())),
        if (system.isAndroid) ...[
          entry(
            _Glyph.apps,
            '代理应用',
            proxyAppsSummary(vpn.accessControl),
            () => BaseNavigator.push(context, const ProxyAppsPage()),
            platform: true,
          ),
          entry(
            _Glyph.shield,
            'VPN 与系统',
            _join([if (app.autoRun) '自动连接', if (vpn.networkSpeedNotification) '网速通知']),
            page('VPN 与系统', const VpnSystemRows()),
            platform: true,
          ),
          entry(
            _Glyph.wifi,
            'Wi-Fi 智能开关',
            wifiSwitchSummary(meow, paused: ref.watch(wifiPausedProvider)),
            () => BaseNavigator.push(context, const WifiSwitchPage()),
            platform: true,
          ),
        ],
        if (isDesktopUi) ...[
          entry(
            _Glyph.window,
            '启动与窗口',
            _join([if (app.autoLaunch) '开机启动', if (app.silentLaunch) '静默启动', if (app.autoRun) '自动连接']),
            page('启动与窗口', const StartupRows(), caption: '关闭按钮 = 收到托盘'),
            platform: true,
          ),
          entry(
            _Glyph.shield,
            '接管方式',
            _join([if (ref.watch(tunEnabledProvider)) '虚拟网卡', if (ref.watch(systemProxyEnabledProvider)) '系统代理']),
            page('接管方式', const TakeoverRows()),
            platform: true,
          ),
          entry(_Glyph.keyboard, '全局快捷键', null, page('全局快捷键', const HotkeyRows()), platform: true),
        ],
        entry(_Glyph.server, '本地代理', '$port · ${allowLan ? '局域网可用' : '仅本机'}', page('本地代理', const LocalProxyRows())),
        entry(_Glyph.assist, '辅助功能', assistSummary(meow, mkcloud: ref.watch(mkcloudProvider.select((m) => m.enabled))), () => showMeSheet(context, const AssistPage())),
        // 只有一个开关，直接放在列表里，不进二级页
        LogSwitchRow(leading: icon(_Glyph.log)),
        entry(
          _Glyph.appearance,
          '外观',
          _join([
            themeModeLabel(themeMode),
            meow.followSystemColor && meowSystemColorAvailable
                ? '跟随系统取色'
                : (MeowColors.nameOf(meow.accentColor) ?? '自定义主题色'),
          ]),
          page('外观', const AppearanceRows()),
        ),
        entry(_Glyph.advanced, '高级', '内核配置 · 备份 · 脚本', () => openAdvanced(context)),
        entry(
          _Glyph.about,
          '关于',
          // 查到新版本时把它写在入口行上，不用点进去才知道
          availableUpdate != null ? '有新版本 $availableUpdate' : '${globalState.packageInfo.version} · 检查更新',
          page('关于', const AboutRows()),
        ),
      ],
    );
  }
}
