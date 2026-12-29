import 'dart:async';

import 'package:bett_box/common/common.dart';
import 'package:bett_box/enum/enum.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';
import 'package:bett_box/state.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/direct_profile.dart';
import '../pages/connections/connections_page.dart';
import '../pages/dashboard/dashboard_page.dart';
import '../pages/me/me_page.dart';
import '../pages/proxies/entry_badge.dart';
import '../pages/proxies/proxies_page.dart';
import '../panel/client.dart';
import '../panel/po0.dart';
import '../state/akile_reporter.dart';
import '../state/mkcloud.dart';
import '../state/battery_prompt.dart';
import '../state/connection.dart';
import '../state/dial_failures.dart';
import '../state/entry_pick.dart';
import '../state/ggy_reporter.dart';
import '../state/home_widget.dart';
import '../state/launch_latency.dart';
import '../state/mesh.dart';
import '../state/mesh_path_reporter.dart';
import '../state/meow_settings.dart';
import '../state/panel_firewall_reporter.dart';
import '../state/po0_reporter.dart';
import '../state/mesh_demo.dart';
import '../state/whitelist_demo.dart';
import '../state/realtime_sync.dart';
import '../state/status.dart';
import '../state/wifi_switch.dart';
import '../theme/haptics.dart';
import '../theme/page_background.dart';
import '../theme/tokens.dart';
import 'frame_log.dart';
import 'meow_dock.dart';
import 'meow_sidebar.dart';
import 'meow_tab.dart';
import 'tab_stack.dart';

/// MeowX 壳：手机 = 悬浮的液态玻璃底栏 4 Tab；宽屏（Windows 窗口、平板）= 左侧栏 + 内容。
/// Bettbox 内部的 toPage(PageLabel) 经 currentPageLabelProvider 映射到 Tab；非 Tab 页（日志 / 请求 / 资源 / 脚本）走 push。
class MeowRoot extends ConsumerStatefulWidget {
  const MeowRoot({super.key});

  @override
  ConsumerState<MeowRoot> createState() => _MeowRootState();
}

class _MeowRootState extends ConsumerState<MeowRoot> {
  late final ProviderSubscription<PageLabel> _pageSub;
  late final ProviderSubscription<String?> _profileSub;
  late final ProviderSubscription<bool> _initSub;
  late final ProviderSubscription<(String, bool, String, String, bool)> _po0Sub;
  late final ProviderSubscription<(bool, String, bool)> _ggySub;
  late final ProviderSubscription<(bool, String, String, bool)> _akileSub;
  late final ProviderSubscription<bool> _batterySub;
  late final ProviderSubscription<bool> _meshPathSub;
  late final ProviderSubscription<TsStatus?> _meshEngineSub;
  final List<ProviderSubscription<Object?>> _wifiSubs = [];
  /// 安卓桌面小组件的数据同步（只 Android，见 state/home_widget.dart）
  late final HomeWidgetSync _homeWidget = HomeWidgetSync(ref);

