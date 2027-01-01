import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';

import '../../config/direct_profile.dart';
import '../../panel/account.dart';
import '../../panel/client.dart';
import '../../panel/tv_pair.dart';
import '../../state/log_source.dart';
import '../../state/meow_settings.dart';
import '../../theme/m3.dart';
import '../../theme/m3_kit.dart';
import '../../theme/meow_dialog.dart';
import '../../theme/tokens.dart';

/// 发送的实现，测试里换掉
typedef TvSend = Future<TvReply> Function(TvInvite tv, {String? login, List<String> subscriptions, String sender});

/// 扫到电视上的二维码后：选要发什么，确认了才发。
Future<void> showTvSendDialog(BuildContext context, TvInvite tv, {TvSend send = sendToTv}) => showMeowDialog<void>(
  context,
  title: '发送到电视',
  builder: (_) => TvSendBody(tv: tv, send: send),
);

class TvSendBody extends ConsumerStatefulWidget {
  const TvSendBody({super.key, required this.tv, required this.send});

  final TvInvite tv;
  final TvSend send;

  @override
  ConsumerState<TvSendBody> createState() => _TvSendBodyState();
}

class _TvSendBodyState extends ConsumerState<TvSendBody> {
  late final MeowAccount _account = ref.read(meowSettingProvider).account;
  late final List<Profile> _profiles = [
    for (final p in ref.read(profilesProvider))
      if (p.url.isNotEmpty && !isDirectProfile(p.id)) p,
  ];
  late bool _login = _canLogin;
  // 缺省只带正在用的那份：电视内存小，也用不着全搬过去
  late final Set<String> _chosen = {
    for (final p in _profiles)
      if (p.id == ref.read(currentProfileIdProvider)) p.id,
  };
  bool _busy = false;
  bool _done = false;
  String _status = '';

  bool get _canLogin => _account.token.isNotEmpty;
  bool get _anything => _login || _chosen.isNotEmpty;

  void _checkSelection() {
    final account = ref.read(meowSettingProvider).account;
    if (account.token != _account.token || account.host != _account.host) {
      throw const TvPairException('手机上的账号已变更，请重新扫码');
    }
    final profiles = {for (final p in ref.read(profilesProvider)) p.id: p.url};
    for (final p in _profiles) {
      if (_chosen.contains(p.id) && profiles[p.id] != p.url) throw const TvPairException('手机上的订阅已变更，请重新扫码');
    }
  }

  Future<void> _send() async {
    if (_busy || _done) return;
    setState(() {
      _busy = true;
      _status = _login ? '正在向主控要登录码…' : '正在发送…';
    });
    try {
      if (_chosen.length > tvSubscriptionLimit) throw const TvPairException('一次最多发送 $tvSubscriptionLimit 份订阅');
      _checkSelection();
      final login = _login ? await ref.read(accountActionsProvider).tvLoginLink() : null;
      if (!mounted) return;
      // 登录码请求结束时，用户确认过的账号或订阅可能已被后台任务更新。
      if (_login) _checkSelection();
      setState(() => _status = '正在发送，电视登录和导入要一会儿…');
      final current = ref.read(currentProfileIdProvider);
      final urls = [
        for (final p in _profiles)
          if (_chosen.contains(p.id) && p.id == current) p.url,
        for (final p in _profiles)
          if (_chosen.contains(p.id) && p.id != current) p.url,
      ];
      final reply = await widget.send(widget.tv, login: login, subscriptions: urls, sender: '安卓手机');
      // 电视回复可能含有昵称、订阅地址等私人信息，只记结果。
      meowLog('发送到电视：${reply.ok ? '成功' : '失败'}');
      _finish(reply.ok, reply.message);
    } catch (e) {
      final text = switch (e) {
        PanelException(:final message) => message,
        TvPairException(:final message) => message,
        _ => '发送失败，请稍后再试',
      };
      meowLog('发送到电视失败（${e.runtimeType}）');
      _finish(false, text);
    }
  }

  void _finish(bool ok, String text) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = ok;
      _status = text.isEmpty ? (ok ? '电视已经收下' : '电视没能处理') : text;
    });
  }

  Widget _row({required String title, String? subtitle, required bool on, required ValueChanged<bool> set}) {
    final locked = _busy || _done;
    return M3ListRow(
      title: title,
      subtitle: subtitle,
      onTap: locked ? null : () => setState(() => set(!on)),
      trailing: Checkbox(value: on, onChanged: locked ? null : (v) => setState(() => set(v ?? false))),
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            !_canLogin && _profiles.isEmpty ? '手机上还没有登录，也没有订阅，没有东西可以发。' : '发给「${widget.tv.name}」。内容加密，只有这台电视能解开。',
            style: TextStyle(fontSize: MeowFont.body, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          if (_canLogin) ...[
            _row(
              title: '登录',
              subtitle: '电视用一次性登录码登录${_account.nickname.isEmpty ? '' : '「${_account.nickname}」'}',
              on: _login,
              set: (v) => _login = v,
            ),
            const SizedBox(height: 8),
          ],
          for (final p in _profiles) ...[
            _row(
              title: p.label ?? p.id,
              subtitle: '订阅',
              on: _chosen.contains(p.id),
              set: (v) => v ? _chosen.add(p.id) : _chosen.remove(p.id),
            ),
            const SizedBox(height: 8),
          ],
          if (_status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                _status,
                style: TextStyle(fontSize: MeowFont.body, color: _busy || _done ? cs.onSurface : cs.error),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _done
                ? () => Navigator.of(context).pop()
                : _busy || !_anything
                ? null
                : _send,
            child: Text(
              _done
                  ? '完成'
                  : _busy
                  ? '正在发送…'
                  : _status.isEmpty
                  ? '发送到电视'
                  : '再试一次',
            ),
          ),
        ],
      ),
    );
  }
}
