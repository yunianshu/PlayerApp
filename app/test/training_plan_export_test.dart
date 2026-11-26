import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/pages/training_plan_share_page.dart';
import 'package:runtrail/services/marathon_training_service.dart';
import 'package:runtrail/services/training_plan_export.dart';

class _Paths extends PathProviderPlatform {
  final String path;
  _Paths(this.path);
  @override
  Future<String?> getTemporaryPath() async => path;
}

TrainingPlanExportData fixture(
  int count, {
  String note = '轻松训练，完整显示屏幕外的训练安排。',
}) {
  final start = DateTime(2026, 12, 20);
  return TrainingPlanExportData(
    name: '测试马拉松',
    raceDate: '2027-12-20',
    goal: '目标：健康完赛',
    createdAt: DateTime(2026, 12, 20),
    completed: {'2026-12-20'},
    tasks: List.generate(
      count,
      (i) => TrainingTask(
        start.add(Duration(days: i)).toIso8601String().substring(0, 10),
        i.isEven ? 'EASY' : 'REST',
        '训练日 ${i + 1}',
        i.isEven ? 5 : 0,
        '$note [${i + 1}]',
        easyPace: i.isEven ? 420 : null,
      ),
    ),
  );
}

Future<void> waitForPreview(WidgetTester tester) async {
  for (var i = 0; i < 300; i++) {
    if (find
        .byKey(const Key('training-export-preview'))
        .evaluate()
        .isNotEmpty) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  fail('The image preview was not generated');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final regular = FontLoader('Noto Sans SC')
      ..addFont(rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSansSC-Bold.ttf'));
    await regular.load();
  });
  late Directory temp;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('plan-export-test-');
    PathProviderPlatform.instance = _Paths(temp.path);
  });
  tearDown(() async {
    // Windows 上分享的长图可能仍被异步句柄短暂占用，硬删会抛 errno 32；
    // 清理失败不判定为用例失败，留给系统临时目录回收。
    if (await temp.exists()) {
      try {
        await temp.delete(recursive: true);
      } on FileSystemException {
        // ignore: best-effort cleanup
      }
    }
  });

  test(
    'snapshot sorts all dates and does not retain mutable completion state',
    () {
      final tasks = [...fixture(3).tasks.reversed];
      final completed = <String>{};
      final data = TrainingPlanExportData(
        name: '赛事',
        raceDate: '2026-12-20',
        goal: '完赛',
        createdAt: DateTime(2026, 12, 20),
        tasks: tasks,
        completed: completed,
      );
      tasks.clear();
      completed.add('2026-12-20');
      expect(data.tasks.length, 3);
      expect(data.tasks.first.date, '2026-12-20');
      expect(data.completed, isEmpty);
      expect(data.countdown, '今天比赛');
    },
  );

  for (final palette in [
    AppPalette.light,
    AppPalette.dark,
    AppPalette.editorial,
  ]) {
    testWidgets(
      'full PNG includes every date and both year/month boundaries (${palette.bg})',
      (tester) async {
        final data = fixture(28);
        final layout = TrainingPlanExportLayout(data, palette);
        addTearDown(layout.dispose);
        final text = layout.content.join('\n');
        for (final task in data.tasks) {
          expect(text, contains(task.date));
          expect(text, contains(task.title));
          expect(text, contains(task.notes));
        }
        expect(text, contains('2026 年 12 月'));
        expect(text, contains('2027 年 01 月'));
        expect(text, contains('手动标记完成'));
        expect(text, contains('暂无跑步记录'));
        expect(layout.imageCount, 1);
        final result = await tester.runAsync(
          () => layout.generate(temporaryRoot: temp),
        );
        expect(result!.previews, hasLength(layout.pageCount));
        final bytes = await tester.runAsync(
          () => result.images.single.readAsBytes(),
        );
        expect(bytes!.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
        final header = ByteData.sublistView(bytes);
        expect(header.getUint32(16), 900);
        expect(header.getUint32(20), layout.imageHeight(0));
        // Decode our incremental PNG, not only its header, proving CRC/zlib framing.
        final image = await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(bytes);
          try {
            return (await codec.getNextFrame()).image;
          } finally {
            codec.dispose();
          }
        });
        expect(image!.height, layout.imageHeight(0));
        image.dispose();
        final artifactDir = Platform.environment['TRAINING_EXPORT_PREVIEW_DIR'];
        if (artifactDir != null) {
          await tester.runAsync(() async {
            await Directory(artifactDir).create(recursive: true);
            final name = palette.isEditorial
                ? 'editorial'
                : palette.isDark
                ? 'dark'
                : 'light';
            await result.images.single.copy(
              '$artifactDir/training-plan-$name.png',
            );
            await result.previews.first.copy(
              '$artifactDir/training-plan-$name-first-page.png',
            );
            await result.previews.last.copy(
              '$artifactDir/training-plan-$name-last-page.png',
            );
          });
        }
        await tester.runAsync(result.dispose);
        expect(result.directory.existsSync(), isFalse);
      },
    );
  }

  testWidgets(
    '365 days exports only numbered PNGs with every preview pixel in order',
    (tester) async {
      final data = fixture(365);
      final layout = TrainingPlanExportLayout(data, AppPalette.editorial);
      addTearDown(layout.dispose);
      expect(layout.imageCount, greaterThan(1));
      final text = layout.content.join('\n');
      for (final task in data.tasks) {
        expect(text, contains(task.date));
        expect(text, contains(task.title));
        expect(text, contains(task.notes));
      }
      final result = await tester.runAsync(
        () => layout.generate(temporaryRoot: temp),
      );
      expect(result!.images, hasLength(layout.imageCount));
      expect(result.previews, hasLength(layout.pageCount));
      expect(
        result.directory.listSync().where((f) => f.path.endsWith('.pdf')),
        isEmpty,
      );
      var checkedPages = 0;
      await tester.runAsync(() async {
        for (var part = 0; part < result.images.length; part++) {
          final file = result.images[part];
          final number = (part + 1).toString().padLeft(2, '0');
          final count = result.images.length.toString().padLeft(2, '0');
          expect(file.path, endsWith('training-plan-$number-of-$count.png'));
          final bytes = await file.readAsBytes();
          expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
          final codec = await ui.instantiateImageCodec(bytes);
          final image = (await codec.getNextFrame()).image;
          codec.dispose();
          try {
            expect(image.width, TrainingPlanExportLayout.width);
            expect(image.height, layout.imageHeight(part));
            expect(
              image.height,
              lessThanOrEqualTo(TrainingPlanExportLayout.maxPngHeight),
            );
            final pixels = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final actual = Uint32List.sublistView(pixels!);
            const pagePixels =
                TrainingPlanExportLayout.width *
                TrainingPlanExportLayout.pageHeight;
            for (
              var localPage = 0;
              localPage < layout.imagePageCount(part);
              localPage++
            ) {
              final previewCodec = await ui.instantiateImageCodec(
                await result.previews[checkedPages].readAsBytes(),
              );
              final preview = (await previewCodec.getNextFrame()).image;
              previewCodec.dispose();
              try {
                final previewBytes = await preview.toByteData(
                  format: ui.ImageByteFormat.rawRgba,
                );
                final expected = Uint32List.sublistView(previewBytes!);
                final offset = localPage * pagePixels;
                var identical = true;
                for (var pixel = 0; pixel < expected.length; pixel++) {
                  if (actual[offset + pixel] != expected[pixel]) {
                    identical = false;
                    break;
                  }
                }
                expect(
                  identical,
                  isTrue,
                  reason:
                      'Missing or changed pixels on page ${checkedPages + 1}',
                );
              } finally {
                preview.dispose();
              }
              checkedPages++;
            }
          } finally {
            image.dispose();
          }
          final artifactDir =
              Platform.environment['TRAINING_EXPORT_PREVIEW_DIR'];
          if (artifactDir != null) {
            await Directory(artifactDir).create(recursive: true);
            await file.copy('$artifactDir/training-plan-365-days-$number.png');
          }
        }
      });
      expect(checkedPages, layout.pageCount);
      expect(
        layout.pageText(layout.pageCount - 1),
        contains(data.tasks.last.date),
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('optional notes never silently disappear and actual results use shared model', () {
    final data = fixture(2);
    final privateLayout = TrainingPlanExportLayout(
      data,
      AppPalette.editorial,
      includeNotes: false,
    );
    final fullLayout = TrainingPlanExportLayout(
      data,
      AppPalette.editorial,
      includeNotes: true,
    );
    addTearDown(privateLayout.dispose);
    addTearDown(fullLayout.dispose);
    expect(privateLayout.content.join('\n'), contains('训练说明未附带'));
    expect(
      privateLayout.content.join('\n'),
      isNot(contains(data.tasks.first.notes)),
    );
    expect(fullLayout.content.join('\n'), contains(data.tasks.first.notes));
    expect(
      fullLayout.content.join('\n'),
      contains(data.resultFor(data.tasks.first).summary),
    );
  });

  testWidgets(
    'export pixels are independent of portrait or landscape viewport',
    (tester) async {
      final layout = TrainingPlanExportLayout(fixture(2), AppPalette.light);
      addTearDown(layout.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.physicalSize = const Size(360, 800);
      final portrait = await tester.runAsync(
        () => layout.generate(temporaryRoot: temp),
      );
      tester.view.physicalSize = const Size(800, 360);
      final landscape = await tester.runAsync(
        () => layout.generate(temporaryRoot: temp),
      );
      final a = await tester.runAsync(
        () => portrait!.images.single.readAsBytes(),
      );
      final b = await tester.runAsync(
        () => landscape!.images.single.readAsBytes(),
      );
      expect(a, orderedEquals(b!));
    },
  );

  testWidgets('cancel after a tile removes partial files and never truncates', (
    tester,
  ) async {
    final layout = TrainingPlanExportLayout(fixture(28), AppPalette.light);
    addTearDown(layout.dispose);
    var cancel = false;
    await tester.runAsync(() async {
      await expectLater(
        layout.generate(
          temporaryRoot: temp,
          cancelled: () => cancel,
          onProgress: (completed, total) => cancel = true,
        ),
        throwsA(isA<TrainingExportCancelled>()),
      );
    });
    expect(temp.listSync(), isEmpty);
  });

  testWidgets('long Unicode notes/newlines are expanded without ellipsis', (
    tester,
  ) async {
    final note = List.filled(500, '训练🙂\n').join();
    final data = fixture(1, note: note);
    final layout = TrainingPlanExportLayout(data, AppPalette.dark);
    addTearDown(layout.dispose);
    expect(layout.content.join('\n'), contains(note.trimRight()));
    expect(layout.pageCount, greaterThan(2));
    expect(layout.content.last, contains('恢复情况'));
  });

  testWidgets(
    'preview requires explicit generation then explicit share; double tap is guarded',
    (tester) async {
      const channel = MethodChannel('dev.fluttercommunity.plus/share');
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return '';
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: TrainingPlanSharePage(
            data: fixture(2),
            palette: AppPalette.editorial,
          ),
        ),
      );
      expect(calls, isEmpty);
      expect(find.textContaining('PDF'), findsNothing);
      await tester.tap(find.text('生成完整长图'));
      await tester.tap(find.text('生成完整长图'));
      await tester.pump();
      for (
        var i = 0;
        i < 100 &&
            find.byKey(const Key('training-export-preview')).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        // Advance the widget zone's clock as well as real I/O. The exporter
        // yields through a zero-duration timer between bounded raster tiles.
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(calls, isEmpty);
      expect(find.byKey(const Key('training-export-preview')), findsOneWidget);
      await tester.tap(find.text('确认预览并分享长图'));
      await tester.tap(find.text('确认预览并分享长图'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
      expect(calls, hasLength(1));
      expect((calls.single.arguments as Map)['mimeTypes'], ['image/png']);
      final path =
          ((calls.single.arguments as Map)['paths'] as List).single as String;
      expect(File(path).existsSync(), isTrue);
      await tester.pumpWidget(const SizedBox());
      // File survives dismissal because native receivers may open it asynchronously.
      expect(File(path).existsSync(), isTrue);
    },
  );

  testWidgets(
    'multi-image share failure leaves numbered single-image fallback',
    (tester) async {
      const channel = MethodChannel('dev.fluttercommunity.plus/share');
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            final paths = (call.arguments as Map)['paths'] as List;
            if (paths.length > 1) {
              throw PlatformException(code: 'multiple_not_supported');
            }
            return '';
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final data = fixture(90);
      final layout = TrainingPlanExportLayout(
        data,
        AppPalette.light,
        includeNotes: false,
      );
      addTearDown(layout.dispose);
      expect(layout.imageCount, greaterThan(1));
      await tester.pumpWidget(
        MaterialApp(
          home: TrainingPlanSharePage(data: data, palette: AppPalette.light),
        ),
      );
      expect(find.textContaining('PDF'), findsNothing);
      expect(find.textContaining('按顺序生成'), findsOneWidget);
      await tester.tap(find.text('生成完整长图（${layout.imageCount} 张）'));
      await tester.pump();
      await waitForPreview(tester);
      expect(calls, isEmpty);
      final allLabel = '确认预览并分享全部 ${layout.imageCount} 张长图';
      await tester.tap(find.text(allLabel));
      await tester.pump();
      final allPaths = ((calls.single.arguments as Map)['paths'] as List)
          .cast<String>();
      expect(allPaths, hasLength(layout.imageCount));
      expect(
        (calls.single.arguments as Map)['mimeTypes'],
        List.filled(layout.imageCount, 'image/png'),
      );
      for (final path in allPaths) {
        expect(path, endsWith('.png'));
        expect(File(path).existsSync(), isTrue);
      }
      // A receiver that rejects multiple attachments still permits each numbered
      // image to be shared explicitly, including the final plan segment.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 750)),
      );
      await tester.pump();
      expect(find.textContaining('可在各张长图上方逐张分享'), findsOneWidget);
      await tester.dragUntilVisible(
        find.text('分享第 ${layout.imageCount} 张'),
        find.byKey(const Key('training-export-scroll')),
        const Offset(0, -1500),
        maxIteration: 60,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('分享第 ${layout.imageCount} 张'));
      await tester.pump();
      expect(calls, hasLength(2));
      expect((calls.last.arguments as Map)['paths'], [allPaths.last]);
      expect((calls.last.arguments as Map)['mimeTypes'], ['image/png']);
      await tester.pumpWidget(const SizedBox());
      expect(allPaths.every((path) => File(path).existsSync()), isTrue);
    },
  );

  testWidgets(
    'changing note settings removes stale preview and requires generation',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TrainingPlanSharePage(
            data: fixture(2),
            palette: AppPalette.light,
          ),
        ),
      );
      await tester.tap(find.text('生成完整长图'));
      await tester.pump();
      await waitForPreview(tester);
      expect(temp.listSync().whereType<Directory>(), hasLength(1));
      await tester.tap(find.byType(SwitchListTile));
      await tester.pump();
      // Both the existence check and the delete complete on the real filesystem.
      for (var i = 0; i < 50 && temp.listSync().isNotEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(find.byKey(const Key('training-export-preview')), findsNothing);
      expect(find.widgetWithText(FilledButton, '生成完整长图'), findsOneWidget);
      expect(find.text('确认预览并分享长图'), findsNothing);
      expect(temp.listSync(), isEmpty);
      await tester.tap(find.text('生成完整长图'));
      await tester.pump();
      await waitForPreview(tester);
      expect(temp.listSync().whereType<Directory>(), hasLength(1));
      await tester.pumpWidget(const SizedBox());
      for (var i = 0; i < 50 && temp.listSync().isNotEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(temp.listSync(), isEmpty);
    },
  );

  testWidgets(
    'cancelling after a complete image removes every partial export',
    (tester) async {
      final layout = TrainingPlanExportLayout(fixture(90), AppPalette.light);
      addTearDown(layout.dispose);
      var cancelled = false;
      await tester.runAsync(() async {
        await expectLater(
          layout.generate(
            temporaryRoot: temp,
            cancelled: () => cancelled,
            onProgress: (done, total) {
              if (done > TrainingPlanExportLayout.pagesPerImage) {
                cancelled = true;
              }
            },
          ),
          throwsA(isA<TrainingExportCancelled>()),
        );
      });
      expect(cancelled, isTrue);
      expect(temp.listSync(), isEmpty);
    },
  );

  testWidgets(
    'leaving during generation cleans partial images without sharing',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TrainingPlanSharePage(
            data: fixture(90),
            palette: AppPalette.dark,
          ),
        ),
      );
      await tester.tap(find.textContaining('生成完整长图'));
      await tester.pump();
      expect(find.text('取消生成'), findsOneWidget);
      expect(find.textContaining('正在生成内容'), findsOneWidget);
      expect(find.textContaining('正在生成图片'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      // Drain widget-zone futures and file I/O after the pending render exits.
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(temp.listSync(), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
