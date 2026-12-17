import 'package:bett_box/meowx/config/mesh_config.dart';
import 'package:bett_box/meowx/state/tun_routes.dart';
import 'package:bett_box/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('认得两族与单个地址，去重；写错的、排除全部的跳过', () {
    expect(
      profileRouteExcludes({
        'route-exclude-address': ['10.1.2.3/8', '10.0.0.0/8', '203.0.113.9', 'fd00::/8', 'nonsense', '0.0.0.0/0', '::/0', null],
      }),
      ['10.0.0.0/8', '203.0.113.9/32', 'fd00::/8'],
    );
    expect(profileRouteExcludes({'route-exclude-address': '10.0.0.0/8'}), ['10.0.0.0/8']);
    expect(profileRouteExcludes({'stack': 'mixed'}), isEmpty);
    expect(profileRouteExcludes(null), isEmpty);
  });

  test('桌面：并进「绕过私有网络」那份，不盖掉、不重复', () {
    const tun = Tun(routeExcludeAddress: ['192.168.0.0/16', '10.0.0.0/8']);
    expect(withRouteExcludes(tun, const ['203.0.113.0/24', '10.0.0.0/8']).routeExcludeAddress,
        ['192.168.0.0/16', '10.0.0.0/8', '203.0.113.0/24']);
    expect(withRouteExcludes(tun, const []), tun);
    expect(withRouteExcludes(const Tun(), const ['203.0.113.0/24']).routeExcludeAddress, ['203.0.113.0/24']);
  });

  test('安卓从要进隧道的网段里减掉：空 = 全部，公网那份里没重叠的原样', () {
    expect(subtractRoutes(const [], const []), isEmpty);
    expect(subtractRoutes(const ['1.0.0.0/8', '2000::/3'], const ['10.0.0.0/8']), ['1.0.0.0/8', '2000::/3']);
    expect(subtractRoutes(const ['8.0.0.0/7'], const ['9.0.0.0/8']), ['8.0.0.0/8']);
    final all = subtractRoutes(const [], const ['192.168.0.0/16', 'fc00::/7']);
    expect(all, contains('0.0.0.0/1'));
    expect(all.map(Ipv4Cidr.parse).nonNulls.any((c) => c.contains(parseIpv4('192.168.1.1')!)), isFalse);
    expect(all.map(Ipv4Cidr.parse).nonNulls.any((c) => c.contains(parseIpv4('192.169.0.1')!)), isTrue);
    expect(all.where((r) => r.contains(':')).length, 7);
    expect(all, isNot(contains('::/0')));
  });

  test('换了配置，运行中的 TUN 参数跟着变', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    addTearDown(() => captureRouteExcludes(const []));
    expect(container.read(routeExcludesProvider), isEmpty);
    captureRouteExcludes(const ['203.0.113.0/24']);
    expect(container.read(routeExcludesProvider), ['203.0.113.0/24']);
    captureRouteExcludes(const []);
    expect(container.read(routeExcludesProvider), isEmpty);
  });
}
