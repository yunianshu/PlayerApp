import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/prefs.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/pages/course_page.dart';
import 'package:runtrail/pages/courses_page.dart';
import 'package:runtrail/pages/summary_page.dart';
import 'package:runtrail/services/courses.dart';
import 'package:runtrail/services/tts_service.dart';
import 'package:runtrail/widgets/exercise_video.dart';

const _capture = Key('stretch-preview');
Widget _wrap(
  Widget child, {
  AppThemeMode mode = AppThemeMode.light,
  double scale = 1,
}) => MultiProvider(
  providers: [
    ChangeNotifierProvider(create: (_) => ThemeController()..mode = mode),
    ChangeNotifierProvider.value(value: LocaleController.instance),
  ],
  child: MaterialApp(
    theme: buildTheme(switch (mode) {
      AppThemeMode.dark => AppThemeStyle.dark,
      AppThemeMode.editorial => AppThemeStyle.editorial,
      _ => AppThemeStyle.light,
    }),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: RepaintBoundary(key: _capture, child: child),
  ),
);
const _page = CoursePage(course: stretchCourse, finishedTitle: '拉伸完成！');
int _remaining(WidgetTester tester) => int.parse(
  tester.widget<Text>(find.byKey(const Key('course-remaining'))).data!,
);
Future<void> _clean(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Prefs.instance.voiceEnabled = false;
    LocaleController.instance.pref = AppLanguage.zh;
    TtsService.resetForTest();
  });
  tearDown(() {
    LocaleController.instance.pref = AppLanguage.system;
    Prefs.instance.voiceEnabled = false;
    TtsService.resetForTest();
  });

  test(
    'eight unilateral steps identify the participant side, not mirrored media',
    () {
      expect(stretchCourse.steps.map((s) => s.side), [
        CourseSide.left,
        CourseSide.right,
        CourseSide.left,
        CourseSide.right,
        CourseSide.left,
        CourseSide.right,
        null,
        null,
        CourseSide.left,
        CourseSide.right,
      ]);
      expect(warmupCourse.steps.length, 6);
      expect(warmupCourse.total.inSeconds, 200);
      expect(warmupCourse.steps.every((s) => s.anim != null), isTrue);
    },
  );

  testWidgets(
    'all ten exact boundaries finish after 240 seconds without old media',
    (tester) async {
      await tester.pumpWidget(_wrap(_page));
      for (var i = 0; i < stretchCourse.steps.length; i++) {
        final step = stretchCourse.steps[i];
        expect(find.text(step.name), findsOneWidget);
        expect(_remaining(tester), step.seconds);
        expect(find.byType(ExerciseVideo), findsNothing);
        expect(find.byType(Image), findsNothing);
        expect(find.text('暂无匹配演示视频，请按文字指引练习'), findsOneWidget);
        await tester.pump(Duration(seconds: step.seconds - 1));
        expect(_remaining(tester), 1);
        expect(find.text(step.name), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('拉伸完成！'), findsOneWidget);
      expect(find.text('共10个动作 · 约4分钟'), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('拉伸完成！'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _clean(tester);
    },
  );

  testWidgets('pause freezes time and previous/next preserve pause and side', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_page));
    await tester.pump(const Duration(seconds: 7));
    expect(_remaining(tester), 13);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump(const Duration(seconds: 60));
    expect(_remaining(tester), 13);
    await tester.tap(find.byIcon(Icons.skip_next));
    await tester.pump();
    expect(find.text('右侧动作'), findsOneWidget);
    expect(_remaining(tester), 20);
    await tester.pump(const Duration(seconds: 10));
    expect(_remaining(tester), 20);
    await tester.tap(find.byIcon(Icons.skip_previous));
    await tester.pump();
    expect(find.text('左侧动作'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump(const Duration(seconds: 1));
    expect(_remaining(tester), 19);
    await _clean(tester);
  });

  testWidgets('quit confirmation freezes course; cancel restores prior state', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_page));
    await tester.pump(const Duration(seconds: 4));
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 1));
    expect(_remaining(tester), 16);
    await tester.tap(find.text('继续课程'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(_remaining(tester), 15);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续课程'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    expect(_remaining(tester), 15);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    await _clean(tester);
  });

  testWidgets('background pauses and requires explicit resume', (tester) async {
    await tester.pumpWidget(_wrap(_page));
    await tester.pump(const Duration(seconds: 3));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 40));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 3));
    expect(_remaining(tester), 17);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump(const Duration(seconds: 1));
    expect(_remaining(tester), 16);
    await _clean(tester);
  });

  testWidgets(
    'backgrounding while quit dialog is open does not resume on cancel',
    (tester) async {
      await tester.pumpWidget(_wrap(_page));
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 30));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.tap(find.text('继续课程'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      expect(_remaining(tester), 20);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      await _clean(tester);
    },
  );

  testWidgets(
    'system back confirms, quit returns false and cancels pending timers',
    (tester) async {
      bool? result;
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await Navigator.of(context)
                    .push(CoursePage.route(stretchCourse, '拉伸完成！'));
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('结束课程？'), findsOneWidget);
      await tester.tap(find.text('结束'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(find.byType(CoursePage), findsNothing);
      await tester.pump(const Duration(minutes: 5));
      expect(tester.takeException(), isNull);
      await _clean(tester);
    },
  );

  testWidgets('rapid next taps finish once without out-of-range index', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_page));
    for (var i = 0; i < 10; i++) {
      await tester.tap(find.byIcon(Icons.skip_next));
      await tester.pump();
    }
    expect(find.text('拉伸完成！'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _clean(tester);
  });

  testWidgets(
    'voice uses countdown on 20-second steps, no halfway side change',
    (tester) async {
      final speech = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('runtrail/tts'), (
            call,
          ) async {
            if (call.method == 'speak') {
              speech.add((call.arguments as Map)['text'] as String);
            }
            return call.method == 'stop' ? null : true;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('runtrail/tts'),
              null,
            ),
      );
      Prefs.instance.voiceEnabled = true;
      await tester.pumpWidget(_wrap(_page));
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(speech.where((s) => s == '还剩10秒'), hasLength(1));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(speech.where((s) => s == '还剩5秒'), hasLength(1));
      expect(speech.any((s) => s.contains('换边')), isFalse);
      final before = speech.where((s) => s.contains('俯身左腿后侧拉伸')).length;
      await tester.tap(find.byIcon(Icons.pause));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      expect(speech.where((s) => s.contains('俯身左腿后侧拉伸')).length, before + 1);
      await _clean(tester);
    },
  );

  testWidgets(
    'saved run prompt and completed stretch leave original record unchanged',
    (tester) async {
      final record = RunRecord(
        id: 27,
        sessionId: 'saved-run',
        start: DateTime(2026, 11, 4, 7),
        end: DateTime(2026, 11, 4, 7, 30),
        distanceM: 5000,
        durationS: 1800,
        calories: 300,
        notes: 'keep me',
      );
      final before = record.toMap();
      await tester.pumpWidget(
        _wrap(SummaryPage.fromTracker(record, const [], alreadySaved: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('10个动作，拉伸共4分钟'), findsOneWidget);
      await tester.tap(find.text('开始拉伸'));
      await tester.pumpAndSettle();
      for (final step in stretchCourse.steps) {
        await tester.pump(Duration(seconds: step.seconds));
      }
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(find.byType(SummaryPage), findsOneWidget);
      expect(find.text('已保存 ✓'), findsOneWidget);
      expect(record.toMap(), before);
      await _clean(tester);
    },
  );

  for (final mode in [
    AppThemeMode.light,
    AppThemeMode.dark,
    AppThemeMode.editorial,
  ]) {
    for (final language in [AppLanguage.zh, AppLanguage.en]) {
      testWidgets(
        'narrow large-text ${mode.name} ${language.name}: every step and controls stay reachable',
        (tester) async {
          tester.view.physicalSize = const Size(320, 600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          LocaleController.instance.pref = language;
          await tester.pumpWidget(_wrap(_page, mode: mode, scale: 1.8));
          for (var i = 0; i < 10; i++) {
            expect(tester.takeException(), isNull);
            expect(find.text(stretchCourse.steps[i].name.tr), findsOneWidget);
            await tester.ensureVisible(find.byIcon(Icons.skip_next));
            await tester.tap(find.byIcon(Icons.skip_next));
            await tester.pump();
          }
          expect(find.text('拉伸完成！'.tr), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _clean(tester);
        },
      );
    }
  }

  testWidgets('course list derives four minutes and optional visual evidence', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final output = Platform.environment['STRETCH_PREVIEW_DIR'];
    if (output != null) {
      await tester.runAsync(() async {
        final regular = await rootBundle.load(
          'assets/fonts/NotoSansSC-Regular.ttf',
        );
        for (final family in ['Ahem', 'Roboto', 'Noto Sans SC']) {
          await (FontLoader(family)..addFont(Future.value(regular))).load();
        }
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      });
    }
    await tester.pumpWidget(_wrap(const CoursesPage()));
    expect(find.textContaining('4'), findsWidgets);
    await tester.pumpWidget(_wrap(_page));
    await tester.pump();
    if (output != null) {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(_capture),
      );
      await tester.runAsync(() async {
        final picture = await boundary.toImage(pixelRatio: 1);
        final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
        await Directory(output).create(recursive: true);
        await File('$output/stretch-course.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        picture.dispose();
      });
    }
    expect(tester.takeException(), isNull);
    await _clean(tester);
  });
}