  @override
  void initState() {
    super.initState();
    FrameLog.install();
    // 加白结果的截图示例（只 debug + MEOWX_WHITELIST_DEMO）
    if (whitelistDemo) WidgetsBinding.instance.addPostFrameCallback((_) => applyWhitelistDemo(ref));
    // 喵窝白名单直连的截图示例（只 debug + MEOWX_MESH_DEMO）：偏好加载完再填，免得被随后加载的配置盖掉
    if (meshDemo) {
      ref.listenManual(initProvider, (prev, next) {
        if (next && prev != true) applyMeshDemo(ref);
      }, fireImmediately: true);
    }
    // 主控 RPC 的 User-Agent 带上版本，主控日志与安全事件里认得出是哪个版本的 MeowX
    try {
      PanelClient.userAgent = 'MeowX/${globalState.packageInfo.version} (${system.isAndroid ? 'Android' : system.isLinux ? 'Linux' : 'Windows'})';
    } catch (e) {
      commonPrint.log('set PanelClient.userAgent failed: $e');
    }
    // 测速成功 / 失败的震动要看安卓版本（API 30 以下没有那两种，见 MeowHaptics.androidSdk）
    if (system.isAndroid) MeowHaptics.androidSdk = globalState.appState.version;
    // 主控实时通道（入口即时切换 + 订阅自动更新）：通道在内核里，这里建出 Dart 一侧的同步（要连哪些主控、订阅待更新队列）
    ref.read(realtimeSyncProvider);
    ref.read(panelFirewallReporterProvider);
    // 管理员自选入口：固定的入口被主控判定不可用、自动回退时在 App 内提示（不发系统通知）
    ref.read(entryPinAlertsProvider).presenter = showEntryPinReleased;
    // po0 加白：以设置开关为准。开着 → 启动（核心 init 完）/ 登录后拉列表并立刻上报；开关刚打开、登录 / 登出、
    // 自定义条目增删时无视去重立刻报（直连规则随之更新）。关掉 → 停表清空；没登录时只报自己添加的，一条都没有才停。
    // 只改了主控条目的本机覆盖：不重拉列表，重算目标与直连规则，多出新的上报地址才立刻报
    _po0Sub = ref.listenManual(
      Provider<(String, bool, String, String, bool)>((r) {
        final s = r.watch(
          meowSettingProvider.select(
            // 自定义条目 / 覆盖拼成字符串比较：freezed 列表 / 表的 == 只认同一个实例
            (s) => (
              s.account.token,
              s.po0Enabled,
              s.po0Custom.map((c) => po0CustomTarget(c)?.url ?? '').join('\n'),
              s.po0PanelOverrides.entries.map((e) => '${e.key} ${e.value}').join('\n'),
            ),
          ),
        );
        return (s.$1, s.$2, s.$3, s.$4, r.watch(initProvider));
      }),
      (prev, next) {
        final (token, enabled, custom, overrides, inited) = next;
        if (!inited) return;
        final reporter = ref.read(po0ReporterProvider);
        if (debugPo0Urls.isEmpty && (!enabled || (token.isEmpty && custom.isEmpty))) {
          reporter.stop();
        } else if (prev != null && prev.$5 && prev.$2 && prev.$1 == token && prev.$3 == custom && prev.$4 != overrides) {
          unawaited(reporter.reapplyOverrides());
        } else {
          unawaited(reporter.refresh(force: prev != null && (!prev.$2 || prev.$1 != token || prev.$3 != custom)));
        }
      },
      fireImmediately: true,
    );
    // GGY 加白：以设置开关为准，不跟账号走（退出登录不清，没登录也报）。开着且有 token 时，启动（核心 init 完）、
    // 开关刚打开、新增 token 时立刻报一次；只删了 token 不报；关掉或 token 删光就停
    _ggySub = ref.listenManual(
      Provider<(bool, String, bool)>((r) {
        // token 列表拼成字符串比较：freezed 列表的 == 只认同一个实例
        final s = r.watch(meowSettingProvider.select((s) => (s.ggyEnabled, s.ggyTokens.join('\n'))));
        return (s.$1, s.$2, r.watch(initProvider));
      }),
      (prev, next) {
        final (enabled, tokens, inited) = next;
        if (!inited) return;
        final added =
            prev == null || !prev.$3 || (enabled && !prev.$1) || tokens.split('\n').any((t) => !prev.$2.split('\n').contains(t));
        unawaited(ref.read(ggyReporterProvider).sync(reportNow: added));
      },
      fireImmediately: true,
    );
    // AkileCDN 白名单：同 GGY，以设置开关为准、不跟账号走。开着、Key 合法且有节点时，启动（核心 init 完）、开关刚打开、
    // 换 Key 时把全部节点报一次；新加的节点只报它自己；只删了节点不报；关掉 / Key 删掉 / 节点删光就停。
    // 网络变化、回前台、10 分钟定时轮由 AkileReporter 自己管
    ref.listenManual(initProvider, (_, initialized) {
      if (initialized) ref.read(mkcloudProvider).start();
    }, fireImmediately: true);
    _akileSub = ref.listenManual(
      Provider<(bool, String, String, bool)>((r) {
        // 节点列表拼成规则 ID 串比较：freezed 列表的 == 只认同一个实例
        final s = r.watch(
          meowSettingProvider.select((s) => (s.akileEnabled, s.akileKey, s.akileNodes.map((n) => n.ruleId).join(','))),
        );
        return (s.$1, s.$2, s.$3, r.watch(initProvider));
      }),
      (prev, next) {
        final (enabled, key, ids, inited) = next;
        if (!inited) return;
        final reporter = ref.read(akileReporterProvider);
        if (prev == null || !prev.$4 || (enabled && !prev.$1) || key != prev.$2) {
          unawaited(reporter.sync(reportNow: true));
          return;
        }
        final before = prev.$3.split(',').toSet();
        final added = {
          for (final id in ids.split(','))
            if (id.isNotEmpty && !before.contains(id)) int.parse(id),
        };
        unawaited(reporter.sync(reportNow: added.isNotEmpty, only: added));
      },
      fireImmediately: true,
    );
    // Android：第一次连上之后提示一次「忽略电池优化」（连上 2 秒后再弹，不挡连接过程）
    _batterySub = ref.listenManual(isRunningProvider, (prev, next) {
      if (prev == false && next) {
        unawaited(Future<void>.delayed(const Duration(seconds: 2), maybePromptBatteryOptimization));
      }
    });
    if (system.isAndroid) _listenWifiSwitch();
    _homeWidget.start();
    // 喵窝：建出控制器（登录 / 启动后问主控能不能用；配置生效后叫醒内核里的喵窝节点）
    ref.read(meshProvider);
    // 喵窝路径上报（设备中继）：喵窝开着、代理在跑、主控支持时 60 秒一次 + 路径变化 / 回前台 / 换网补报（MeshPathReporter）；
    // 页面上轮询拿到的内核状态也交给它，路径变了更快补报
    _meshPathSub = ref.listenManual(meshPathReportActiveProvider, (_, _) => ref.read(meshPathReporterProvider).sync(), fireImmediately: true);
    _meshEngineSub = ref.listenManual(meshProvider.select((s) => s.engine), (_, next) {
      if (next != null) ref.read(meshPathReporterProvider).observe(next);
    });
    _profileSub = ref.listenManual(currentProfileIdProvider, (prev, next) => _syncDirectMode(next));
    // 等 Bettbox 把偏好加载完（isInit）再补内置直连档，否则会被随后加载的配置覆盖
    _initSub = ref.listenManual(initProvider, (prev, next) {
      if (!next) return;
      unawaited(_ensureDirect());
      unawaited(ref.read(launchLatencyProvider).run());
    }, fireImmediately: true);
    _pageSub = ref.listenManual(currentPageLabelProvider, (prev, next) {
      if (prev == next) return;
      final tab = MeowTab.fromPageLabel(next);
      if (tab != null) {
        if (ref.read(meowTabProvider) != tab) {
          ref.read(meowTabProvider.notifier).state = tab;
        }
        return;
      }
      _pushBettboxPage(next);
    });
  }

