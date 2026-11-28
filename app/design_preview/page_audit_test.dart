// Render the production widgets with an isolated database and local sample data.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/launcher_icon_controller.dart';
import 'package:runtrail/core/prefs.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/data/database.dart';
import 'package:runtrail/main.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/pages/ai_coach_settings_page.dart';
import 'package:runtrail/pages/ai_plan_adjustment_page.dart';
import 'package:runtrail/pages/ai_plan_adjustment_request_page.dart';
import 'package:runtrail/pages/ai_plan_creation_page.dart';
import 'package:runtrail/pages/body_weight_page.dart';
import 'package:runtrail/pages/countdown_page.dart';
import 'package:runtrail/pages/course_page.dart';
import 'package:runtrail/pages/detail_page.dart';
import 'package:runtrail/pages/history_page.dart';
import 'package:runtrail/pages/manual_entry_page.dart';
import 'package:runtrail/pages/marathon_training_page.dart';
import 'package:runtrail/pages/running_page.dart';
import 'package:runtrail/pages/summary_page.dart';
import 'package:runtrail/pages/training_plan_share_page.dart';
import 'package:runtrail/pages/training_schedule_page.dart';
import 'package:runtrail/services/ai_coach_settings.dart';
import 'package:runtrail/services/badges.dart';
import 'package:runtrail/services/courses.dart';
import 'package:runtrail/services/run_tracker.dart';
import 'package:runtrail/services/training_run_results.dart';
import 'package:runtrail/services/marathon_training_service.dart';

