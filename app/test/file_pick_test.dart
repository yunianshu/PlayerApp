import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/services/file_pick.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('runtrail/filepicker');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'reads the picker’s private copy and releases it after import',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'runtrail-import-test-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final copy = await File('${dir.path}/import.tmp').writeAsString('<gpx/>');
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'pickJson');
        return copy.path;
      });
      expect(await FilePickService.readImportText(), '<gpx/>');
      expect(await copy.exists(), isFalse);
    },
  );

  test('cancelling the picker is distinct from a platform error', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    expect(await FilePickService.readImportText(), isNull);
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'pick_failed');
    });
    await expectLater(
      FilePickService.readImportText(),
      throwsA(isA<PlatformException>()),
    );
  });
}