  /// Wi-Fi 智能开关（只 Android）：等 Bettbox 初始化完（自动连接已经起完）再开始看网络；之后运行状态的变化
  /// 不是规则自己引起的就算用户手动（电源键、磁贴、通知都算），换网前不再干预。设置变了就重新决策。
  void _listenWifiSwitch() {
    WifiSwitchController wifi() => ref.read(wifiSwitchProvider);
    _wifiSubs.add(
      ref.listenManual<bool>(initProvider, (prev, next) {
        if (next) wifi().start();
      }, fireImmediately: true),
    );
    // 直接听 runTimeProvider（不经派生的 isRunningProvider）：通知是同步的，判得出是不是规则自己在暂停 / 恢复
    _wifiSubs.add(
      ref.listenManual<bool>(runTimeProvider.select((t) => t != null), (prev, next) {
        if (prev != next && ref.read(initProvider)) wifi().observedRunChange();
      }),
    );
    _wifiSubs.add(
      ref.listenManual<(bool, String, MeowWifiAction)>(
        meowSettingProvider.select(
          // 规则拼成字符串比较：freezed 列表的 == 只认同一个实例
          (s) => (s.wifiSwitchEnabled, s.wifiRules.map((r) => '${r.action.name} ${r.ssid}').join('\n'), s.wifiOtherAction),
        ),
        (prev, next) {
          if (prev == null || !ref.read(initProvider)) return;
          if (prev.$1 != next.$1) {
            unawaited(next.$1 ? wifi().enabled() : wifi().disabled());
          } else if (next.$1) {
            unawaited(wifi().reevaluate());
          }
        },
      ),
    );
  }

