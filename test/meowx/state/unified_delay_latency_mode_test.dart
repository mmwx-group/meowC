import 'package:bett_box/meowx/state/meow_settings.dart';
import 'package:bett_box/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// 高级设置里拨「统一延迟」要把「测速方式」一起改掉：启动时按测速方式对齐 unified-delay，
/// 只改开关的话重启后又被改回去（用户反馈：关掉统一延迟，重启后又自己打开 / 反之）。
void main() {
  test('关掉统一延迟：HTTPS 延迟换成真连接', () {
    expect(latencyModeForUnifiedDelay(LatencyMode.url, false), LatencyMode.urlFull);
  });
  test('打开统一延迟：真连接换成 HTTPS 延迟', () {
    expect(latencyModeForUnifiedDelay(LatencyMode.urlFull, true), LatencyMode.url);
  });
  test('已经一致时不用改', () {
    expect(latencyModeForUnifiedDelay(LatencyMode.url, true), isNull);
    expect(latencyModeForUnifiedDelay(LatencyMode.urlFull, false), isNull);
  });
  test('TCPing 不看统一延迟，保持不动', () {
    expect(latencyModeForUnifiedDelay(LatencyMode.tcping, true), isNull);
    expect(latencyModeForUnifiedDelay(LatencyMode.tcping, false), isNull);
  });
}
