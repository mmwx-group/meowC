import 'package:bett_box/models/meow.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../panel/po0.dart';
import '../../panel/whitelist_common.dart';
import '../../state/meow_settings.dart';
import '../../state/po0_reporter.dart';
import '../../theme/page_title.dart';
import '../../theme/tokens.dart';
import '../../theme/widgets.dart';
import '../me/me_kit.dart';
import 'whitelist_widgets.dart';

/// 自定义 po0 服务器：用户自己添加的加白目标（v1 地址 / v2 serviceId + token + 可选备注），本机偏好、退出登录不清。
/// 列表里 token 只显示脱敏写法，完整 token 只在添加 / 修改时的输入框里出现。点一行修改（只改备注不触发上报）。
/// 开关开着、拉到主控列表时，上面另列主控登记的服务器（显示主控给的名字）：点一行在本机修改接口版本 / 地址 / serviceId / token /
/// 槽位或关掉这一台（本机覆盖，不回写主控；规格：MeowX 仓库 Design/po0-panel-override.md、po0-v2-clients.md）。每台都带上一次加白的结果，
/// 行尾的盾牌钮点开槽位气泡（规格：MeowX 仓库 Design/po0-ggy-results.md）。
/// 增删 / 修改后由 MeowRoot 的 po0 监听统一处理：开关开着就立刻重算列表、更新直连规则，有新的上报地址就上报一次。
class Po0ServersPage extends ConsumerWidget {
  const Po0ServersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(meowSettingProvider.select((s) => s.po0Custom));
    final enabled = ref.watch(meowSettingProvider.select((s) => s.po0Enabled));
    final panel = ref.watch(po0PanelServersProvider);
    final overrides = ref.watch(meowSettingProvider.select((s) => s.po0PanelOverrides));
    final results = ref.watch(po0ResultsProvider);
    final mm = context.mm;
    final conflict = results.values.any((r) => r.kind == Po0ResultKind.slotConflict);
    return MeSubPage.list(
      title: '自定义 po0 服务器',
      actions: [
        RoundGlassButton(icon: Icons.add_rounded, filled: true, tooltip: '添加', onTap: () => _editCustom(context, ref, null)),
      ],
      children: [
        WhitelistClock(
          builder: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (panel.isNotEmpty) ...[
                MeSection(
                  title: '主控登记的服务器',
                  children: [for (final s in panel) _panelRow(context, ref, s, overrides[s.overrideKey], results)],
                ),
                const SizedBox(height: 12),
              ],
              MeSection(
                title: panel.isEmpty ? null : '自己添加的',
                children: [
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                      child: Text(
                        '添加 po0 的加白服务器地址（v2 是 serviceId）与 token，本机出口 IP 会上报给它加白。点右上角「+」添加',
                        style: TextStyle(fontSize: MeowFont.subheadline, color: mm.t2),
                      ),
                    ),
                  for (final (i, c) in list.indexed) _customRow(context, ref, i, c, results),
                ],
              ),
            ],
          ),
        ),
        if (conflict) const MeCaption('槽位冲突：本机 IP 已经钉在这台 po0 的另一个槽位上，先到 po0 面板删除旧槽位再等下一次上报。'),
        MeCaption(
          enabled
              ? '与主控登记的服务器一起，每 10 分钟及网络变化时上报本机出口 IP；没登录也会上报这里的服务器。点一行可以修改，盾牌按钮查看这台 po0 的白名单槽位。'
              : '「po0 加白」开关未打开，打开后才会上报这里的服务器。',
        ),
        if (panel.isNotEmpty) const MeCaption('点主控登记的服务器可以在本机修改接口版本、地址、token、槽位或关掉这一台，只影响这台设备的上报，不改主控。'),
      ],
    );
  }

  /// 主控登记的一台：套上本机覆盖显示；改过的标「已修改」，本机关掉的整行变灰、标「已关闭」、不显示结论；
  /// 有效版本缺地址 / serviceId 的写出来，不报。
  Widget _panelRow(
    BuildContext context,
    WidgetRef ref,
    Po0Server s,
    Po0PanelOverride? o,
    Map<String, Po0Result> results,
  ) {
    final applied = po0ApplyOverride(s, o);
    final off = o?.enabled == false;
    final missing = po0MissingText(applied);
    final label = missing == null ? po0UrlLabel(applied.url) : '${applied.version.name} · ${maskPo0Token(applied.token)}';
    final title = s.name.isEmpty ? label : s.name;
    final r = off ? null : results[applied.url];
    return WhitelistItemRow(
      title: title,
      monoTitle: s.name.isEmpty,
      subtitle: s.name.isEmpty ? null : label,
      tags: [if (po0OverrideModifies(o)) '已修改', if (off) '已关闭'],
      dimmed: off,
      result: off ? '已关闭，不上报' : (missing == null ? po0ResultLine(r) : '$missing，不上报'),
      tone: !off && missing != null ? WhitelistTone.bad : po0Tone(r),
      onTap: () => _editPanel(context, ref, s),
      actions: [if (!off && missing == null) Po0SlotButton(url: applied.url, title: title)],
    );
  }

  /// 在本机修改主控登记的一台：接口版本、启用开关、地址 / serviceId、token（密码框）、槽位，每栏下面写主控给的原值（token 脱敏）作参照。
  /// 与主控相同的栏不记覆盖（全都相同 = 删掉这条覆盖）；有覆盖时底部给「恢复主控配置」。校验不过就地提示、不保存。
  Future<void> _editPanel(BuildContext context, WidgetRef ref, Po0Server s) async {
    final key = s.overrideKey;
    final o = ref.read(meowSettingProvider).po0PanelOverrides[key];
    final applied = po0ApplyOverride(s, o);
    final slot = TextEditingController(text: applied.slot?.toString() ?? '');
    final form = _Po0Form(
      version: applied.version,
      address: o?.address ?? po0UrlAddress(s.url) ?? '',
      serviceId: o?.serviceId ?? s.serviceId,
      token: applied.token,
      slot: slot,
    );
    var enabled = o?.enabled != false;
    String? slotErr;
    void save(Po0PanelOverride? next) => ref.read(meowSettingProvider.notifier).updateState((st) {
      final m = Map.of(st.po0PanelOverrides);
      if (next == null) {
        m.remove(key);
      } else {
        m[key] = next;
      }
      return st.copyWith(po0PanelOverrides: m);
    });
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          // 横屏弹键盘时高度不够：整体可滚，别把输入框压到按钮上
          scrollable: true,
          title: Text(s.name.isEmpty ? '修改主控登记的 po0' : s.name),
          content: SizedBox(
            width: _dialogWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '只改这台设备的上报，不改主控。',
                  style: TextStyle(fontSize: MeowFont.footnote, color: ctx.mm.t2),
                ),
                const SizedBox(height: 8),
                ...form.versionPicker(ctx, setState, panel: s),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用'),
                  subtitle: const Text('关掉后这一台不上报、不加直连规则'),
                  value: enabled,
                  onChanged: (v) => setState(() => enabled = v),
                ),
                ...form.fields(ctx, setState, panel: s),
                const SizedBox(height: 8),
                TextField(
                  controller: slot,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
                  decoration: InputDecoration(
                    labelText: '槽位（可选）',
                    hintText: '0–99，留空 = 不带槽位',
                    helperText: '主控：${s.slot == null ? '不带槽位' : '槽位 ${s.slot}'}',
                    errorText: slotErr,
                    errorMaxLines: 2,
                  ),
                ),
                if (o != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: const Text('恢复主控配置'),
                      onPressed: () {
                        save(null);
                        Navigator.of(ctx).pop();
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
            FilledButton(
              onPressed: () {
                // 与主控相同的 token 不用再校验（老主控可能没给 token）
                final ok = form.validate((t) => t == s.token ? null : validatePo0PanelToken(t));
                final (n, se) = parsePo0Slot(slot.text);
                setState(() => slotErr = se);
                if (!ok || se != null) return;
                save(
                  po0OverrideFromEdit(
                    s,
                    address: form.addressValue,
                    token: form.tokenValue,
                    slot: n,
                    enabled: enabled,
                    version: form.version,
                    serviceId: form.serviceIdValue,
                  ),
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _customRow(BuildContext context, WidgetRef ref, int i, Po0CustomServer c, Map<String, Po0Result> results) {
    final (title, subtitle) = po0CustomLabels(c);
    final url = po0CustomTarget(c)?.url;
    final r = url == null ? null : results[url];
    return WhitelistItemRow(
      title: title,
      monoTitle: c.note.trim().isEmpty,
      subtitle: subtitle,
      result: po0ResultLine(r),
      tone: po0Tone(r),
      onTap: () => _editCustom(context, ref, c),
      actions: [
        if (url != null) Po0SlotButton(url: url, title: title),
        IconButton(
          tooltip: '删除',
          icon: Icon(Icons.close_rounded, size: 18, color: context.mm.t2),
          onPressed: () => ref
              .read(meowSettingProvider.notifier)
              .updateState((s) => s.copyWith(po0Custom: [...s.po0Custom]..removeAt(i))),
        ),
      ],
    );
  }

  /// 添加（[old] 为 null）或修改自己添加的一条：接口版本、地址 / serviceId、token（可带 @槽位）、备注。校验不过、与别的条目重复就地提示、不保存。
  Future<void> _editCustom(BuildContext context, WidgetRef ref, Po0CustomServer? old) async {
    final form = _Po0Form(
      version: old?.version ?? Po0Version.v1,
      address: old?.address ?? '',
      serviceId: old?.serviceId,
      token: old?.token ?? '',
    );
    final note = TextEditingController(text: old?.note ?? '');
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          // 横屏弹键盘时高度不够：整体可滚，别把输入框压到按钮上
          scrollable: true,
          title: Text(old == null ? '添加 po0 服务器' : '修改 po0 服务器'),
          content: SizedBox(
            width: _dialogWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...form.versionPicker(ctx, setState),
                ...form.fields(ctx, setState, autofocus: old == null),
                const SizedBox(height: 8),
                whitelistNoteField(note),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
            FilledButton(
              onPressed: () {
                var ok = form.validate(validatePo0Token);
                final next = Po0CustomServer(
                  address: form.addressValue ?? '',
                  token: form.tokenValue,
                  note: normalizeWhitelistNote(note.text),
                  // v1 不写，同老数据
                  version: form.version == Po0Version.v1 ? null : form.version,
                  serviceId: form.serviceIdValue,
                );
                if (ok) {
                  final url = po0CustomTarget(next)?.url;
                  final others = ref.read(meowSettingProvider).po0Custom.where((c) => c != old);
                  if (others.any((c) => po0CustomTarget(c)?.url == url)) {
                    form.tokenErr = form.version == Po0Version.v2 ? '这个 serviceId 与 token 已经添加过' : '这个地址与 token 已经添加过';
                    ok = false;
                  }
                }
                if (!ok) {
                  setState(() {});
                  return;
                }
                ref
                    .read(meowSettingProvider.notifier)
                    .updateState(
                      (s) => s.copyWith(
                        po0Custom: old == null
                            ? [...s.po0Custom, next]
                            // 按内容认回，免得对话框开着时列表变了改错条
                            : [for (final c in s.po0Custom) c == old ? next : c],
                      ),
                    );
                Navigator.of(ctx).pop();
              },
              child: Text(old == null ? '添加' : '保存'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 编辑框内容定宽：AlertDialog 按固有宽度排版，而版本分段里的 LayoutBuilder 报不出固有宽度（同自定义规则的编辑框），窄屏上照旧是屏宽
const _dialogWidth = 400.0;

/// 编辑框里「接口版本、地址 / serviceId、token」几栏的状态与界面（主控登记的与自己添加的共用）。
/// v1 显示地址、v2 显示 serviceId，切来切去另一种的值留着。地址框与 token 框里粘整条上报链接会拆开填好、切到对应版本。
class _Po0Form {
  _Po0Form({required this.version, required String address, required int? serviceId, required String token, this.slot})
    : address = TextEditingController(text: address),
      serviceId = TextEditingController(text: serviceId?.toString() ?? ''),
      token = TextEditingController(text: token),
      _addressBefore = address.isEmpty ? null : address,
      _serviceIdBefore = serviceId;

  Po0Version version;
  final TextEditingController address, serviceId, token;

  /// 单独的槽位栏（主控条目）；没有时槽位写在 token 后面（`@N`）
  final TextEditingController? slot;
  final String? _addressBefore;
  final int? _serviceIdBefore;
  String? addressErr, serviceIdErr, tokenErr;

  /// 要存的地址 / serviceId；当前版本用不到的那一栏填得不合法时保持打开时的值（[validate] 不查它）
  String? get addressValue => parsePo0Address(address.text).$1 ?? _addressBefore;
  int? get serviceIdValue => parsePo0ServiceId(serviceId.text).$1 ?? _serviceIdBefore;
  String get tokenValue => token.text.trim();

  /// 校验当前版本用到的几栏，出错的写进各栏的提示（调用方 setState）。
  bool validate(String? Function(String token) checkToken) {
    if (!_absorb(address) || !_absorb(token)) return false;
    addressErr = version == Po0Version.v1 ? parsePo0Address(address.text).$2 : null;
    serviceIdErr = version == Po0Version.v2 ? parsePo0ServiceId(serviceId.text).$2 : null;
    tokenErr = checkToken(tokenValue);
    return addressErr == null && serviceIdErr == null && tokenErr == null;
  }

  /// [from] 里是整条上报链接时拆开填好；是链接但有问题时提示在这一栏、返回 false。
  bool _absorb(TextEditingController from) {
    final (link, error) = parsePo0Link(from.text);
    if (error != null) {
      from == address ? addressErr = error : tokenErr = error;
      return false;
    }
    if (link == null) return true;
    version = link.version;
    addressErr = serviceIdErr = tokenErr = null;
    if (from == address) address.text = _addressBefore ?? '';
    if (link.address case final a?) address.text = a;
    if (link.serviceId case final id?) serviceId.text = '$id';
    token.text = slot != null || link.slot == null ? link.token : '${link.token}@${link.slot}';
    slot?.text = link.slot?.toString() ?? '';
    return true;
  }

  /// 一次多出好几个字符 = 粘贴，马上认链接；逐字手打的等保存时再认，免得打到一半就提示。
  ValueChanged<String> _onChanged(TextEditingController c, StateSetter setState) {
    var last = c.text.length;
    return (text) {
      final pasted = text.length - last > 1;
      last = text.length;
      if (pasted) setState(() => _absorb(c));
    };
  }

  final _watchers = <TextEditingController, ValueChanged<String>>{};

  List<Widget> versionPicker(BuildContext context, StateSetter setState, {Po0Server? panel}) {
    final note = TextStyle(fontSize: MeowFont.footnote, color: context.mm.t2);
    return [
      Text(panel == null ? '接口版本' : '接口版本（主控：${panel.version.name}）', style: note),
      const SizedBox(height: 6),
      MeowSegment<Po0Version>(
        height: 38,
        fontSize: 13,
        items: [for (final v in Po0Version.values) (v, v.name)],
        value: version,
        onChanged: (v) => setState(() => version = v),
      ),
      if (version == Po0Version.v2) ...[
        const SizedBox(height: 6),
        Text('v2 经 Cloudflare 加白，它看到的出口可能和连节点时不同（蜂窝网络常见），加白后仍可能连不上', style: note),
      ],
      const SizedBox(height: 8),
    ];
  }

  /// [panel] 不为 null（主控条目）时每栏下面写主控给的原值作参照（token 脱敏）。
  List<Widget> fields(BuildContext context, StateSetter setState, {Po0Server? panel, bool autofocus = false}) => [
    if (version == Po0Version.v1)
      TextField(
        key: const ValueKey('po0-address'),
        controller: address,
        autofocus: autofocus,
        autocorrect: false,
        keyboardType: TextInputType.url,
        onChanged: _watchers.putIfAbsent(address, () => _onChanged(address, setState)),
        decoration: InputDecoration(
          labelText: '加白服务器地址',
          hintText: panel == null ? '1.2.3.4 或 fw.example.com:8443' : null,
          helperText: panel == null
              ? 'po0 后台里的加白服务器地址，不一定是节点地址；也可以粘整条链接'
              : '主控：${po0UrlAddress(panel.url) ?? '没有'}',
          helperMaxLines: 2,
          errorText: addressErr,
          errorMaxLines: 3,
        ),
      )
    else
      TextField(
        key: const ValueKey('po0-service-id'),
        controller: serviceId,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(15)],
        decoration: InputDecoration(
          labelText: 'serviceId',
          helperText: panel == null ? 'v2 链接里 serviceId= 后面的数字；也可以把整条链接粘到 Token 栏' : '主控：${panel.serviceId ?? '没有'}',
          helperMaxLines: 2,
          errorText: serviceIdErr,
          errorMaxLines: 2,
        ),
      ),
    const SizedBox(height: 8),
    TextField(
      key: const ValueKey('po0-token'),
      controller: token,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.visiblePassword,
      onChanged: _watchers.putIfAbsent(token, () => _onChanged(token, setState)),
      decoration: InputDecoration(
        labelText: 'Token',
        hintText: panel == null ? 'pgnfw_…（可带 @槽位）' : 'pgnfw_…（不带 @槽位）',
        helperText: panel == null ? null : '主控：${maskPo0Token(panel.token)}',
        errorText: tokenErr,
        errorMaxLines: 3,
      ),
    ),
  ];
}
