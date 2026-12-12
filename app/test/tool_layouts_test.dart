import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/pages/theme_layouts/theme_layout_data.dart';
import 'package:runtrail/pages/theme_layouts/tool_layouts.dart';
import 'package:runtrail/services/courses.dart';
import 'package:runtrail/services/marathon_training_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme_catalog_workflows_test.dart'
    show loadCatalogFonts, openThemePage, tapVisible;

const _date = '2026-11-29';
final _today = DateTime.parse(_date);

RunRecord _record(int day, double km, int minutes) {
  final start = DateTime(2026, 11, day, 8);
  return RunRecord(
    start: start,
    end: start.add(Duration(minutes: minutes)),
    distanceM: km * 1000,
    durationS: minutes * 60,
    calories: 0,
  );
}

ThemeLayoutData _week() => ThemeLayoutData(
  today: _today,
  goalKm: 20,
  todayTask: const TrainingTask(_date, 'long', '长距离跑', 13, ''),
  runs: [_record(23, 4, 25), _record(25, 5, 29), _record(28, 6, 36)],
);

Future<List<Object>> _open(
  WidgetTester tester,
  AppThemeStyle style,
  ThemeLayoutData data, {
  bool large = false,
}) async {
  final events = <Object>[];
  final actions = ThemeLayoutActions(
    openRecord: events.add,
    openHistory: () => events.add('history'),
    openManual: () => events.add('manual'),
    openStats: () => events.add('stats'),
    openCourses: () => events.add('courses'),
    openTraining: () => events.add('calendar'),
    editGoal: () => events.add('goal'),
    openCourse: events.add,
  );
  await openThemePage(
    tester,
    style,
    Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [ToolLayouts(style: style, data: data, actions: actions)],
      ),
    ),
    viewport: large ? const Size(320, 640) : const Size(390, 760),
    textScale: large ? 2 : 1,
  );
  return events;
}

Finder _target(String name) => find.byKey(ValueKey('tool-$name'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadCatalogFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocaleController.instance.pref = AppLanguage.zh;
  });
  tearDown(() => LocaleController.instance.pref = AppLanguage.system);

  testWidgets('clay track uses live progress and opens each preparation task', (
    tester,
  ) async {
    final events = await _open(tester, AppThemeStyle.clay, _week());
    expect(find.text('本周进度'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('15 / 20 km'), findsOneWidget);
    expect(find.text('6 个动作 · 03:20'), findsOneWidget);
    expect(find.text('今日 · 长距离跑 13 km'), findsOneWidget);
    final track = _target('clay-goal');
    expect(
      find.descendant(
        of: track,
        matching: find.byWidgetPredicate(
          (w) => w is Material && w.shape is StadiumBorder,
        ),
      ),
      findsOneWidget,
    );
    final image = tester.widget<Image>(
      find.descendant(of: _target('clay-warmup'), matching: find.byType(Image)),
    );
    expect(
      (image.image as AssetImage).assetName,
      'assets/exercises/course_jog_in_place.webp',
    );
    expect(image.fit, BoxFit.contain);
    for (final id in [
      'clay-goal',
      'clay-warmup',
      'clay-calendar',
      'clay-stats',
    ]) {
      await tapVisible(tester, _target(id));
    }
    expect(events, ['goal', same(warmupCourse), 'calendar', 'stats']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'metro links two separate destinations and a side-by-side weekly review',
    (tester) async {
      final events = await _open(tester, AppThemeStyle.metro, _week());
      expect(find.text('训练导航'), findsOneWidget);
      expect(find.text('3 次'), findsOneWidget);
      expect(find.text('已跑 15 / 20 km'), findsOneWidget);
      expect(find.text('累计 90 分钟'), findsOneWidget);
      final goal = tester.getRect(_target('metro-goal'));
      final stats = tester.getRect(_target('metro-stats'));
      expect(goal.top, stats.top);
      expect(goal.right, lessThanOrEqualTo(stats.left));
      for (final id in [
        'metro-calendar',
        'metro-courses',
        'metro-goal',
        'metro-stats',
      ]) {
        await tapVisible(tester, _target(id));
      }
      expect(events, ['calendar', 'courses', 'goal', 'stats']);
      expect(tester.takeException(), isNull);
    },
  );

  for (final language in [AppLanguage.en, AppLanguage.zh]) {
    for (final style in [AppThemeStyle.clay, AppThemeStyle.metro]) {
      testWidgets(
        '${style.name} at 320dp and 200% keeps every ${language.name} destination operable',
        (tester) async {
          LocaleController.instance.pref = language;
          final english = language == AppLanguage.en;
          final data = ThemeLayoutData(
            today: _today,
            goalKm: 10.25,
            runs: [_record(28, 12.3, 64)],
            todayTask: const TrainingTask(_date, 'rest', '河边慢走恢复与活动度练习', 0, ''),
          );
          final events = await _open(tester, style, data, large: true);
          expect(find.text('120%'), findsOneWidget);
          expect(find.textContaining('10.25'), findsOneWidget);
          expect(find.textContaining('河边慢走恢复与活动度练习'), findsOneWidget);
          expect(find.text(english ? '1 run' : '1 次'), findsOneWidget);
          final clay = style == AppThemeStyle.clay;
          final order = clay
              ? ['goal', 'warmup', 'calendar', 'stats']
              : ['calendar', 'courses', 'goal', 'stats'];
          if (!clay) {
            final goal = tester.getRect(_target('metro-goal'));
            final stats = tester.getRect(_target('metro-stats'));
            expect(stats.top, greaterThanOrEqualTo(goal.bottom));
            expect(
              find.text(english ? '64 min total' : '累计 64 分钟'),
              findsOneWidget,
            );
          }
          for (final id in order) {
            final item = _target('${style.name}-$id');
            await tapVisible(tester, item);
            final rect = tester.getRect(item);
            expect(rect.width, greaterThanOrEqualTo(48));
            expect(rect.height, greaterThanOrEqualTo(48));
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(320));
            expect(tester.takeException(), isNull);
          }
          expect(
            events,
            clay ? ['goal', same(warmupCourse), 'calendar', 'stats'] : order,
          );
        },
      );
    }
  }

  testWidgets(
    'English keyboard and merged semantics reach the metro destinations',
    (tester) async {
      LocaleController.instance.pref = AppLanguage.en;
      final events = await _open(tester, AppThemeStyle.metro, _week());
      final calendar = find.bySemanticsLabel(
        RegExp('Training calendar.*Today · Long run 13 km', dotAll: true),
      );
      expect(calendar, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(events, ['calendar', 'courses']);
    },
  );

  testWidgets(
    'no weekly runs or active plan shows an empty total with a working goal editor',
    (tester) async {
      final data = ThemeLayoutData(today: _today, runs: [], goalKm: 0);
      final events = await _open(tester, AppThemeStyle.metro, data);
      expect(find.text('0 次'), findsOneWidget);
      expect(find.text('累计 0 分钟'), findsOneWidget);
      expect(find.text('查看训练安排'), findsOneWidget);
      expect(find.text('设置周目标'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      await tapVisible(tester, _target('metro-goal'));
      expect(events, ['goal']);
    },
  );
}
