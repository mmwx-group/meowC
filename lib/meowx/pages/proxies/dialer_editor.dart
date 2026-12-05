import 'package:flutter/material.dart';

import '../../app/window_controls.dart';
import '../../config/dialer_chains.dart';

typedef SaveDialer =
    Future<void> Function(
      DialerTarget exit,
      String? previous,
      String? choice,
      Map<String, String> selections,
    );
bool dialerDesktop(TargetPlatform platform) =>
    platform == TargetPlatform.windows || platform == TargetPlatform.linux;

class DialerActions extends InheritedWidget {
  final void Function(String? exit) open;
  const DialerActions({super.key, required this.open, required super.child});
  static DialerActions? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DialerActions>();
  @override
  bool updateShouldNotify(DialerActions oldWidget) => oldWidget.open != open;
}

enum _Page { exits, detail, picker, merged }

class DialerEditor extends StatefulWidget {
  const DialerEditor({
    super.key,
    required this.profileId,
    required this.load,
    required this.save,
    required this.close,
    this.initialExit,
    this.desktop = false,
  });
  final String profileId;
  final String? initialExit;
  final bool desktop;
  final Future<DialerCatalog> Function() load;
  final SaveDialer save;
  final VoidCallback close;
  @override
  State<DialerEditor> createState() => _DialerEditorState();
}

