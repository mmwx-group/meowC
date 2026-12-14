import 'package:bett_box/meowx/state/ui_prefs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('切页动画缺省开；老版本存的偏好没有这一项时也是开', () {
    expect(const MeowUiPrefs().tabAnimation, isTrue);
    expect(MeowUiPrefs.fromJson({'motionLevel': 'lively'}).tabAnimation, isTrue);
  });

  test('关掉切页动画后存取一致', () {
    final off = const MeowUiPrefs().copyWith(tabAnimation: false);
    expect(off.tabAnimation, isFalse);
    expect(off, isNot(const MeowUiPrefs()));
    final back = MeowUiPrefs.fromJson(off.toJson());
    expect(back.tabAnimation, isFalse);
    expect(back, off);
  });
}
