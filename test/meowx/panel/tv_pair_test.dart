import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/panel/client.dart';
import 'package:bett_box/meowx/panel/crypto.dart';
import 'package:bett_box/meowx/panel/tv_pair.dart';

/// 照内核 `src/tv_pair.rs` 的格式写的假电视：收一份、回一份。
class _Tv {
  _Tv(this._key, this._server);
  final SimpleKeyPair _key;
  final ServerSocket _server;
  Map<String, dynamic>? got;

  static Future<_Tv> start(Map<String, dynamic>? reply) async {
    final tv = _Tv(await X25519().newKeyPair(), await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));
    tv._server.listen((phone) async {
      final all = BytesBuilder();
      await for (final part in phone) {
        all.add(part);
        if (all.length >= 37 && all.length >= 37 + ByteData.sublistView(all.toBytes()).getUint32(33)) break;
      }
      final raw = all.toBytes();
      final peer = raw.sublist(1, 33);
      final own = (await tv._key.extractPublicKey()).bytes;
      final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
        secretKey: await X25519().sharedSecretKey(
          keyPair: tv._key,
          remotePublicKey: SimplePublicKey(peer, type: KeyPairType.x25519),
        ),
        nonce: [...peer, ...own],
        info: utf8.encode('meowx-tv-pair-v1'),
      );
      expect(raw.first, 1);
      tv.got = json.decode(utf8.decode(await MeowCrypto.open(raw.sublist(37), key: key))) as Map<String, dynamic>;
      if (reply != null) {
        final body = await MeowCrypto.seal(utf8.encode(json.encode(reply)), key: key, nonce: MeowCrypto.randomBytes(12));
        final frame = [...(ByteData(4)..setUint32(0, body.length)).buffer.asUint8List(), ...body];
        // 拆成两段发：手机不能假定一次收全
        phone.add(frame.sublist(0, 3));
        await phone.flush();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        phone.add(frame.sublist(3));
      }
      await phone.close();
    });
    return tv;
  }

  Future<TvInvite> invite() async =>
      TvInvite(name: '客厅电视', publicKey: Uint8List.fromList((await _key.extractPublicKey()).bytes), host: '127.0.0.1', port: _server.port);
  Future<void> close() => _server.close();
}

class _CodeClient extends PanelClient {
  _CodeClient(this.reply) : super('https://panel.example.test:8443/mmw');
  final Map<String, dynamic> reply;

  @override
  Future<({int status, Map<String, dynamic> body})> rpcWithStatus(
    String path, {
    String method = 'POST',
    Map<String, dynamic> payload = const {},
    String? token,
  }) async {
    expect((path, method, token), ('/user/qr-login/create', 'POST', 'session'));
    return (status: 200, body: reply);
  }
}

String _qr({String v = '1', String host = '192.168.1.9', String port = '40981', String? pk}) =>
    'meowx://tv-pair?v=$v&name=Xiaomi%20TV%20a%2Bb&pk=${pk ?? base64Url.encode(List.filled(32, 7)).replaceAll('=', '')}&host=$host&port=$port&os=android';

Matcher _fails(String part) => throwsA(isA<TvPairException>().having((e) => e.message, 'message', contains(part)));

