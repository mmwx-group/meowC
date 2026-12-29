import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../panel/models.dart';
import 'tokens.dart';

/// 类型徽标：caption2 等宽，底同色 0.16。
class TypeBadge extends StatelessWidget {
  const TypeBadge(this.text, {super.key, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: MeowFont.mono(size: MeowFont.caption2, weight: FontWeight.w600, color: color),
      ),
    );
  }
}

/// 协议 → （显示名, 颜色）。mihomo /proxies 里的 type 首字母大写，统一小写比较。
({String label, Color color}) protoStyle(String type, MeowTokens mm) {
  final t = type.toLowerCase();
  return switch (t) {
    'vless' => (label: 'vless', color: mm.pur),
    'vmess' => (label: 'vmess', color: mm.accent),
    'trojan' => (label: 'trojan', color: mm.slow),
    'shadowsocks' || 'ss' => (label: 'ss', color: mm.good),
    'shadowsocksr' || 'ssr' => (label: 'ssr', color: mm.good),
    'hysteria2' || 'hysteria' => (label: 'hy2', color: mm.down),
    'xwan' => (label: 'xwan', color: const Color(0xFF10B981)),
    'tuic' => (label: 'tuic', color: mm.down),
    'anytls' => (label: 'anytls', color: mm.teal),
    'miu' => (label: 'miu', color: const Color(0xFFF2793D)),
    'naive' => (label: 'naive', color: const Color(0xFF32ADE6)),
    'wireguard' => (label: 'wg', color: mm.orange),
    'mieru' => (label: 'mieru', color: const Color(0xFF3EB489)),
    'socks5' || 'http' || 'ssh' => (label: t, color: mm.t2),
    _ => (label: t, color: mm.t2),
  };
}

/// 代理组类型 → （显示名, 颜色）。
/// 显示名同 [groupTypeLabel]（跟随设备语言）。
({String label, Color color}) groupBadge(String type, MeowTokens mm) {
  final label = groupTypeLabel(type);
  return switch (type.toLowerCase()) {
    'selector' || 'select' => (label: label, color: mm.pur),
    'urltest' || 'url-test' => (label: label, color: mm.accent),
    'fallback' => (label: label, color: mm.good),
    'loadbalance' || 'load-balance' => (label: label, color: mm.orange),
    _ => (label: label, color: mm.t2),
  };
}

/// 代理组类型的显示名，跟随设备语言（2026-11-18 用户定的，同 iOS）：中文系统写中文（手动选择 / 延迟最低…），
/// 其它语言写配置里的英文类型名（select / url-test…）。[zh] 只给测试用，缺省看系统语言。
String groupTypeLabel(String type, {bool? zh}) {
  final key = type.toLowerCase();
  if (!(zh ?? deviceIsChinese())) {
    return switch (key) {
      'selector' || 'select' => 'select',
      'urltest' || 'url-test' => 'url-test',
      'fallback' => 'fallback',
      'loadbalance' || 'load-balance' => 'load-balance',
      'relay' => 'relay',
      final other => other,
    };
  }
  return switch (key) {
    'selector' || 'select' => '手动选择',
    'urltest' || 'url-test' => '延迟最低',
    'fallback' => '故障转移',
    'loadbalance' || 'load-balance' => '负载均衡',
    'relay' => '链式代理',
    final other => other,
  };
}

/// 设备（系统）语言是不是中文，不看 App 里的语言设置。
bool deviceIsChinese() => WidgetsBinding.instance.platformDispatcher.locale.languageCode.toLowerCase() == 'zh';

const groupTypeNames = {'selector', 'urltest', 'fallback', 'loadbalance', 'relay'};

bool isGroupType(String type) => groupTypeNames.contains(type.toLowerCase());

/// 内置策略：DIRECT/REJECT/REJECT-DROP/PASS/GLOBAL 副标题
String? builtinSubtitle(String name) => switch (name.toUpperCase()) {
  'DIRECT' => S.builtinDirect,
  'REJECT' || 'REJECT-DROP' => S.builtinReject,
  'PASS' => S.builtinPass,
  'GLOBAL' => S.builtinGlobal,
  _ => null,
};

/// 节点小标的外壳。[fill] 非 null = 节点格里带胶囊底的那颗（底色同延迟胶囊，符号居中在 [hit] 见方里、左右再留 2，
/// 点按范围就是整颗胶囊——裸符号贴着延迟胶囊排容易点到测速）；null = 裸符号、四周 2 的点按边距（组卡当前节点后面）。
class BadgeShell extends StatelessWidget {
  const BadgeShell({super.key, required this.child, this.fill, this.hit = 22});

  final Widget child;
  final Color? fill;
  final double hit;

  @override
  Widget build(BuildContext context) {
    if (fill == null) return Padding(padding: const EdgeInsets.all(2), child: child);
    return Container(
      width: hit + 4,
      height: hit,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(hit / 2)),
      child: child,
    );
  }
}

/// 回程奖牌的符号（服务端判定）：金 / 银的五角星，三网回程明细的头行用。节点页上点开明细的是合并后的信息按钮
/// （pages/proxies/node_info_badge.dart）。
class MedalBadge extends StatelessWidget {
  const MedalBadge(this.medal, {super.key, this.size = 14});
  final NodeMedal medal;
  final double size;

  @override
  Widget build(BuildContext context) {
    // 五角星、无底纯色；金 / 银取主题 token（设计稿 --gold / --silver，深浅色各一套）
    final mm = context.mm;
    return Icon(Icons.star_rounded, size: size, color: medal.medal == 'gold' ? mm.gold : mm.silver);
  }
}

/// 三网回程明细：每个运营商一行。
class MedalDetail extends StatelessWidget {
  const MedalDetail({super.key, required this.medal, this.sectionTitle});
  final NodeMedal medal;

  /// 非 null = 头行写这个小标题、不写节点名（信息按钮的气泡里节点名只在最上面写一次）
  final String? sectionTitle;

  static String carrierCN(String c) => switch (c.toLowerCase()) {
    'telecom' || 'ct' => '电信',
    'unicom' || 'cu' => '联通',
    'mobile' || 'cm' => '移动',
    _ => c,
  };

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    final gold = medal.medal == 'gold';
    // 运营商名列宽 = 2 个汉字，跟着文字缩放走，三行一样宽、后面的列对齐
    final carrierWidth = MediaQuery.textScalerOf(context).scale(MeowFont.caption) * 2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              MedalBadge(medal, size: 16),
              const SizedBox(width: 6),
              Expanded(child: Text(sectionTitle ?? medal.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: MeowFont.footnote, fontWeight: FontWeight.w600, color: mm.t1))),
              const SizedBox(width: 8),
              Text(gold ? '金牌' : '银牌', style: TextStyle(fontSize: MeowFont.caption2, fontWeight: FontWeight.w600, color: gold ? mm.orange : mm.t3)),
            ],
          ),
          Divider(height: 14, color: mm.t3.withValues(alpha: 0.2)),
          if (medal.routes.isEmpty)
            Text('暂无三网回程数据', style: TextStyle(fontSize: MeowFont.caption, color: mm.t2))
          else
            for (final r in medal.routes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(width: carrierWidth, child: Text(carrierCN(r.carrier), maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: TextStyle(fontSize: MeowFont.caption, fontWeight: FontWeight.w500, color: mm.t1))),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${r.routeType}${r.region != null ? '（${r.region}）' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: MeowFont.mono(size: MeowFont.caption2, color: mm.t2))),
                    if (r.gold) Icon(Icons.star_rounded, size: 13, color: mm.orange),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
