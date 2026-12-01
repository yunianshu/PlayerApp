// Reads the installed debug or profile app's Flutter.Frame stream through ADB.
// Usage: dart android_frames.dart <adb> <AVD serial> <output.json>
import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  if (args.length != 3) {
    throw ArgumentError('Expected adb, AVD serial, and output.json.');
  }
  Future<String> adb(List<String> command) async {
    final result = await Process.run(args[0], ['-s', args[1], ...command]);
    if (result.exitCode != 0) throw StateError('ADB command failed.');
    return (result.stdout as String).trim();
  }

  const package = 'com.runtrail.runtrail';
  if (await adb(['shell', 'getprop', 'ro.kernel.qemu']) != '1' ||
      !(await adb(['shell', 'wm', 'size'])).contains('780x1688')) {
    throw StateError('Use the dedicated emulator configured by android_sample.py.');
  }
  final pid = await adb(['shell', 'pidof', package]);
  if (pid.isEmpty) throw StateError('Open the test app before sampling.');
  final log = await adb(['logcat', '-d', '--pid', pid, '-s', 'flutter:I']);
  final match = RegExp(r'VM service is listening on (http://[^\s]+)')
      .allMatches(log).lastOrNull;
  if (match == null) throw StateError('No Dart VM service in the installed build.');
  final service = Uri.parse(match[1]!);
  final port = await adb(['forward', 'tcp:0', 'tcp:${service.port}']);
  try {
    final uri = service.replace(
      scheme: 'ws', host: '127.0.0.1', port: int.parse(port),
      pathSegments: [...service.pathSegments.where((segment) => segment.isNotEmpty), 'ws'],
    );
    final ws = await WebSocket.connect(uri.toString());
    final ready = Completer<void>();
    final frames = <Map<String, dynamic>>[];
    ws.listen((message) {
      final event = jsonDecode(message as String) as Map<String, dynamic>;
      if (event['id'] == 1) {
        if (event.containsKey('error')) {
          ready.completeError(StateError('Could not subscribe to the extension stream.'));
        } else {
          ready.complete();
        }
      }
      final extension = event['params']?['event'];
      if (extension?['extensionKind'] == 'Flutter.Frame') {
        frames.add(Map<String, dynamic>.from(extension['extensionData'] as Map));
      }
    });
    try {
      ws.add(jsonEncode({'jsonrpc':'2.0', 'id':1, 'method':'streamListen',
        'params':{'streamId':'Extension'}}));
      await ready.future.timeout(const Duration(seconds: 8));
      // Same four tab transitions twice at the fixed test viewport. Every
      // coordinate falls inside a primary tab, clear of the start-run control.
      for (final x in [245, 536, 688, 92, 245, 536, 688, 92]) {
        await adb(['shell', 'input', 'tap', '$x', '1530']);
        await Future<void>.delayed(const Duration(milliseconds: 650));
      }
      await Future<void>.delayed(const Duration(seconds: 2));
      if (frames.isEmpty) throw StateError('The engine returned no Flutter frames.');
      final out = File(args[2]);
      await out.parent.create(recursive: true);
      await out.writeAsString('${const JsonEncoder.withIndent('  ').convert(frames)}\n');
      stdout.writeln('Recorded ${frames.length} Flutter frames.');
    } finally {
      await ws.close();
    }
  } finally {
    await adb(['forward', '--remove', 'tcp:$port']);
  }
}
