import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/panel/client.dart';

/// 主控的加密 DNS 兜底（2026-12-18：安卓用户登录报「Connection reset by peer」，旧兜底只取第一个 A 记录、
/// 不和本机解析比，拿回同一个地址就等于原样再连一次）。
///
/// 主控地址用一个解析不出的域名，第一次（走系统解析）必然连接失败；加密 DNS 换成假的，
/// 指向本机一个只回 503 的 HTTP 服务：收到 503 = 连上了（拿到的是「无法获取主控证书」）。
void main() {
  late HttpServer server;
  var hits = 0;

  setUp(() async {
    hits = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) {
      hits++;
      req.response
        ..statusCode = 503
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'error': 'not ready'}))
        ..close();
    });
  });

  tearDown(() => server.close(force: true));

  PanelClient client({
    required List<InternetAddress> system,
    required List<InternetAddress> doh,
    List<String>? dohCalls,
  }) => PanelClient(
    'http://panel.invalid:${server.port}',
    cache: _NoCache(),
    systemLookup: (_) async => system,
    dohLookup: (host) async {
      dohCalls?.add(host);
      return doh;
    },
  );

  Future<String> failure(PanelClient c) async {
    try {
      await c.masterPub();
    } on PanelException catch (e) {
      return e.message;
    }
    fail('应该抛 PanelException');
  }

  test('加密 DNS 给的地址和本机解析一样：不再白连一次，报第一次的错', () async {
    final calls = <String>[];
    final c = client(system: [InternetAddress.loopbackIPv4], doh: [InternetAddress.loopbackIPv4], dohCalls: calls);
    final msg = await failure(c);
    expect(calls, ['panel.invalid']);
    expect(hits, 0);
    expect(msg, startsWith('无法连接主控'));
  });

  test('第一个新地址连不上就试下一个，连上后钉住，下一次请求直接走它', () async {
    final c = client(system: const [], doh: [InternetAddress.loopbackIPv6, InternetAddress.loopbackIPv4]);
    expect(await failure(c), contains('HTTP 503'));
    expect(hits, 1);
    expect(await failure(c), contains('HTTP 503'));
    expect(hits, 2);
  });

  test('TLS 握手被掐（真的 socket）：照样去查加密 DNS，报 HandshakeException 而不是 unknown', () async {
    // 收到 ClientHello 就断开
    final cut = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(cut.close);
    cut.listen((s) => s.listen((_) => s.destroy(), onError: (_) {}));
    final calls = <String>[];
    final c = PanelClient(
      'https://localhost:${cut.port}',
      cache: _NoCache(),
      systemLookup: (_) async => [InternetAddress.loopbackIPv4],
      dohLookup: (host) async {
        calls.add(host);
        return const [];
      },
    );
    final msg = await failure(c);
    expect(calls, ['localhost']);
    expect(msg, startsWith('无法连接主控：HandshakeException'));
  });

  test('加密 DNS 什么也没给：报第一次的错', () async {
    final c = client(system: const [], doh: const []);
    expect(await failure(c), startsWith('无法连接主控'));
    expect(hits, 0);
  });
}

class _NoCache implements CertCache {
  @override
  Future<void> clear(String host) async {}

  @override
  Future<Uint8List?> read(String host) async => null;

  @override
  Future<void> write(String host, Uint8List pub, int expireUnix) async {}
}
