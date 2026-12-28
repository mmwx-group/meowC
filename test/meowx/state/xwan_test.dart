import 'dart:convert';
import 'dart:ui';

import 'package:bett_box/meowx/config/subscription_headers.dart';
import 'package:bett_box/meowx/state/speed_test.dart';
import 'package:bett_box/meowx/state/status.dart';
import 'package:bett_box/meowx/theme/badges.dart';
import 'package:bett_box/meowx/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('xwan 的分享链接与 Clash 配置走各自的导入路径', () async {
    final link = utf8.encode('xwan://example.invalid:443');
    final yaml = utf8.encode('proxies:\n  - {name: local, type: xwan}\n');
    for (final response in [link, utf8.encode(base64.encode(link))]) {
      final requests = <String?>[];
      final result = await fetchClashSubscription<List<int>>((ua) async {
        requests.add(ua);
        return ua == null ? response : yaml;
      }, (bytes) => bytes);
      expect(requests, [null, clashCompatUa]);
      expect(result, yaml);
    }
    expect(isShareLinkSubscription(yaml), isFalse);
  });

  test('xwan 配置的副标题、颜色、测速显示名', () {
    final container = ProviderContainer(overrides: [
      currentRawConfigProvider.overrideWith((ref) => {
        'proxies': [
          {'name': 'local', 'type': 'xwan'},
        ],
      }),
    ]);
    addTearDown(container.dispose);
    final meta = container.read(proxyMetaProvider)['local']!;
    expect(meta.securitySubtitle, 'tls');
    for (final theme in [MeowTokens.light, MeowTokens.dark]) {
      final style = protoStyle(meta.type, theme);
      expect(style.label, 'xwan');
      expect(style.color, const Color(0xFF10B981));
    }
    expect(speedTestProtocolTitle('Xwan'), 'xwan');
  });
}
