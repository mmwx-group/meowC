import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/panel/client.dart';

/// 连不上主控时的原因（2026-12-18，Windows 用户登录只看到「无法连接主控：unknown」）
void main() {
  RequestOptions ro() => RequestOptions(path: 'https://panel.example.com/api/secure/cert');

  test('握手被掐：显示 HandshakeException 原文，不再只有 unknown', () {
    final e = DioException(
      requestOptions: ro(),
      error: const HandshakeException('Connection terminated during handshake'),
    );
    final text = PanelClient.connectErrorText(e, 'panel.example.com');
    expect(text, contains('HandshakeException'));
    expect(text, contains('Connection terminated during handshake'));
    expect(text, isNot('unknown'));
  });

  test('连不上：带上 SocketException 与系统错误', () {
    final e = DioException.connectionError(
      requestOptions: ro(),
      reason: 'Connection refused',
      error: const SocketException('Connection refused', osError: OSError('拒绝连接', 10061)),
    );
    final text = PanelClient.connectErrorText(e, 'panel.example.com');
    expect(text, contains('SocketException'));
    expect(text, contains('拒绝连接'));
  });

  test('原文里的完整地址换成主机名', () {
    final e = DioException(requestOptions: ro(), error: 'fail at https://panel.example.com/api/secure/rpc');
    final text = PanelClient.connectErrorText(e, 'panel.example.com');
    expect(text, isNot(contains('/api/secure')));
    expect(text, contains('panel.example.com'));
  });

  group('哪些失败换 DoH 地址重试', () {
    test('连不上 / 连接超时 / 握手失败：重试', () {
      expect(PanelClient.isConnectStage(DioException.connectionError(requestOptions: ro(), reason: 'x')), isTrue);
      expect(
        PanelClient.isConnectStage(DioException.connectionTimeout(requestOptions: ro(), timeout: Duration.zero)),
        isTrue,
      );
      expect(
        PanelClient.isConnectStage(
          DioException(requestOptions: ro(), error: const HandshakeException('Connection terminated during handshake')),
        ),
        isTrue,
      );
    });

    test('请求已经发出去之后的失败：不重试（RPC 里的一次性码不能发两遍）', () {
      expect(
        PanelClient.isConnectStage(DioException.receiveTimeout(requestOptions: ro(), timeout: Duration.zero)),
        isFalse,
      );
      expect(
        PanelClient.isConnectStage(DioException(requestOptions: ro(), error: const FormatException('x'))),
        isFalse,
      );
      expect(PanelClient.isConnectStage(DioException(requestOptions: ro(), error: const HttpException('x'))), isFalse);
      // 握手之后的 TLS 错误（Dart 在握手阶段只抛 HandshakeException）
      expect(PanelClient.isConnectStage(DioException(requestOptions: ro(), error: const TlsException('x'))), isFalse);
    });
  });
}
