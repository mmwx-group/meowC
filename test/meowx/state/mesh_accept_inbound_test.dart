import 'package:bett_box/meowx/state/mesh.dart';
import 'package:bett_box/meowx/state/meow_settings.dart';
import 'package:bett_box/meowx/state/status.dart';
import 'package:bett_box/models/meow.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Meow extends MeowSetting {
  _Meow(this.initial);
  final MeowSettings initial;

  @override
  MeowSettings build() => initial;

  @override
  void onUpdate(MeowSettings value) {}
}

ProviderContainer _container(MeowSettings meow) {
  final c = ProviderContainer(
    overrides: [
      isRunningProvider.overrideWithValue(false),
      meowSettingProvider.overrideWith(() => _Meow(meow)),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => meshRuntime.acceptInboundSupported = false);

  test('单测里（CI 在 Linux 上跑）缺省当成没有这个开关', () {
    expect(meshRuntime.acceptInboundSupported, isFalse);
  });

  test('拨了写进设置（喵窝关着也能先设好）；退出登录、别的喵窝设置变动都不清', () async {
    final c = _container(const MeowSettings(mesh: MeowMesh(hostname: 'pc')));
    final mesh = c.read(meshProvider.notifier);
    expect(c.read(meowSettingProvider).mesh.acceptInbound, isFalse);
    await mesh.setAcceptInbound(true);
    expect(c.read(meowSettingProvider).mesh.acceptInbound, isTrue);
    // 重复拨同一个值：不动
    await mesh.setAcceptInbound(true);
    expect(c.read(meowSettingProvider).mesh.acceptInbound, isTrue);
    mesh.accountLoggedOut();
    expect(c.read(meowSettingProvider).mesh.acceptInbound, isTrue);
    expect(await mesh.setCustomHostname('living-room'), isNull);
    expect(c.read(meowSettingProvider).mesh.acceptInbound, isTrue);
    await mesh.setAcceptInbound(false);
    expect(c.read(meowSettingProvider).mesh.acceptInbound, isFalse);
  });

  test('生成运行配置：桌面上开着就带 accept-inbound，安卓不带', () async {
    final c = _container(
      const MeowSettings(mesh: MeowMesh(controlUrl: 'https://ctl.example', hostname: 'pc')),
    );
    await c.read(meshProvider.notifier).setAcceptInbound(true);
    // 喵窝没开：不注入节点
    expect(meshRuntime.injection(c.read(meowSettingProvider)), isNull);
    final on = c.read(meowSettingProvider).copyWith.mesh(enabled: true);
    meshRuntime.acceptInboundSupported = true;
    expect(meshRuntime.injection(on)!.node()['accept-inbound'], isTrue);
    meshRuntime.acceptInboundSupported = false;
    expect(meshRuntime.injection(on)!.node().containsKey('accept-inbound'), isFalse);
  });
}
