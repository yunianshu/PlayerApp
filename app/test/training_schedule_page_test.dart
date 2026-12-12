import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:runtrail/core/calendar.dart';
import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/pages/training_schedule_page.dart';
import 'package:runtrail/services/marathon_training_service.dart';
import 'package:runtrail/widgets/training_plan_nav_bar.dart';

const tasks = [
  TrainingTask('2027-01-04', 'RACE', '比赛日', 42.195, '按赛事安排出发。'),
  TrainingTask('2026-12-27', 'REST', '上周恢复', 0, ''),
  TrainingTask('2027-01-01', 'REST', '元旦休息', 0, '舒适步行。'),
  TrainingTask(
    '2026-12-30',
    'EASY',
    '轻松跑',
    5,
    '保持轻松呼吸。',
    easyPace: 410,
    slowPace: 435,
  ),
];

Future<void> open(
  WidgetTester tester,
  DateTime today, {
  double scale = 1,
  List<TrainingTask> plan = tasks,
  AppThemeStyle style = AppThemeStyle.rhythm,
  bool weekly = false,
}) async {
  tester.view.physicalSize = const Size(320, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // 训练页的外观就是应用主题：安排页从 ThemeController 取当前主题。
  final controller = ThemeController()
    ..mode = AppThemeMode.values.byName(style.name);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: controller,
      child: MaterialApp(
        theme: buildTheme(controller.effectiveStyle),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: TrainingSchedulePage(
          planName: '我的赛事',
          tasks: plan,
          today: today,
          initialWeekly: weekly,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'English at 200% gives each schedule title its own line above the controls',
    (tester) async {
      final locale = LocaleController.instance;
      final prior = locale.pref;
      locale.pref = AppLanguage.en;
      addTearDown(() => locale.pref = prior);
      await open(
        tester,
        DateTime(2026, 12, 30),
        weekly: true,
        scale: 2,
        style: AppThemeStyle.dark,
      );

      final heading = find.text('Weekly training');
      final previous = find.byTooltip('Previous week');
      final next = find.byTooltip('Next week');
      expect(tester.getRect(heading).width, closeTo(288, 1));
      expect(
        tester.getBottomLeft(heading).dy,
        lessThanOrEqualTo(tester.getTopLeft(previous).dy),
      );
      expect(tester.getTopLeft(previous).dy, tester.getTopLeft(next).dy);
      expect(tester.getSize(previous).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(next).width, greaterThanOrEqualTo(48));
      await tap(tester, next);
      expect(find.text('2027/1/4 – 1/10'), findsOneWidget);
      await tap(tester, previous);
      expect(find.text('2026/12/28 – 2027/1/3'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('training-open-all')));
      final allHeading = find.text('Full schedule');
      final monthPicker = find.byTooltip('Jump to month');
      expect(tester.getSize(allHeading).width, closeTo(294, 1));
      expect(
        tester.getBottomLeft(allHeading).dy,
        lessThanOrEqualTo(tester.getTopLeft(monthPicker).dy),
      );
      await tap(tester, monthPicker);
      expect(
        find.widgetWithText(PopupMenuItem<DateTime>, '2027/1'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('底部导航与左右滑动保持同步', (tester) async {
    await open(tester, DateTime(2026, 12, 30));
    int selected() => tester
        .widget<TrainingPlanNavBar>(find.byType(TrainingPlanNavBar))
        .index;
    expect(selected(), 1);
    await tap(tester, find.byKey(const ValueKey('training-open-week')));
    expect(selected(), 2);
    await tester.drag(find.byType(PageView), const Offset(285, 0));
    await tester.pumpAndSettle();
    expect(selected(), 1);
  });
  final start = DateTime(2026, 11, 27);
  final longPlan = List.generate(90, (i) {
    final key = Calendar.addDays(start, i).toIso8601String().split('T').first;
    return TrainingTask(key, 'EASY', '每日训练 $key', 5, '第 ${i + 1} 天的说明。');
  });
  testWidgets('周节奏的跨月周表头只出现一次，月份定位也不拆周', (tester) async {
    await open(tester, start, plan: longPlan);
    final week = find.text('11.30 – 12.06');
    expect(week, findsOneWidget);
    await tap(tester, find.byTooltip('定位月份'));
    await tap(tester, find.widgetWithText(PopupMenuItem<DateTime>, '2026年12月'));
    final list = find.byKey(const PageStorageKey('schedule-upcoming'));
    await tester.drag(list, const Offset(0, 190));
    await tester.pumpAndSettle();
    expect(week, findsOneWidget);
    await tester.drag(list, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(week, findsOneWidget);
  });
  for (final style in AppThemeStyle.values) {
    testWidgets('${style.name} 月份定位与展开在窄屏可用', (tester) async {
      await open(tester, start, plan: longPlan, style: style, scale: 1.6);
      if (AppPalette.of(style).trainingLayout == TrainingLayout.journal) {
        final january = find.byKey(const ValueKey('schedule-month-2027-1'));
        await tester.ensureVisible(january);
        await tap(tester, january);
      } else {
        await tap(tester, find.byTooltip('定位月份'));
        await tap(
          tester,
          find.widgetWithText(PopupMenuItem<DateTime>, '2027年1月'),
        );
      }
      final row = find.text('每日训练 2027-01-01').hitTestable();
      expect(row, findsOneWidget);
      await tap(tester, row);
      expect(find.text('第 36 天的说明。').hitTestable(), findsOneWidget);
      final list = find.byKey(const PageStorageKey('schedule-upcoming'));
      await tester.drag(list, const Offset(0, 360));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('每日训练 2026-12-30')).dy,
        lessThan(tester.getTopLeft(find.text('每日训练 2026-12-31')).dy),
      );
      expect(tester.takeException(), isNull);
    });
    testWidgets('${style.name} 直接进入周视图，区分力量和无安排', (tester) async {
      await open(
        tester,
        start,
        weekly: true,
        scale: 2,
        style: style,
        plan: const [
          TrainingTask('2026-11-23', 'STRENGTH', '核心稳定', 9, '按计划训练。'),
          TrainingTask('2026-11-27', 'EASY', '轻松跑', 5, '轻松。'),
        ],
      );
      expect(find.bySemanticsLabel('本周计划 5 km'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -290));
      await tester.pumpAndSettle();
      expect(find.text('力量训练'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -160));
      await tester.pumpAndSettle();
      expect(find.text('无训练安排'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'upcoming includes today through race day and opens training notes',
    (tester) async {
      await open(tester, DateTime(2026, 12, 30, 22));
      expect(find.text('上周恢复'), findsNothing);
      expect(find.text('3 天'), findsOneWidget);
      expect(find.text('今天至比赛日　2027.01.04'), findsOneWidget);
      final today = find.text('轻松跑');
      expect(
        tester.getTopLeft(today).dy,
        lessThan(tester.getTopLeft(find.text('元旦休息')).dy),
      );
      expect(
        tester.getTopLeft(find.text('元旦休息')).dy,
        lessThan(tester.getTopLeft(find.text('比赛日')).dy),
      );
      await tap(tester, today);
      expect(find.text('5 km  ·  6:50–7:15 /km'), findsOneWidget);
      expect(find.text('保持轻松呼吸。').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'weeks cross the year, include rest and gaps, and stop at both ends',
    (tester) async {
      await open(tester, DateTime(2026, 12, 30), scale: 2);
      await tap(tester, find.byKey(const ValueKey('training-open-week')));
      expect(find.text('2026年12月28日 – 2027年1月3日'), findsOneWidget);
      expect(find.bySemanticsLabel('本周计划 5 km'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -290));
      await tester.pumpAndSettle();
      expect(find.text('无训练安排'), findsWidgets);
      await tester.drag(find.byType(ListView), const Offset(0, 550));
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('上一周'));
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_left_rounded),
            )
            .onPressed,
        isNull,
      );
      await tap(tester, find.byTooltip('下一周'));
      await tap(tester, find.byTooltip('下一周'));
      expect(find.text('2027年1月4日 – 1月10日'), findsOneWidget);
      expect(find.bySemanticsLabel('下周计划 42.195 km'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a finished plan has no upcoming tasks and opens its final week',
    (tester) async {
      await open(tester, DateTime(2027, 2));
      expect(find.text('从今天起没有后续训练安排'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('training-open-week')));
      expect(find.text('比赛日'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('a plan without dates can be viewed in both tabs', (
    tester,
  ) async {
    await open(tester, DateTime(2026, 12, 30), plan: []);
    expect(find.text('这份计划还没有训练安排'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('training-open-week')));
    expect(find.text('这份计划还没有训练安排'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
