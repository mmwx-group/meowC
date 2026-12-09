import 'dart:convert';
import 'dart:typed_data';

import 'package:bett_box/meowx/panel/client.dart';
import 'package:bett_box/meowx/panel/crypto.dart';
import 'package:bett_box/meowx/panel/models.dart';
import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _RotatedKeyClient extends PanelClient {
  _RotatedKeyClient(Dio dio, this.oldKey, this.newKey)
    : super('https://users.example.test:8443', dio: dio);

  final Uint8List oldKey, newKey;
  int refreshes = 0;

  @override
  Future<Uint8List> masterPub({bool refresh = false}) async {
    if (refresh) refreshes++;
    return refresh ? newKey : oldKey;
  }
}

void main() {
  test('从用户网页地址登录时，接口使用该域名和端口', () {
    final client = PanelClient(
      'users.example.test:8443/login?next=/user#/subscriptions',
    );
    expect(client.base, 'https://users.example.test:8443');
    expect(client.host, 'users.example.test');
    expect(PanelClient('HTTP://[::1]:8080/').base, 'http://[::1]:8080');
  });

  test('扫码和手填地址共用解析规则，并保留自定义部署前缀', () {
    final link = Uri(
      scheme: 'miaomiaowu',
      host: 'login',
      queryParameters: {
        'host': 'HTTPS://users.example.test:8443/mmw/login?next=/user',
        'code': 'a+b/c=d&e',
      },
    );
    expect(parseLoginLink(link), (
      base: 'https://users.example.test:8443/mmw',
      code: 'a+b/c=d&e',
    ));
    expect(
      PanelClient('users.example.test:8443/mmw/').base,
      'https://users.example.test:8443/mmw',
    );
    expect(
      parseLoginLink(
        link.replace(queryParameters: {'host': 'ftp://other', 'code': 'c'}),
      ),
      isNull,
    );
  });

  test('主控在兑换前拒绝旧密钥，使用新密钥重发并取到会话', () async {
    final dio = Dio();
    addTearDown(dio.close);
    final server = await X25519().newKeyPair();
    final newKey = Uint8List.fromList((await server.extractPublicKey()).bytes);
    final oldKey = await X25519().newKeyPair();
    final client = _RotatedKeyClient(
      dio,
      Uint8List.fromList((await oldKey.extractPublicKey()).bytes),
      newKey,
    );
    final requests = <Uri>[];
    String? redeemedCode;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (opts, handler) async {
          requests.add(opts.uri);
          if (requests.length == 1) {
            handler.resolve(
              Response<dynamic>(
                requestOptions: opts,
                statusCode: 400,
                headers: Headers.fromMap({
                  'content-type': ['application/json'],
                }),
                data: utf8.encode('{"error":"bad envelope"}'),
              ),
            );
            return;
          }
          final envelope = await (opts.data as Stream<List<int>>)
              .expand((part) => part)
              .toList();
          final ephemeral = envelope.sublist(0, 32);
          final shared = await X25519().sharedSecretKey(
            keyPair: server,
            remotePublicKey: SimplePublicKey(
              ephemeral,
              type: KeyPairType.x25519,
            ),
          );
          Future<SecretKey> derive(String info) =>
              Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
                secretKey: shared,
                nonce: [...ephemeral, ...newKey],
                info: utf8.encode(info),
              );
          final plain = await MeowCrypto.open(
            envelope.sublist(32),
            key: await derive(MeowCrypto.rpcC2S),
          );
          redeemedCode =
              (jsonDecode(utf8.decode(plain)) as Map)['code'] as String;
          final response = await MeowCrypto.seal(
            utf8.encode('{"token":"session"}'),
            key: await derive(MeowCrypto.rpcS2C),
            nonce: MeowCrypto.randomBytes(12),
          );
          handler.resolve(
            Response<dynamic>(
              requestOptions: opts,
              statusCode: 200,
              data: response,
            ),
          );
        },
      ),
    );
    expect(await client.loginQr('once'), isA<LoginSuccess>());
    expect(redeemedCode, 'once');
    expect(client.refreshes, 1);
    expect(
      requests.map((u) => u.toString()),
      List.filled(2, 'https://users.example.test:8443/api/secure/rpc'),
    );
  });

  test('登录入口返回 HTML 时指出实际地址和状态码', () async {
    final dio = Dio();
    addTearDown(dio.close);
    final requests = <Uri>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options.uri);
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 404,
              headers: Headers.fromMap({
                'content-type': ['text/html; charset=utf-8'],
              }),
              data: options.method == 'POST'
                  ? utf8.encode('<html><body>Page not found</body></html>')
                  : '',
            ),
          );
        },
      ),
    );
    final cache = MemoryCertCache();
    final key = Uint8List(32)..[0] = 9;
    await cache.write('users.example.test:8443', key, 2000000000);
    final client = PanelClient(
      'https://users.example.test:8443/login',
      dio: dio,
      cache: cache,
    );
    await expectLater(
      client.loginQr('test-code'),
      throwsA(
        isA<PanelException>().having(
          (e) => e.message,
          'message',
          contains(
            'https://users.example.test:8443/api/secure/rpc 返回了网页（HTTP 404）',
          ),
        ),
      ),
    );
    expect(
      requests.map((u) => u.path),
      containsAll(['/api/secure/cert', '/api/secure/rpc']),
    );
    expect(await cache.read('users.example.test:8443'), key);
  });
}
