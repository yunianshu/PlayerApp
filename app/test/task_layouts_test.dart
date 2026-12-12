import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/pages/theme_layouts/task_layouts.dart';
import 'package:runtrail/pages/theme_layouts/theme_layout_data.dart';
import 'package:runtrail/services/courses.dart';
import 'package:runtrail/services/marathon_training_service.dart';

import 'theme_catalog_workflows_test.dart'
    show openThemePage, tapVisible, loadCatalogFonts;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadCatalogFonts);
  setUp(() => LocaleController.instance.pref = AppLanguage.en);
  tearDown(() => LocaleController.instance.pref = AppLanguage.system);

  final date = DateTime(2026, 11, 29);
  final run = RunRecord(
    start: date.add(const Duration(hours: 8)),
    end: date.add(const Duration(hours: 8, minutes: 25)),
    distanceM: 4000,
    durationS: 1500,
    calories: 0,
    title: 'My real run',
  );
  const task = TrainingTask(
    '2026-11-29',
    'LONG',
    'Trail session',
    13,
    'Run this easy.',
    easyPace: 410,
    slowPace: 430,
  );

  Future<void> show(
    WidgetTester t,
    AppThemeStyle style,
    ThemeLayoutData data, {
    void Function(AssistCourse)? start,
    void Function(RunRecord)? record,
    VoidCallback? manual,
    VoidCallback? history,
    ValueNotifier<ThemeLayoutData>? live,
    Size viewport = const Size(320, 640),
    double scale = 2,
  }) async {
    final actions = ThemeLayoutActions(
      openRecord: record ?? (_) {},
      openCourse: start ?? (_) {},
      openHistory: history ?? () {},
      openManual: manual ?? () {},
      openStats: () {},
      openTraining: () {},
      openCourses: () {},
      editGoal: () {},
    );
    Widget body(ThemeLayoutData snapshot) =>
        TaskLayouts(style: style, data: snapshot, actions: actions);
    await openThemePage(
      t,
      style,
      Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: live == null
              ? body(data)
              : ValueListenableBuilder<ThemeLayoutData>(
                  valueListenable: live,
                  builder: (context, value, child) => body(value),
                ),
        ),
      ),
      viewport: viewport,
      textScale: scale,
    );
  }

  testWidgets(
    'harbor switches actual photo strips, compares both courses, and opens the recent record',
    (t) async {
      AssistCourse? selection;
      RunRecord? opened;
      await show(
        t,
        AppThemeStyle.harbor,
        ThemeLayoutData(today: date, runs: [run], goalKm: 20, todayTask: task),
        start: (course) => selection = course,
        record: (r) => opened = r,
      );
      expect(find.text('Pre-run warm-up'), findsOneWidget);
      await tapVisible(t, find.byKey(const ValueKey('harbor-after')));
      expect(find.text('10 moves · 04:00'), findsOneWidget);
      await tapVisible(t, find.text('Start course'));
      expect(selection, same(stretchCourse));
      await tapVisible(t, find.text('Compare courses'));
      await t.pumpAndSettle();
      expect(find.text('10 moves · 04:00'), findsOneWidget);
      expect(find.text('6 moves · 03:20'), findsOneWidget);
      await tapVisible(t, find.text('Start course').last);
      expect(selection, same(warmupCourse));
      await t.pageBack();
      await t.pumpAndSettle();
      await tapVisible(t, find.text('Latest run this week'));
      expect(opened, same(run));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('harbor regular size keeps the selector beside its image panel', (
    t,
  ) async {
    await show(
      t,
      AppThemeStyle.harbor,
      ThemeLayoutData(today: date, runs: [], goalKm: 20),
      viewport: const Size(390, 800),
      scale: 1,
    );
    final mode = t.getRect(find.byKey(const ValueKey('harbor-after')));
    final images = find.byType(Image);
    expect(images, findsNWidgets(3));
    expect(mode.left, greaterThan(t.getRect(images.last).right));
    expect(find.text('No workout scheduled today'), findsOneWidget);
    expect(find.text('No records'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('amber sums the real steps and starts either course', (t) async {
    AssistCourse? selection;
    await show(
      t,
      AppThemeStyle.stopwatch,
      ThemeLayoutData(today: date, runs: [], goalKm: 20),
      start: (c) => selection = c,
    );
    expect(find.text('03:20'), findsOneWidget);
    await tapVisible(t, find.text('Start course'));
    expect(selection, same(warmupCourse));
    await tapVisible(t, find.text('View interval times'));
    await t.pumpAndSettle();
    expect(find.text('00:00 – 00:30'), findsOneWidget);
    expect(find.text('02:40 – 03:20'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await tapVisible(t, find.text(stretchCourse.title.tr));
    await t.pumpAndSettle();
    expect(find.text('03:30 – 04:00'), findsOneWidget);
    await tapVisible(t, find.text('Start course'));
    expect(selection, same(stretchCourse));
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'plum shows the selected active day and updates the open journal after a run is saved',
    (t) async {
      final data = ThemeLayoutData(
        today: date,
        runs: [],
        goalKm: 20,
        todayTask: task,
      );
      final live = ValueNotifier(data);
      addTearDown(live.dispose);
      RunRecord? opened;
      await show(
        t,
        AppThemeStyle.plum,
        data,
        live: live,
        record: (r) => opened = r,
      );
      await tapVisible(t, find.text('Open today’s journal'));
      await t.pumpAndSettle();
      expect(find.text('Planned distance: 13 km'), findsOneWidget);
      expect(find.text('Run this easy.'), findsOneWidget);
      expect(find.text('No records'), findsOneWidget);
      live.value = ThemeLayoutData(
        today: date,
        runs: [run],
        goalKm: 20,
        todayTask: task,
      );
      await t.pumpAndSettle();
      expect(find.text('My real run'), findsOneWidget);
      await tapVisible(t, find.text('My real run'));
      expect(opened, same(run));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'the journal distinguishes an actual recovery workout from an unscheduled day',
    (t) async {
      const recovery = TrainingTask(
        '2026-11-29',
        'REST',
        'Recovery day',
        0,
        'Walk if comfortable.',
      );
      await show(
        t,
        AppThemeStyle.plum,
        ThemeLayoutData(today: date, runs: [], goalKm: 12, todayTask: recovery),
      );
      await tapVisible(t, find.text('Open today’s journal'));
      await t.pumpAndSettle();
      expect(find.text('Recovery day'), findsOneWidget);
      expect(find.textContaining('Planned distance'), findsNothing);
      expect(find.text('Walk if comfortable.'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