void main() {
  test('认得电视二维码，别的码不认', () {
    expect(TvInvite.matches(_qr()), isTrue);
    expect(TvInvite.matches('miaomiaowu://login?host=a&code=b'), isFalse);
    expect(TvInvite.matches('https://example.com/meowx://tv-pair'), isFalse);
    final tv = TvInvite.parse(_qr());
    expect((tv.name, tv.host, tv.port, tv.publicKey.length), ('Xiaomi TV a+b', '192.168.1.9', 40981, 32));
  });

  test('只发给局域网：公网地址、域名、本机地址都拒绝', () {
    for (final host in ['8.8.8.8', 'evil.example.com', '172.32.0.1', '127.0.0.1', '100.64.0.1', '%5B2001:db8::1%5D']) {
      expect(() => TvInvite.parse(_qr(host: host)), _fails('不在局域网内'), reason: host);
    }
    for (final host in ['10.0.2.15', '172.16.3.4', '192.168.31.8', '169.254.7.7']) {
      expect(TvInvite.parse(_qr(host: host)).host, host);
    }
  });

  test('坏的二维码给得出原因', () {
    expect(() => TvInvite.parse(_qr(v: '2')), _fails('先更新手机'));
    expect(() => TvInvite.parse(_qr(port: '0')), _fails('没有电视的地址'));
    expect(() => TvInvite.parse(_qr(pk: 'AAAA')), _fails('不完整'));
    expect(() => TvInvite.parse(_qr(pk: '!!')), _fails('不完整'));
  });

  test('发一次：电视解得开，回话分段到也收得全', () async {
    final tv = await _Tv.start({'ok': true, 'message': '已导入 1 份订阅'});
    addTearDown(tv.close);
    final reply = await sendToTv(
      await tv.invite(),
      login: 'miaomiaowu://login?host=x&code=y',
      subscriptions: ['https://a/b'],
      sender: '安卓手机',
    );
    expect(reply, (ok: true, message: '已导入 1 份订阅'));
    expect(tv.got, {
      'login': 'miaomiaowu://login?host=x&code=y',
      'subscriptions': ['https://a/b'],
      'sender': '安卓手机',
    });
    // 没选登录时不带这个字段
    await sendToTv(await tv.invite(), subscriptions: ['https://a/b']);
    expect(tv.got!.containsKey('login'), isFalse);
  });

  test('电视直接挂断、没人监听、一直不回，各有各的说法', () async {
    final silent = await _Tv.start(null);
    final invite = await silent.invite();
    await expectLater(sendToTv(invite), _fails('重新扫电视上现在的二维码'));
    await silent.close();
    await expectLater(sendToTv(invite), _fails('连不上「客厅电视」'));
    final stuck = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(stuck.close);
    stuck.listen((_) {});
    final waiting = TvInvite(name: '电视', publicKey: invite.publicKey, host: '127.0.0.1', port: stuck.port);
    await expectLater(sendToTv(waiting, replyTimeout: const Duration(milliseconds: 200)), _fails('一直没有回复'));
  });

  test('登录码链接：新主控给地址，老主控用当前地址', () async {
    expect(
      await _CodeClient({'success': true, 'code': 'a+b/c'}).loginLink('session'),
      'miaomiaowu://login?host=https%3A%2F%2Fpanel.example.test%3A8443%2Fmmw&code=a%2Bb%2Fc',
    );
    expect(
      await _CodeClient({'code': 'x', 'host': 'https://users.example.test'}).loginLink('session'),
      'miaomiaowu://login?host=https%3A%2F%2Fusers.example.test&code=x',
    );
    await expectLater(
      _CodeClient({'error': 'unauthorized'}).loginLink('session'),
      throwsA(isA<PanelException>().having((e) => e.message, 'message', 'unauthorized')),
    );
  });

  test('拒绝冒充电视的前缀、不明确的地址和损坏的查询参数', () {
    for (final prefix in ['meowx://tv-pair.example', 'meowx://tv-pair@other', 'https://tv-pair', 'meowx://tv-pair/path']) {
      final wrong = _qr().replaceFirst('meowx://tv-pair', prefix);
      expect(TvInvite.matches(wrong), isFalse, reason: prefix);
      expect(() => TvInvite.parse(wrong), _fails('不完整'));
    }
    expect(() => TvInvite.parse('${_qr()}&host=10.0.0.1'), _fails('不完整'));
    expect(() => TvInvite.parse(_qr().replaceFirst('Xiaomi', '%FF')), _fails('不完整'));
    expect(TvInvite.parse(_qr().replaceFirst('meowx://tv-pair', 'MEOWX://TV-PAIR')).port, 40981);
  });

  test('电视回话缺少有效的处理结果时提示刷新', () async {
    for (final bad in [
      <String, dynamic>{},
      {'ok': 'yes'},
      {'ok': true, 'message': 42},
    ]) {
      final tv = await _Tv.start(bad);
      addTearDown(tv.close);
      await expectLater(sendToTv(await tv.invite()), _fails('看不懂电视的回复'));
    }
  });

  test('超出电视处理上限时在联网前就拒绝', () async {
    final tv = await _Tv.start({'ok': true});
    addTearDown(tv.close);
    final target = await tv.invite();
    await expectLater(sendToTv(target, subscriptions: List.generate(21, (i) => 'https://example.test/$i')), _fails('20'));
    await expectLater(sendToTv(target, subscriptions: ['x' * 65536]), _fails('内容太多'));
    expect(tv.got, isNull);
  });

  test('申请登录码失败时不把错误代码拼成登录链接', () async {
    await expectLater(
      _CodeClient({'success': false, 'error': 'unauthorized', 'code': 401}).loginLink('session'),
      throwsA(isA<PanelException>().having((e) => e.message, 'message', 'unauthorized')),
    );
    await expectLater(
      _CodeClient({'code': 'x', 'host': 'file:///dummy'}).loginLink('session'),
      throwsA(isA<PanelException>().having((e) => e.message, 'message', contains('登录地址'))),
    );
  });

  // 对真的电视（或模拟器）发一次：MMX_TV_QR=二维码内容，MMX_TV_ADDR=能连到它的 host:port，MMX_TV_SUB=订阅地址
  test('对真电视发一次', () async {
    final env = Platform.environment;
    final scanned = TvInvite.parse(env['MMX_TV_QR']!);
    final addr = (env['MMX_TV_ADDR'] ?? '${scanned.host}:${scanned.port}').split(':');
    final watch = Stopwatch()..start();
    final reply = await sendToTv(
      TvInvite(name: scanned.name, publicKey: scanned.publicKey, host: addr[0], port: int.parse(addr[1])),
      login: env['MMX_TV_LOGIN'],
      subscriptions: [?env['MMX_TV_SUB']],
      sender: '测试',
    );
    // ignore: avoid_print
    print('「${scanned.name}」$reply 用时 ${watch.elapsedMilliseconds} ms');
    expect(reply.ok, isTrue);
  }, skip: Platform.environment.containsKey('MMX_TV_QR') ? false : '要有真电视');
}