class _DialerEditorState extends State<DialerEditor> {
  DialerCatalog? catalog;
  DialerTarget? exit;
  String? draft, original, issue, scope;
  bool saving = false;
  bool? groupsOnly;
  String query = '', exitQuery = '';
  final memberPicks = <String, String>{};
  final installed = <DialerTarget>{};
  Set<DialerTarget> cyclic = {};
  _Page page = _Page.exits;
  DialerProfile get home => catalog!.profiles[widget.profileId]!;
  DialerTarget? get front => parseDialer(draft);
  DialerProfile? get source => catalog?.profiles[front?.profile];
  String? get native => home.entries[exit]?['dialer-proxy'] as String?;
  String? badge(DialerTarget target) {
    final binding = home.overrides[target.key];
    return binding == null
        ? (home.entries[target]?['dialer-proxy'] as String?)
        : parseDialer(binding)?.name;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.load();
      if (!mounted) return;
      final dest = data.profiles[widget.profileId];
      if (dest == null) throw const DialerIssue('当前订阅已移除');
      for (final entry in dest.overrides.entries) {
        final r = parseDialer(entry.key);
        if (r != null) {
          try {
            installed.addAll(data.preview(r, entry.value).imported.keys);
          } on Exception {
            /* shown when opened */
          }
        }
      }
      setState(() {
        catalog = data;
        final initial = widget.initialExit;
        final first = parseDialer(initial) ?? dest.named[initial];
        if (first != null && dest.exits.contains(first)) {
          if (parseDialer(initial) != null ||
              dest.exits.where((r) => dest.display(r) == initial).length == 1) {
            _select(first);
          } else {
            exitQuery = initial!;
          }
        }
      });
    } catch (e) {
      if (mounted) setState(() => issue = e.toString());
    }
  }

  bool get _openedFromNode => widget.initialExit != null;
  void _select(DialerTarget target) {
    exit = target;
    cyclic = catalog!.cyclicFronts(target);
    original = draft = home.overrides[target.key];
    memberPicks.clear();
    issue = null;
    page = _Page.detail;
  }

  void _choose(String? value) => setState(() {
    draft = value;
    issue = null;
    memberPicks.clear();
    page = _Page.detail;
  });
  void _back() {
    if (saving) return;
    if (page == _Page.picker) {
      setState(() => page = _Page.detail);
      return;
    }
    if (page == _Page.merged || (page == _Page.detail && !_openedFromNode)) {
      setState(() {
        page = _Page.exits;
        exit = null;
        issue = null;
      });
      return;
    }
    widget.close();
  }

  Future<void> _save() async {
    setState(() {
      saving = true;
      issue = null;
    });
    try {
      await widget.save(exit!, original, draft, memberPicks);
      if (mounted) widget.close();
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          issue = e.toString();
        });
      }
    }
  }

  Text _line(String value) =>
      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis);
  Widget _row(
    String title, {
    String? sub,
    IconData? icon,
    VoidCallback? tap,
    bool selected = false,
    Key? key,
  }) => ListTile(
    key: key,
    dense: true,
    selected: selected,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    leading: icon == null ? null : Icon(icon, size: 20),
    title: _line(title),
    subtitle: sub == null || sub.isEmpty ? null : _line(sub),
    trailing: selected
        ? const Icon(Icons.check_rounded, size: 19)
        : tap == null
        ? null
        : const Icon(Icons.chevron_right_rounded, size: 19),
    onTap: saving ? null : tap,
  );
  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );
  Widget _card(List<Widget> rows) => Card(
    elevation: 0,
    margin: const EdgeInsets.symmetric(vertical: 4),
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    child: Column(children: rows),
  );
  Widget _search(
    String label,
    String value,
    ValueChanged<String> change,
    Key key,
  ) => TextFormField(
    key: key,
    initialValue: value,
    onChanged: change,
    decoration: InputDecoration(
      isDense: true,
      filled: true,
      hintText: label,
      prefixIcon: const Icon(Icons.search_rounded),
      border: OutlineInputBorder(
        borderSide: BorderSide.none,
        borderRadius: BorderRadius.circular(16),
      ),
    ),
  );
  Widget _exits() {
    final entries = home.exits
        .where(
          (e) =>
              home.display(e).toLowerCase().contains(exitQuery.toLowerCase()),
        )
        .toList();
    entries.sort(
      (a, b) => (badge(b) == null ? 0 : 1).compareTo(badge(a) == null ? 0 : 1),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('出口节点 · ${home.label}'),
        Padding(
          padding: const EdgeInsets.all(8),
          child: _search(
            '搜索出口节点',
            exitQuery,
            (s) => setState(() => exitQuery = s),
            const ValueKey('exit-search'),
          ),
        ),
        Expanded(
          child: ListView.builder(
            key: const PageStorageKey('dialer-exits'),
            itemCount: entries.length + 1,
            itemBuilder: (_, i) {
              if (i == 0) {
                return _row(
                  '已合并的代理',
                  sub: '${installed.length} 项',
                  icon: Icons.layers_outlined,
                  tap: () => setState(() {
                    page = _Page.merged;
                    issue = null;
                  }),
                );
              }
              final r = entries[i - 1];
              return _row(
                home.display(r),
                sub: [
                  if (r.provider != null) r.provider!,
                  badge(r) ?? home.entries[r]?['type'],
                ].whereType<String>().join(' · '),
                icon: Icons.north_east_rounded,
                selected: exit == r && page != _Page.merged,
                key: ValueKey('exit:${r.key}'),
                tap: () => setState(() => _select(r)),
              );
            },
          ),
        ),
        if (entries.isEmpty)
          const Padding(padding: EdgeInsets.all(14), child: Text('没有匹配的出口节点')),
      ],
    );
  }

  Widget _merged() => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      _heading('已合并的代理'),
      if (installed.isEmpty)
        _row('还没有已合并的代理')
      else
        for (final r in installed)
          _row(
            r.name,
            sub: catalog!.profiles[r.profile]?.label,
            icon: r.group ? Icons.layers_outlined : Icons.dns_outlined,
          ),
    ],
  );
  Widget _picker() {
    final candidates = <DialerTarget>[
      for (final p in catalog!.profiles.values)
        if (scope == null || scope == p.id)
          for (final r in p.entries.keys)
            if ((groupsOnly == null || r.group == groupsOnly) &&
                !const {
                  'GLOBAL',
                  'DIRECT',
                  'REJECT',
                  'PASS',
                  'COMPATIBLE',
                  'REJECT-DROP',
                  'PASS-RULE',
                }.contains(r.name) &&
                (r.group ||
                    p.entries[r]?['type'] != 'tailscale' ||
                    p.id == home.id) &&
                p.display(r).toLowerCase().contains(query.toLowerCase()))
              r,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('选择前置代理'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: _search(
            '搜索节点或代理组',
            query,
            (s) => setState(() => query = s),
            const ValueKey('front-search'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 5, 10, 0),
          child: DropdownButton<String?>(
            isExpanded: true,
            value: scope,
            hint: const Text('全部本机订阅'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('全部本机订阅'),
              ),
              for (final p in catalog!.profiles.values)
                DropdownMenuItem<String?>(value: p.id, child: _line(p.label)),
            ],
            onChanged: (v) => setState(() => scope = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Wrap(
            spacing: 6,
            children: [
              for (final (value, label) in const [
                (null, '全部'),
                (false, '节点'),
                (true, '代理组'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: groupsOnly == value,
                  onSelected: (_) => setState(() => groupsOnly = value),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            key: ValueKey((scope, groupsOnly, query)),
            itemCount: candidates.length + 1,
            itemBuilder: (_, i) {
              if (i == 0) {
                return _row(
                  '跟随订阅',
                  sub: '使用订阅原始配置',
                  icon: Icons.undo_rounded,
                  selected: draft == null,
                  tap: () => _choose(null),
                );
              }
              final r = candidates[i - 1], p = catalog!.profiles[r.profile]!;
              return _row(
                p.display(r),
                sub: [
                  p.label,
                  if (r.provider != null) r.provider!,
                  cyclic.contains(r)
                      ? (r == exit ? '当前出口' : '会与出口形成循环')
                      : r.group
                      ? '代理组'
                      : p.entries[r]!['type'],
                ].join(' · '),
                icon: r.group ? Icons.layers_outlined : Icons.dns_outlined,
                selected: front == r,
                key: ValueKey('front:${r.key}'),
                tap: cyclic.contains(r) ? null : () => _choose(r.key),
              );
            },
          ),
        ),
        if (candidates.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('没有匹配的节点或代理组'),
          ),
      ],
    );
  }

  Widget _detail() {
    DialerPreview? preview;
    String? error;
    try {
      preview = catalog!.preview(exit!, draft);
    } on Exception catch (e) {
      error = e.toString();
    }
    final r = front, src = source;
    final upstream = r != null
        ? src?.display(r) ?? r.name
        : draft == dialerOff
        ? null
        : native;
    final merged = preview?.imported ?? const <DialerTarget, DialerMap>{};
    final dirty = draft != original || memberPicks.isNotEmpty;
    return Column(
      children: [
        Expanded(
          child: ListView(
            key: ValueKey(exit),
            padding: const EdgeInsets.all(12),
            children: [
              _heading('出口节点'),
              _card([
                _row(
                  home.display(exit!),
                  sub: home.label,
                  icon: Icons.north_east_rounded,
                ),
              ]),
              _heading('连接路径'),
              _card([
                _row(
                  [
                    '本机',
                    if (upstream?.isNotEmpty == true) upstream!,
                    home.display(exit!),
                  ].join(' → '),
                  icon: Icons.route_outlined,
                ),
              ]),
              _heading('前置代理'),
              _card([
                _row(
                  upstream?.isNotEmpty == true ? upstream! : '无前置代理',
                  sub: r != null
                      ? src?.label ?? '来源订阅已移除'
                      : draft == dialerOff
                      ? '直接连接此出口'
                      : '跟随订阅',
                  icon: r?.group == true
                      ? Icons.layers_outlined
                      : Icons.link_rounded,
                  key: const ValueKey('change-upstream'),
                  tap: () => setState(() {
                    page = _Page.picker;
                    query = '';
                    scope = null;
                    groupsOnly = null;
                    issue = null;
                  }),
                ),
                if (upstream?.isNotEmpty == true ||
                    (draft != null && draft != dialerOff))
                  _row(
                    '取消链式代理',
                    icon: Icons.link_off_rounded,
                    tap: () =>
                        _choose(native?.isNotEmpty == true ? dialerOff : null),
                  ),
                if (draft == dialerOff)
                  _row(
                    '跟随订阅',
                    icon: Icons.undo_rounded,
                    tap: () => _choose(null),
                  ),
              ]),
              if (r != null &&
                  r.group &&
                  src != null &&
                  preview != null &&
                  src.entries[r]?['type'] == 'select')
                _groupMembers(r, src),
              if (merged.isNotEmpty)
                _card([
                  ExpansionTile(
                    title: const Text('跨订阅合并'),
                    subtitle: Text(
                      '${merged.keys.where((k) => !installed.contains(k)).length} 项新增 · ${merged.keys.where(installed.contains).length} 项复用',
                    ),
                    children: [
                      for (final k in merged.keys)
                        _row(
                          k.name,
                          sub: catalog!.profiles[k.profile]?.label,
                          icon: k.group
                              ? Icons.layers_outlined
                              : Icons.dns_outlined,
                        ),
                    ],
                  ),
                ]),
              if (issue != null || error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    issue ?? error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: saving || !dirty || (error != null && draft != null)
                  ? null
                  : _save,
              icon: saving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(
                saving
                    ? '保存中…'
                    : merged.keys.any((k) => !installed.contains(k))
                    ? '合并并保存'
                    : '保存',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _groupMembers(DialerTarget group, DialerProfile src) {
    final members = src.members(src.entries[group]!);
    final groupName = src.id == home.id ? group.name : group.alias(home.id);
    String runtime(Object item) => item is String
        ? item
        : (item as DialerTarget).profile == home.id &&
              (src.id == home.id || item.provider == null)
        ? home.display(item)
        : item.alias(home.id);
    String label(Object item) =>
        item is String ? item : src.display(item as DialerTarget);
    final selected = memberPicks[groupName] ?? home.selected[groupName];
    final current =
        members.where((m) => runtime(m) == selected).firstOrNull ??
        members
            .where((m) => label(m) == src.selected[group.name])
            .firstOrNull ??
        members.first;
    return _card([
      ExpansionTile(
        title: const Text('当前组成员'),
        subtitle: _line(label(current)),
        children: [
          for (final m in members)
            _row(
              label(m),
              selected: m == current,
              tap: () => setState(() => memberPicks[groupName] = runtime(m)),
            ),
        ],
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: !widget.desktop,
        child: LayoutBuilder(
          builder: (context, box) {
            final split = widget.desktop && box.maxWidth >= 540;
            final root = page == _Page.exits;
            return PopScope(
              canPop:
                  !saving && (root || page == _Page.detail && _openedFromNode),
              onPopInvokedWithResult: (didPop, result) {
                if (!didPop && !saving) _back();
              },
              child: DesktopPageToolbar.layout(
                context,
                leftInset: 0,
                header: Row(
                  children: [
                    IconButton(
                      tooltip: '返回节点列表',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: saving ? null : widget.close,
                    ),
                    if (!root && (!split || page == _Page.picker))
                      IconButton(
                        tooltip: '返回上一步',
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: saving ? null : _back,
                      ),
                    Expanded(
                      child: Text(
                        '链式代理',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
                body: (inlineHeader) => Column(
                  children: [
                    ?inlineHeader,
                    Expanded(
                      child: catalog == null
                          ? Center(
                              child: issue == null
                                  ? const CircularProgressIndicator()
                                  : Text(issue!),
                            )
                          : split
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  width: (box.maxWidth * .34).clamp(200, 320),
                                  child: _exits(),
                                ),
                                const VerticalDivider(width: 1),
                                Expanded(
                                  child: switch (page) {
                                    _Page.picker => _picker(),
                                    _Page.detail => _detail(),
                                    _Page.merged => _merged(),
                                    _Page.exits => Center(
                                      child: Text(
                                        '选择要配置的出口节点',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                    ),
                                  },
                                ),
                              ],
                            )
                          : switch (page) {
                              _Page.exits => _exits(),
                              _Page.detail => _detail(),
                              _Page.picker => _picker(),
                              _Page.merged => _merged(),
                            },
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
