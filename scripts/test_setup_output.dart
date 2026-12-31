// Run with dart scripts/test_setup_output.dart after flutter pub get.
import 'dart:convert';
import 'dart:io';

import '../setup.dart' show Build;

Future<void> main(List<String> args) async {
  final script = Platform.script.toFilePath();
  final dart = Platform.resolvedExecutable;
  final message = utf8.encode('构建完成 ✓\n');
  if (args.contains('emit')) {
    stdout.add(message.take(1).toList());
    stderr.add(message.take(2).toList());
    await Future.wait([stdout.flush(), stderr.flush()]);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    stdout.add(message.sublist(1));
    stderr.add(message.sublist(2));
    return;
  }
  if (args.contains('forward')) {
    await Build.exec([dart, script, 'emit'], runInShell: false);
    return;
  }
  final result = await Process.run(dart, [script, 'forward']);
  final expected = utf8.decode(message);
  if (result.exitCode != 0 ||
      result.stdout != expected ||
      result.stderr != expected) {
    throw StateError('Unexpected output: ${result.stdout} / ${result.stderr}');
  }
}
