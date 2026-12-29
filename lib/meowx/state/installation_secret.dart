import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:win32/win32.dart' as win;

import '../config/subscription_device.dart';

final subscriptionDevices = SubscriptionDevices(
  (origin) => _readOrCreate(origin, subscription: true),
  Platform.operatingSystem,
);

Uint8List _randomBytes(int length) {
  final rng = Random.secure();
  return Uint8List.fromList(List.generate(length, (_) => rng.nextInt(256)));
}

String _encode(List<int> value) => base64Url.encode(value).replaceAll('=', '');

Future<String> _readOrCreate(String origin, {bool subscription = false}) async {
  if (Platform.isAndroid) {
    final value = await const MethodChannel('app').invokeMethod<String>(
      subscription ? 'subscriptionDeviceKey' : 'mkcloudStorageKey',
      origin,
    );
    if (value == null) throw const FormatException();
    return value;
  }
  final root = await getApplicationSupportDirectory();
  final dir = await Directory(
    p.join(
      root.path,
      subscription ? 'legacy-device-identities' : 'mkcloud-identities',
    ),
  ).create(recursive: true);
  final id = sha256.convert(utf8.encode(origin)).toString();
  final lock = await File(
    p.join(dir.path, '$id.lock'),
  ).open(mode: FileMode.append);
  try {
    await lock.lock(FileLock.blockingExclusive);
    if (Platform.isWindows) {
      final blob = File(p.join(dir.path, '$id.protected'));
      if (!await blob.exists()) {
        final tmp = File('${blob.path}.new');
        await tmp.writeAsBytes(
          _dpapi(_randomBytes(32), protect: true),
          flush: true,
        );
        await tmp.rename(blob.path);
      }
      return _encode(_dpapi(await blob.readAsBytes(), protect: false));
    }
    if (!Platform.isLinux) throw UnsupportedError('platform');
    // 文件里只有随机索引。密钥只进 Secret Service，不作命令行参数。
    final ref = File(p.join(dir.path, '$id.ref'));
    final first = !await ref.exists();
    final label = first ? _encode(_randomBytes(16)) : await ref.readAsString();
    if (!RegExp(r'^[a-zA-Z0-9_-]{22}$').hasMatch(label)) {
      throw const FormatException();
    }
    const tool = '/usr/bin/secret-tool';
    final attrs = [
      'application',
      'meowx',
      subscription ? 'legacy-subscription-device' : 'mkcloud-storage',
      label,
    ];
    if (first) {
      final process = await Process.start(tool, [
        'store',
        '--label=MeowX',
        ...attrs,
      ]);
      final output = Future.wait([
        process.stdout.drain<void>(),
        process.stderr.drain<void>(),
      ]);
      process.stdin.write(_encode(_randomBytes(32)));
      await process.stdin.close();
      await output;
      if (await process.exitCode != 0) throw const FormatException();
      final tmp = File('${ref.path}.new');
      await tmp.writeAsString(label, flush: true);
      await tmp.rename(ref.path);
    }
    final lookup = await Process.run(tool, ['lookup', ...attrs]);
    if (lookup.exitCode != 0) throw const FormatException();
    return (lookup.stdout as String).trim();
  } finally {
    await lock.close();
  }
}

// 当前 Windows 用户的 DPAPI，不弹出交互提示，磁盘只留受保护的二进制。
Uint8List _dpapi(Uint8List bytes, {required bool protect}) {
  const forbidUi = 0x1; // CRYPTPROTECT_UI_FORBIDDEN
  final input = calloc<win.CRYPT_INTEGER_BLOB>();
  final output = calloc<win.CRYPT_INTEGER_BLOB>();
  final buffer = calloc<Uint8>(bytes.length);
  try {
    buffer.asTypedList(bytes.length).setAll(0, bytes);
    input.ref
      ..cbData = bytes.length
      ..pbData = buffer;
    final ok = protect
        ? win.CryptProtectData(
            input,
            nullptr,
            nullptr,
            nullptr,
            nullptr,
            forbidUi,
            output,
          )
        : win.CryptUnprotectData(
            input,
            nullptr,
            nullptr,
            nullptr,
            nullptr,
            forbidUi,
            output,
          );
    if (ok == 0 || output.ref.cbData == 0) throw const FormatException();
    return Uint8List.fromList(output.ref.pbData.asTypedList(output.ref.cbData));
  } finally {
    buffer.asTypedList(bytes.length).fillRange(0, bytes.length, 0);
    calloc.free(buffer);
    calloc.free(input);
    if (output.ref.pbData != nullptr) {
      output.ref.pbData
          .asTypedList(output.ref.cbData)
          .fillRange(0, output.ref.cbData, 0);
      win.LocalFree(output.ref.pbData);
    }
    calloc.free(output);
  }
}

// 用独立的本地命名空间，含路径，和所有订阅 origin 隔离。密钥仅保存在系统安全存储中。
Future<Uint8List> mkcloudStorageKey() async {
  final value = await _readOrCreate('https://local.invalid/meowx/mkcloud/v1');
  return base64Url.decode(base64Url.normalize(value));
}
