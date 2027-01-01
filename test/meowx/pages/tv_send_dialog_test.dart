import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/config/direct_profile.dart';
import 'package:bett_box/meowx/pages/me/account_card.dart';
import 'package:bett_box/meowx/pages/me/tv_send_dialog.dart';
import 'package:bett_box/meowx/panel/account.dart';
import 'package:bett_box/meowx/panel/client.dart';
import 'package:bett_box/meowx/panel/tv_pair.dart';
import 'package:bett_box/meowx/state/meow_settings.dart';
import 'package:bett_box/meowx/theme/meow_theme.dart';
import 'package:bett_box/meowx/theme/m3.dart';
import 'package:bett_box/models/models.dart';
import 'package:bett_box/providers/providers.dart';

class _Meow extends MeowSetting {
  _Meow(this.initial);
  final MeowSettings initial;
  @override
  MeowSettings build() => initial;
  @override
  void onUpdate(MeowSettings value) {}
}

class _Profiles extends Profiles {
  _Profiles(this.initial);
  final List<Profile> initial;
  @override
  List<Profile> build() => initial;
  @override
  void onUpdate(List<Profile> value) {}
}

class _ProfileId extends CurrentProfileId {
  @override
  String? build() => 'b';
  @override
  void onUpdate(String? value) {}
}

class _Actions extends AccountActions {
  _Actions(super.ref, this.failure);
  final String? failure;
  @override
  Future<String> tvLoginLink() async => failure == null ? 'miaomiaowu://login?host=h&code=c' : throw PanelException(failure!);
}

const _screen = ValueKey('screen');
final _tv = TvInvite(name: 'Xiaomi MiTV4', publicKey: Uint8List(32), host: '192.168.1.9', port: 1);
Profile _profile(String id, String label, {String? url}) =>
    Profile(id: id, label: label, url: url ?? 'https://$id.example.test/sub', autoUpdateDuration: const Duration(hours: 24));