  /// 切到内置直连档 → mode=direct；不在直连档上而 direct 是当初自动设的 → 恢复 rule。
  /// 按状态对账（启动时也跑一次），不依赖「恰好监听到从直连档切走的那一下」——漏一次就会一直停在直连、所有规则看起来都走 DIRECT。
  void _syncDirectMode(String? profileId) {
    final c = globalState.appController;
    final mode = ref.read(patchClashConfigProvider).mode;
    final settings = ref.read(meowSettingProvider.notifier);
    if (isDirectProfile(profileId)) {
      // 直连档上的 direct 一律算自动的（在它上面手选直连没有意义），旧版本留下的状态也借此补上标记
      if (!ref.read(meowSettingProvider).autoDirectMode) {
        settings.updateState((s) => s.copyWith(autoDirectMode: true));
      }
      if (mode != Mode.direct) c.changeMode(Mode.direct);
    } else if (profileId != null && ref.read(meowSettingProvider).autoDirectMode) {
      settings.updateState((s) => s.copyWith(autoDirectMode: false));
      if (mode == Mode.direct) c.changeMode(Mode.rule);
    }
  }

  Future<void> _ensureDirect() async {
    // 测速方式与 mihomo unified-delay 对齐（HTTPS 延迟 = true，真连接 = false）
    final mode = ref.read(meowSettingProvider).latencyMode;
    if (mode != LatencyMode.tcping && ref.read(patchClashConfigProvider).unifiedDelay != (mode == LatencyMode.url)) {
      ref.read(patchClashConfigProvider.notifier).updateState((c) => c.copyWith(unifiedDelay: mode == LatencyMode.url));
    }
    // 「记录日志」改成只调内核日志等级（2026-11-18，同 iOS，见 log_source.dart）：内核日志一直订阅着，
    // 老版本关着开关的用户在这里打开订阅，等级从缺省的 error 放到 warning（关着的开关 = warning）
    if (!ref.read(appSettingProvider).openLogs) {
      ref.read(appSettingProvider.notifier).updateState((s) => s.copyWith(openLogs: true));
      if (ref.read(patchClashConfigProvider).logLevel == LogLevel.error) {
        ref.read(patchClashConfigProvider.notifier).updateState((c) => c.copyWith(logLevel: LogLevel.warning));
      }
    }
    try {
      final profiles = ref.read(profilesProvider);
      final added = await ensureDirectProfile(profiles);
      if (added != null && mounted) {
        ref.read(profilesProvider.notifier).value = [...profiles, added];
      }
      // 没有任何当前档时以直连档为当前：首页电源键可用，用量卡的菜单可切换
      if (mounted && ref.read(currentProfileIdProvider) == null) {
        ref.read(currentProfileIdProvider.notifier).value = directProfileId;
      }
      if (mounted) _syncDirectMode(ref.read(currentProfileIdProvider));
    } catch (e) {
      commonPrint.log('ensureDirectProfile failed: $e');
    }
  }

  @override
  void dispose() {
    _pageSub.close();
    _profileSub.close();
    _initSub.close();
    _po0Sub.close();
    _ggySub.close();
    _akileSub.close();
    _batterySub.close();
    _meshPathSub.close();
    _meshEngineSub.close();
    for (final sub in _wifiSubs) {
      sub.close();
    }
    _homeWidget.stop();
    super.dispose();
  }

  void _pushBettboxPage(PageLabel label) {
    final items = navigation.getItems(openLogs: true, hasProxies: true);
    final item = items.where((e) => e.label == label).firstOrNull;
    if (item == null || !mounted) return;
    BaseNavigator.push(context, item.builder(context));
  }

  void _select(MeowTab tab) {
    if (ref.read(meowTabProvider) == tab) return;
    FocusManager.instance.primaryFocus?.unfocus();
    // 同步 Bettbox 的当前页标签：连接页轮询、代理页测速等内部逻辑据此判断可见性
    goTab(ref, tab);
  }