import '../test/ai_plan_adjustment_page_test.dart' show original, proposal;
import '../test/training_plan_export_test.dart' show fixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late RunRecord record;
  late Directory dbFolder;
  // 设计对照日 2026-11-27 的内置厦门课表，供训练安排页截图使用。
  final referenceDay = DateTime(2026, 11, 27);
  List<TrainingTask> planTasks = const [];
  final output = Directory(
    Platform.environment['RUNTRAIL_CAPTURE_DIR'] ?? 'build/page-audit',
  );
  final points = <RunPoint>[];
  final mode = AppThemeMode.values.byName(
    Platform.environment['RUNTRAIL_AUDIT_THEME'] ?? 'light',
  );
  final width = double.parse(
    Platform.environment['RUNTRAIL_AUDIT_WIDTH'] ?? '390',
  );
  final scale = double.parse(
    Platform.environment['RUNTRAIL_AUDIT_SCALE'] ?? '1',
  );
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dbFolder = await Directory.systemTemp.createTemp('runtrail-page-audit-');
    await databaseFactory.setDatabasesPath(dbFolder.path);
    final start = DateTime.now().subtract(const Duration(hours: 2));
    final sample = RunRecord(
      start: start,
      end: start.add(const Duration(minutes: 32)),
      distanceM: 5100,
      durationS: 1920,
      calories: 287,
      title: '河畔晨跑',
    );
    for (var i = 0; i < 10; i++) {
      points.add(
        RunPoint(
          lat: 31.2 + i * .002,
          lng: 121.4 + (i % 5) * .003,
          altitude: 16 + i.toDouble(),
          time: start.add(Duration(minutes: 3 * i)),
        ),
      );
    }
    final id = await RunDatabase.instance.insertRun(sample, points);
    record = sample.copyWith(id: id);
    for (final name in ['Roboto', 'Noto Sans SC', 'Ahem']) {
      await (FontLoader(name)
            ..addFont(rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf'))
            ..addFont(rootBundle.load('assets/fonts/NotoSansSC-Bold.ttf')))
          .load();
    }
    for (final family in {
      'Playfair Display': ['PlayfairDisplay-Regular', 'PlayfairDisplay-Bold'],
      'Barlow Condensed': [
        'BarlowCondensed-Bold',
        'BarlowCondensed-BoldItalic',
      ],
      'Inter': ['Inter-SemiBold'],
      'Training Journal Kai': ['TrainingJournalKai-Regular'],
    }.entries) {
      final loader = FontLoader(family.key);
      for (final file in family.value) {
        loader.addFont(rootBundle.load('assets/fonts/$file.ttf'));
      }
      await loader.load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await output.create(recursive: true);
    final plan = jsonDecode(
      await rootBundle.loadString('assets/training/xiamen_marathon_2027.json'),
    ) as Map<String, dynamic>;
    planTasks = [
      for (final task in plan['tasks'] as List)
        TrainingTask.fromJson(task as Map<String, dynamic>),
    ];
  });
  tearDownAll(() async {
    await RunDatabase.instance.close();
    await dbFolder.delete(recursive: true);
  });

  final cases = <String, Widget Function()>{
    'home': () => const HomeShell(),
    'courses': () => const HomeShell(),
    'stats': () => const HomeShell(),
    'profile': () => const HomeShell(),
    'theme-picker': () => const HomeShell(),
    'history': () => const HistoryPage(),
    'manual': () => const ManualEntryPage(),
    'detail': () => DetailPage(record: record),
    'summary': () =>
        SummaryPage.fromTracker(record, points, alreadySaved: true),
    'countdown': () => CountdownPage(onComplete: () {}),
    'running': () => const RunningPage(),
    'course': () =>
        const CoursePage(course: stretchCourse, finishedTitle: '拉伸完成！'),
    'weight': () => const BodyWeightPage(),
    'marathon': () => MarathonTrainingPage(now: referenceDay),
    'ai-settings': () => const AiCoachSettingsPage(),
    'ai-create': () => const AiPlanCreationPage(),
    'ai-request': () => AiPlanAdjustmentRequestPage(
      plan: proposal().plan,
      now: DateTime(2026, 10, 23),
      completed: const {},
      runSummary: TrainingRunSummary([], DateTime(2026, 10, 23)),
      config: const AiCoachConfig(
        endpoint: 'https://example.com/v1/chat/completions',
        model: 'demo',
      ),
    ),
    'ai-review': () =>
        AiPlanAdjustmentPage(draft: proposal(), before: original()),
    'schedule': () => TrainingSchedulePage(
      planName: '2027厦门马拉松',
      tasks: planTasks,
      today: referenceDay,
    ),
    'plan-share': () => TrainingPlanSharePage(
      data: fixture(14),
      palette: AppPalette.of(AppThemeStyle.values.byName(mode.name)),
    ),
  };
  for (final entry in cases.entries) {
    testWidgets('render ${entry.key}', (tester) async {
      // This review harness runs under flutter_test outside the default test directory.
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({
        'voice_announce_enabled': false,
        'unlocked_badges': [for (final badge in badgeDefs) badge.id],
      });
      await Prefs.instance.load();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final theme = ThemeController()..mode = mode;
      final themeData = buildTheme(theme.effectiveStyle);
      final isTab = const {
        'home',
        'courses',
        'stats',
        'profile',
        'theme-picker',
      }.contains(entry.key);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeController>(create: (_) => theme),
            ChangeNotifierProvider.value(value: LocaleController.instance),
            ChangeNotifierProvider(
              create: (_) => LauncherIconController(theme)..load(),
            ),
            ChangeNotifierProvider(create: (_) => RunTracker()),
          ],
          child: MaterialApp(
            theme: themeData.copyWith(
              textTheme: themeData.textTheme.apply(fontFamily: 'Noto Sans SC'),
              // 使用系统字体的主题在这里没有系统字体，标题样式同样换成随包字体。
              appBarTheme: themeData.appBarTheme.copyWith(
                titleTextStyle: themeData.appBarTheme.titleTextStyle!.merge(
                  const TextStyle(fontFamily: 'Noto Sans SC'),
                ),
              ),
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: RepaintBoundary(
                key: const Key('audit-capture'),
                child: child,
              ),
            ),
            home: isTab
                ? entry.value()
                : Builder(
                    builder: (context) => Scaffold(
                      body: TextButton(
                        key: const Key('open-audit-route'),
                        child: const Text('Open'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => entry.value()),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      );
      if (!isTab) {
        await tester.tap(find.byKey(const Key('open-audit-route')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }
      final tab = {
        'courses': '课程',
        'stats': '统计',
        'profile': '我的',
        'theme-picker': '我的',
      }[entry.key];
      if (tab != null) {
        await tester.tap(find.text(tab).last);
        await tester.pump();
      }
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 70));
      }
      // 训练计划页要先读完课表与跑步记录；等到加载指示消失再截图。
      for (
        var i = 0;
        i < 40 &&
            (entry.key == 'marathon' || entry.key == 'home') &&
            find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 120));
      }
      if (entry.key == 'theme-picker') {
        await tester.ensureVisible(find.byTooltip('外观主题'));
        await tester.tap(find.byTooltip('外观主题'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }
      if (entry.key == 'summary' && find.text('暂不').evaluate().isNotEmpty) {
        await tester.tap(find.text('暂不'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(tester.takeException(), isNull);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('audit-capture')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('${output.path}/${entry.key}.png')
            .writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });
  }
}