Future<void> _open(WidgetTester tester, {bool loggedIn = true, List<Profile>? profiles, String? failure, required TvSend send}) async {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final theme = meowThemeData(brightness: Brightness.light, seed: MeowColors.brandSeed);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        meowSettingProvider.overrideWith(
          () => _Meow(
            MeowSettings(
              account: MeowAccount(host: 'https://p.example.test', token: loggedIn ? 't' : '', nickname: '小喵'),
            ),
          ),
        ),
        profilesProvider.overrideWith(
          () => _Profiles(profiles ?? [_profile('a', '备用机场'), _profile('b', '喵喵屋'), _profile(directProfileId, '直连', url: '')]),
        ),
        currentProfileIdProvider.overrideWith(_ProfileId.new),
        accountActionsProvider.overrideWith((ref) => _Actions(ref, failure)),
      ],
      child: RepaintBoundary(
        key: _screen,
        child: MaterialApp(
          theme: theme.copyWith(textTheme: theme.textTheme.apply(fontFamily: 'HarmonyOS_Sans')),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showTvSendDialog(context, _tv, send: send),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// 设了 MMX_SHOT_DIR 就把对话框存成图，给人看版式
Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['MMX_SHOT_DIR'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_screen));
    final image = await boundary.toImage(pixelRatio: 1.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

bool _checked(WidgetTester tester, int index) => tester.widgetList<Checkbox>(find.byType(Checkbox)).elementAt(index).value!;

void main() {
  setUpAll(() async {
    for (final family in ['HarmonyOS_Sans', 'Noto Sans SC', 'Roboto']) {
      await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/HarmonyOS_Sans_SC_Regular.ttf'))).load();
    }
  });

  testWidgets('从扫码入口识别电视配对码，等待用户确认后才发送', (tester) async {
    const qr =
        'meowx://tv-pair?v=1&name=Living%20Room&pk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&host=192.168.1.9&port=40981&os=android';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          meowSettingProvider.overrideWith(
            () => _Meow(
              const MeowSettings(
                account: MeowAccount(host: 'https://p.example.test', token: 't'),
              ),
            ),
          ),
          profilesProvider.overrideWith(() => _Profiles([])),
          currentProfileIdProvider.overrideWith(_ProfileId.new),
        ],
        child: MaterialApp(
          theme: meowThemeData(brightness: Brightness.light, seed: MeowColors.brandSeed),
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: TextButton(onPressed: () => handleScannedCode(context, ref, qr), child: const Text('扫码')),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('扫码'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Living Room'), findsOneWidget);
    expect(find.text('登录'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(find.byType(TvSendBody), findsNothing);
  });

  testWidgets('缺省带登录和正在用的那份；直连档不列；发出去的内容对得上', (tester) async {
    (String?, List<String>)? sent;
    await _open(
      tester,
      send: (tv, {login, subscriptions = const [], sender = ''}) async {
        sent = (login, subscriptions);
        return (ok: true, message: '已登录 小喵；已导入 1 份订阅');
      },
    );
    expect(find.textContaining('Xiaomi MiTV4'), findsOneWidget);
    expect(find.text('直连'), findsNothing);
    expect([for (var i = 0; i < 3; i++) _checked(tester, i)], [true, false, true]);
    await _shot(tester, 'tv_send');
    // 再勾上备用：正在用的那份仍排第一，电视最后停在它上面
    await tester.tap(find.text('备用机场'));
    await tester.pump();
    await tester.tap(find.text('发送到电视').last);
    await tester.pumpAndSettle();
    expect(sent!.$1, 'miaomiaowu://login?host=h&code=c');
    expect(sent!.$2, ['https://b.example.test/sub', 'https://a.example.test/sub']);
    expect(find.text('已登录 小喵；已导入 1 份订阅'), findsOneWidget);
    await _shot(tester, 'tv_sent');
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.byType(TvSendBody), findsNothing);
  });

  testWidgets('没登录时只有订阅；一样都没勾不能发', (tester) async {
    await _open(tester, loggedIn: false, send: (tv, {login, subscriptions = const [], sender = ''}) async => fail('不该发'));
    expect(find.text('登录'), findsNothing);
    await tester.tap(find.text('喵喵屋'));
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  testWidgets('什么都没有时说明白', (tester) async {
    await _open(tester, loggedIn: false, profiles: [], send: (tv, {login, subscriptions = const [], sender = ''}) async => fail('不该发'));
    expect(find.textContaining('没有东西可以发'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  testWidgets('要登录码失败就不连电视', (tester) async {
    await _open(tester, failure: '登录已过期，请先在手机上重新登录', send: (tv, {login, subscriptions = const [], sender = ''}) async => fail('不该发'));
    await tester.tap(find.text('发送到电视').last);
    await tester.pumpAndSettle();
    expect(find.text('登录已过期，请先在手机上重新登录'), findsOneWidget);
    expect(find.text('再试一次'), findsOneWidget);
  });

  testWidgets('等待时禁用重复提交，电视拒收后可重新发送', (tester) async {
    var calls = 0;
    final pending = Completer<TvReply>();
    await _open(
      tester,
      send: (tv, {login, subscriptions = const [], sender = ''}) async {
        calls++;
        return calls == 1 ? await pending.future : (ok: true, message: '已导入');
      },
    );
    await tester.tap(find.text('发送到电视').last);
    await tester.pump();
    expect(calls, 1);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    pending.complete((ok: false, message: '导入失败'));
    await tester.pumpAndSettle();
    expect(find.text('导入失败'), findsOneWidget);
    await tester.tap(find.text('再试一次'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('完成'), findsOneWidget);
  });

  testWidgets('扫码后账号换了不能发给电视', (tester) async {
    var sent = false;
    await _open(
      tester,
      send: (tv, {login, subscriptions = const [], sender = ''}) async {
        sent = true;
        return (ok: true, message: '不应发送');
      },
    );
    final c = ProviderScope.containerOf(tester.element(find.byType(TvSendBody)), listen: false);
    c.read(meowSettingProvider.notifier).updateState((s) => s.copyWith(account: s.account.copyWith(token: 'changed')));
    await tester.tap(find.text('发送到电视').last);
    await tester.pumpAndSettle();
    expect(sent, isFalse);
    expect(find.textContaining('重新扫码'), findsOneWidget);
  });
}