  Widget _page(MeowTab tab) => switch (tab) {
    MeowTab.home => const DashboardPage(),
    MeowTab.proxies => const ProxiesPage(),
    // 四个常驻页里只有动态页有内联输入框（搜索）：键盘只挤它，其余三页的尺寸不随键盘变
    MeowTab.connections => const KeyboardInset(child: ConnectionsPage()),
    MeowTab.me => const MePage(),
  };

  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(meowTabProvider);
    final wide = ref.watch(isWideLayoutProvider);
    final mm = context.mm;
    // 连接数 / 内存的轮询挂在壳上：首页指标、侧栏角标共用；连接数只在有界面显示它时才问核心（见 ConnStatsController）
    ref.listen(connStatsProvider, (_, _) {});
    ref.listen(dialFailuresProvider, (_, _) {});   // 拨号失败常驻记着（不在动态页时也记）
    // 网速的两份数据也在壳上留住：它们是 autoDispose 的，首页网速卡不在树上时（关掉了、滚出了列表）没人听，
    // 控制器每秒写一次、Riverpod 就排一次回收——它排回收靠的是让 ProviderScope 重建，等于连接着就每秒白出一两帧
    ref.listen(trafficsProvider, (_, _) {});
    ref.listen(totalTrafficProvider, (_, _) {});
    final content = MeowTabStack(current: tab, pageBuilder: _page, prewarm: true);

    final Widget body;
    if (wide) {
      // 只要「够不够放完整侧栏」这一个 bool：直接看宽度的话，拖窗口边缘的每一帧壳和整条侧栏都要重建
      final compact = ref.watch(viewWidthProvider.select((w) => w < sidebarFullMinWidth));
      body = Row(
        children: [
          // 侧栏照旧跟着键盘收（Android 平板）：矮了栏内滚动，电源键留在键盘上面
          KeyboardInset(
            child: Padding(
              padding: EdgeInsets.only(left: 12, top: system.isDesktop ? 6 : 12, bottom: 12),
              child: MeowSidebar(selected: tab, onSelect: _select, compact: compact),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(child: content),
        ],
      );
    } else {
      body = content;
    }

    // 底栏玻璃的宿主（取背景）在 Navigator 外面（glass_host.dart，application.dart 里包上）
    return MeowBackScope(
      child: MeowPageBackground(
        child: Scaffold(
          backgroundColor: mm.bg,
          // 手机：底栏是悬浮的液态玻璃胶囊，内容从它下面滚过去（extendBody），各页自己把 MediaQuery.padding.bottom 加进底部留白
          extendBody: !wide,
          // 键盘不改 body 的尺寸（否则键盘动画的每一帧四个常驻页一起重排），要让开键盘的部分自己包 KeyboardInset
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            bottom: wide,
            child: body,
          ), // 状态栏下留白
          // 悬浮胶囊底栏（移植自 FlClash 0.9.1，见 meow_dock.dart）：选中项是一块透镜，按住鼓起、拖动跟手带果冻形变。
          // 玻璃由 Navigator 外面的 LiquidGlassHost 统一取背景：每帧把底栏背后的画面缩小后截一次、在小图上模糊，
          // 不再像原来的 liquid_glass_widgets 那样每帧对全分辨率背景做一次大半径模糊（切页、展开代理组时整屏掉帧的原因）。
          bottomNavigationBar: wide
              ? null
              : NavigationDock(
                  destinations: [
                    for (final t in MeowTab.values) NavigationDockDestination(glyph: t.glyph, label: t.label),
                  ],
                  selectedIndex: tab.index,
                  enableHapticFeedback: ref.watch(appSettingProvider.select((s) => s.enableNavBarHapticFeedback)),
                  onSelected: (i) => _select(MeowTab.values[i]),
                ),
      ),
    ),
    );
  }
}

/// Android 返回键：先弹子页 → 再回首页 → 最后交给 Bettbox 的退出 / 后台逻辑。
class MeowBackScope extends ConsumerWidget {
  const MeowBackScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!system.isAndroid) return child;
    final backBlock = ref.watch(backBlockProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || backBlock) return;
        final nav = globalState.navigatorKey.currentState;
        if (nav?.userGestureInProgress == true) return;
        if (nav != null && nav.canPop()) {
          nav.pop();
          return;
        }
        if (ref.read(meowTabProvider) != MeowTab.home) {
          goTab(ref, MeowTab.home);
          return;
        }
        await globalState.appController.handleBackOrExit();
      },
      child: child,
    );
  }
}
