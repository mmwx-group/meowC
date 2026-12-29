import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/config/subscription_device.dart';
import 'package:bett_box/meowx/config/subscription_headers.dart';
import 'package:bett_box/meowx/net/subscription_fetch.dart';
import 'package:bett_box/meowx/panel/models.dart' show RemoteSubscription;

void main() {
  const panel = 'https://panel.test';
  const short = '$panel/x/short';
  String fixture(int n) =>
      base64Url.encode(List.filled(32, n)).replaceAll('=', '');

  test('按主控源隔离，共享并发首次请求，短链、单套餐、合并和推送复用', () async {
    final store = <String, String>{};
    var calls = 0;
    final devices = SubscriptionDevices((origin) async {
      calls++;
      return store.putIfAbsent(origin, () => fixture(store.length + 1));
    }, 'android');
    final two = await Future.wait([
      devices.headers(short, panel, null),
      devices.headers(
        '$panel/api/user/package-subscribe?assignment_id=1',
        panel,
        null,
      ),
    ]);
    expect(calls, 1);
    final key = two.first![deviceKeyHeader];
    expect(two.last![deviceKeyHeader], key);
    final push = await devices.headers(
      '$panel/api/user/package-subscribe?merged=1',
      panel,
      {'mmwx-refresh': 'push', 'X-MeowX-Mesh': 'off'},
    );
    expect(push, {
      deviceKeyHeader: key,
      devicePlatformHeader: 'android',
      'mmwx-refresh': 'push',
      'X-MeowX-Mesh': 'off',
    });
    final other = await devices.headers(
      'https://other.test/api/clash/subscribe',
      'other.test',
      null,
    );
    expect(other![deviceKeyHeader], isNot(key));
  });

  test('反代前缀内的短链和套餐共用主控身份，不能跳到其他应用', () async {
    const base = '$panel/gate';
    const shortUrl = '$base/x/short';
    const path = '/gate/api/user/package-subscribe?merged=1';
    final devices = SubscriptionDevices((origin) async {
      expect(origin, panel);
      return fixture(1);
    }, 'android');
    for (final url in [shortUrl, '$panel$path']) {
      final headers = await devices.headers(url, base, null);
      expect(headers?[deviceKeyHeader], fixture(1));
    }
    expect(deviceRedirect(Uri.parse(shortUrl), path).toString(), '$panel$path');
    for (final url in [
      short,
      '$panel/gateway/x/a',
      '$base/x/a?device_token=sample',
      '$base/x/a%2fb',
      '$base/x/../token',
    ]) {
      expect(await devices.headers(url, base, null), isNull);
      expect(
        () => deviceRedirect(Uri.parse(shortUrl), url),
        throwsA(isA<SubscriptionDeviceException>()),
      );
    }
  });

  test('外链、第三方专用链接、跨端口和非 TLS 不访问安装凭据', () async {
    final devices = SubscriptionDevices(
      (_) => throw StateError('unexpected lookup'),
      'windows',
    );
    for (final url in [
      'https://third.test/x/a',
      '$short?device%5Ftoken=sample',
      '$panel:9443/x/a',
      'http://panel.test/x/a',
      '$panel/api/user/token',
      'https://user@panel.test/x/a',
    ]) {
      expect(
        await devices.headers(url, panel, {
          'x-meowx-device-key': 'old',
          'mmwx-refresh': 'push',
        }),
        {'mmwx-refresh': 'push'},
      );
    }
    expect(await devices.headers(short, '', null), isNull);
    expect(
      await devices.headers(
        '$panel/api/user/device-subscribe?device_token=test',
        panel,
        {
          'X-MeowX-Device-Key': 'stale',
          'x-meowx-device-platform': 'other',
          'x-meowx-device-id': 'old',
        },
      ),
      isEmpty,
    );
    await expectLater(
      devices.headers(
        'http://panel.test/api/user/device-subscribe?device_token=test',
        panel,
        null,
      ),
      throwsA(isA<SubscriptionDeviceException>()),
    );
    await expectLater(
      devices.headers(short, panel, null),
      throwsA(isA<SubscriptionDeviceException>()),
    );
  });

  test('专属链接不混入账户令牌，末尾斜杠仍按专属地址处理', () async {
    const path = '/api/user/device-subscribe/';
    const item = RemoteSubscription(
      name: 'fixture',
      filename: '',
      subscriptionPath: path,
    );
    expect(item.downloadUrl(panel, subscriptionToken: 'fixture'), '$panel$path');
    final devices = SubscriptionDevices(
      (_) => throw StateError('unexpected lookup'),
      'linux',
    );
    expect(await devices.headers('$short#fragment', panel, null), isNull);
    const dedicated = '$panel$path?device_token=fixture';
    expect(await devices.headers(dedicated, panel, null), isNull);
    final client = SubscriptionHttp(
      userAgent: () => 'test',
      proxyFor: (_) => 'DIRECT',
    );
    for (final url in [
      '$dedicated&token=fixture',
      '$dedicated&Token=fixture',
      '$dedicated#fragment',
    ]) {
      await expectLater(
        devices.headers(url, panel, null),
        throwsA(isA<SubscriptionDeviceException>()),
      );
      await HttpOverrides.runZoned(
        () => expectLater(
          client.get(
            url,
            Options(),
            SubFetchRoute.direct,
            null,
            const Duration(seconds: 1),
            CancelToken(),
          ),
          throwsA(isA<SubscriptionDeviceException>()),
        ),
        createHttpClient: (_) => throw StateError('unexpected I/O'),
      );
    }
  });

  test('实际 TLS 取订阅，兼容旧主控和 UA 回退，不跟随跨站跳转，不对拒绝去头重试', () async {
    const root = 'test/meowx/fixtures/subfetch';
    final server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      SecurityContext()
        ..useCertificateChain('$root/cert.pem')
        ..usePrivateKey('$root/key.pem'),
    );
    addTearDown(() => server.close(force: true));
    final base = 'https://127.0.0.1:${server.port}';
    final seen = <String>[];
    final keys = <String?>[];
    server.listen((r) async {
      final ua = r.headers.value('user-agent');
      seen.add('${r.uri.path} $ua');
      keys.add(r.headers.value(deviceKeyHeader));
      if (r.uri.path == '/x/redirect') {
        r.response.statusCode = 302;
        r.response.headers.set(
          'location',
          'https://localhost:${server.port}/x/must-not-arrive',
        );
      } else if (r.uri.path == '/x/same') {
        r.response.statusCode = 307;
        r.response.headers.set('location', '/api/subscribe');
      } else if (r.uri.path.startsWith('/x/status')) {
        r.response.statusCode = int.parse(
          r.uri.path.substring('/x/status'.length),
        );
      } else if (r.uri.path == '/x/short' && ua != 'clash.meta') {
        r.response.write('xwan://sample@127.0.0.1:9#Example');
      } else {
        r.response.write('proxies: []');
      }
      await r.response.close();
    });
    final http = SubscriptionHttp(
      userAgent: () => 'first',
      proxyFor: (_) => 'DIRECT',
      acceptBadCertificates: true,
      bypassDirect: (_, _, _) => throw StateError('unsafe redirect handler'),
      context: SecurityContext(withTrustedRoots: false)
        ..setTrustedCertificates('$root/ca.pem'),
    );
    final devices = SubscriptionDevices((_) async => fixture(1), 'linux');
    Future<String> load(String path) async {
      final url = '$base/x/$path';
      final headers = await devices.headers(url, base, null);
      return fetchClashSubscription((ua) async {
        final response = await http.get(
          url,
          Options(
            responseType: ResponseType.plain,
            headers: {...?headers, 'User-Agent': ua ?? 'first'},
          ),
          SubFetchRoute.direct,
          null,
          const Duration(seconds: 5),
          CancelToken(),
        );
        expect(
          response.requestOptions.headers.keys.any(isDeviceHeader),
          isFalse,
        );
        return response.data as String;
      }, utf8.encode);
    }

    expect(await load('short'), 'proxies: []');
    expect(await load('same'), 'proxies: []');
    expect(seen, [
      '/x/short first',
      '/x/short clash.meta',
      '/x/same first',
      '/api/subscribe first',
    ]);
    for (final path in [
      'redirect',
      'status400',
      'status403',
      'status409',
      'status503',
    ]) {
      final count = seen.length;
      await expectLater(
        load(path),
        throwsA(
          isA<SubscriptionDeviceException>().having(
            (e) => e.toString(),
            'message',
            isNot(contains(fixture(1))),
          ),
        ),
      );
      expect(seen.length, count + 1);
    }
    expect(keys, everyElement(fixture(1)));
    final manual = '$base/api/user/device-subscribe?device_token=sample';
    final manualHeaders = await devices.headers(manual, base, null);
    final reply = await http.get(
      manual,
      Options(responseType: ResponseType.plain, headers: manualHeaders),
      SubFetchRoute.direct,
      null,
      const Duration(seconds: 5),
      CancelToken(),
    );
    expect(reply.data, 'proxies: []');
    expect(keys.last, isNull);
    expect(
      () => deviceRedirect(Uri.parse(manual), '/x/short'),
      throwsA(isA<SubscriptionDeviceException>()),
    );
    final strict = SubscriptionHttp(
      userAgent: () => 'first',
      proxyFor: (_) => 'DIRECT',
      acceptBadCertificates: true,
      context: SecurityContext(withTrustedRoots: false),
    );
    final numberOfRequests = seen.length;
    await expectLater(
      strict.get(
        manual,
        Options(responseType: ResponseType.plain),
        SubFetchRoute.direct,
        null,
        const Duration(seconds: 5),
        CancelToken(),
      ),
      throwsA(isA<DioException>()),
    );
    expect(seen.length, numberOfRequests);
  });
}
