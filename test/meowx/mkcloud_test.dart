import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:bett_box/meowx/state/mkcloud.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('accept only product ids or Mkcloud API links', () {
    expect(mkcloudId(' 12 '), '12');
    expect(mkcloudId('index.php?m=provincewhitelist&hosting_id=2'), '2');
    expect(
      mkcloudId(
        'https://www.mkcloud.net/index.php?m=provincewhitelist&hosting_id=93',
      ),
      '93',
    );
    for (final value in [
      '0',
      '-1',
      '123&x=2',
      'https://other.invalid/index.php?m=provincewhitelist&hosting_id=93',
    ]) {
      expect(mkcloudId(value), isNull);
    }
  });
  test('encrypted at rest, opt-in, manual retry and removal', () async {
    final store = MkcloudStore(getSecret: () async => List.filled(32, 3));
    final calls = <Map>[];
    final model = MkcloudReporter(
      store: store,
      send: (input) async {
        calls.add(jsonDecode(input) as Map);
        return '{"ok":true,"ip":"8.8.8.8","removed_ip":"1.1.1.1/32"}';
      },
    );
    addTearDown(model.dispose);
    model.start();
    await model.load();
    expect(await model.put('34', 'pwl_12345678'), isTrue);
    expect(calls, isEmpty);
    expect(
      (await SharedPreferences.getInstance()).getString(MkcloudStore.slot),
      isNot(contains('pwl_')),
    );
    expect((await store.read())?['products'], {'34': 'pwl_12345678'});
    await model.toggle(true);
    await Future<void>.delayed(Duration.zero);
    expect(calls.single['hosting_id'], '34');
    expect(model.results['34'], contains('1.1.1.1/32'));
    await model.report(checkOnly: true);
    expect(calls.last['skip_ip'], '8.8.8.8');
    await model.report();
    expect(calls.last.containsKey('skip_ip'), isFalse);
    await model.remove('34');
    expect(model.enabled, isFalse);
    expect(await store.read(), isNull);
  });

  test(
    'network change queued while reporting keeps IP deduplication',
    () async {
      final gate = Completer<String>();
      final calls = <Map>[];
      final model = MkcloudReporter(
        store: MkcloudStore(getSecret: () async => List.filled(32, 3)),
        send: (raw) async {
          calls.add(jsonDecode(raw) as Map);
          if (calls.length == 1) return gate.future;
          return '{"ok":true,"ip":"8.8.8.8","skipped":true}';
        },
      );
      addTearDown(model.dispose);
      model.start();
      await model.load();
      await model.put('34', 'pwl_12345678');
      await model.toggle(true);
      await model.report(checkOnly: true);
      await model.report(checkOnly: true);
      gate.complete('{"ok":true,"ip":"8.8.8.8"}');
      await Future<void>.delayed(Duration.zero);
      expect(calls, hasLength(2));
      expect(calls.last['skip_ip'], '8.8.8.8');
      await model.toggle(false);
      await model.report(checkOnly: true);
      expect(calls, hasLength(2));
    },
  );

  test('editing one product preserves other successful IPs', () async {
    final writes = <String>[];
    final calls = <String>[];
    final model = MkcloudReporter(
      store: MkcloudStore(getSecret: () async => List.filled(32, 3)),
      send: (raw) async {
        final payload = jsonDecode(raw) as Map;
        final id = payload['hosting_id'] as String;
        calls.add(id);
        final skip = payload['skip_ip'] == '8.8.8.8';
        if (!skip) writes.add(id);
        return jsonEncode({'ok': true, 'ip': '8.8.8.8', 'skipped': skip});
      },
    );
    addTearDown(model.dispose);
    model.start();
    await model.load();
    await model.put('1', 'pwl_exampleA');
    await model.put('2', 'pwl_exampleB');
    await model.toggle(true);
    await Future<void>.delayed(Duration.zero);
    expect(writes, ['1', '2']);
    calls.clear();
    writes.clear();
    await model.remove('2');
    await model.put('1', 'pwl_exampleA');
    await Future<void>.delayed(Duration.zero);
    expect(calls, isEmpty);
    expect(model.results.keys, ['1']);
    await model.put('2', 'pwl_exampleB');
    await Future<void>.delayed(Duration.zero);
    expect(writes, ['2']);
    writes.clear();
    await model.put('2', 'pwl_exampleC');
    await Future<void>.delayed(Duration.zero);
    expect(writes, ['2']);
    writes.clear();
    await model.report();
    expect(writes, ['1', '2']);
  });

  test('removal during a manual report keeps the remaining product', () async {
    final gate = Completer<void>();
    final writes = <String>[];
    final model = MkcloudReporter(
      store: MkcloudStore(getSecret: () async => List.filled(32, 3)),
      send: (raw) async {
        final id = (jsonDecode(raw) as Map)['hosting_id'] as String;
        writes.add(id);
        if (writes.length == 3) await gate.future;
        return '{"ok":true,"ip":"8.8.8.8"}';
      },
    );
    addTearDown(model.dispose);
    model.start();
    await model.load();
    await model.put('1', 'pwl_exampleA');
    await model.put('2', 'pwl_exampleB');
    await model.toggle(true);
    await Future<void>.delayed(Duration.zero);
    final pending = model.report();
    await model.remove('1');
    gate.complete();
    await pending;
    await Future<void>.delayed(Duration.zero);
    expect(model.results.keys, ['2']);
    expect(writes, ['1', '2', '1', '2']);
  });
}
