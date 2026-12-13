import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/prefs.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/pages/course_page.dart';
import 'package:runtrail/pages/running_page.dart';
import 'package:runtrail/services/courses.dart';
import 'package:runtrail/services/live_pacing_coach.dart';
import 'package:runtrail/services/run_tracker.dart';
import 'package:runtrail/widgets/common.dart';
import 'package:runtrail/widgets/mileage_panel.dart';
import 'package:runtrail/widgets/mileage_trace.dart';
import 'package:runtrail/widgets/run_instruments.dart';
import 'package:runtrail/widgets/run_list_entry.dart';
import 'package:runtrail/widgets/run_readout.dart';
import 'package:runtrail/widgets/runner_progress.dart';

import 'theme_catalog_workflows_test.dart' show loadCatalogFonts, openThemePage;

class _Track extends RunTracker {
  _Track() {
    state = RunState.running;
    pacingGoal = const RunPacingGoal(
      mode: PacingGoalMode.custom,
      targetKm: 10,
      targetDurationSec: 3600,
      strategy: PacingStrategy.even,
    );
    distanceM = 6000;
  }
  int seconds = 2120;
  void refresh() => notifyListeners();
  @override
  Duration get elapsed => Duration(seconds: seconds);
  @override
  double get currentPace => 354;
  @override
  bool get hasFix => true;
  @override
  LivePacingSnapshot get coachSnapshot =>
      LivePacingCoach(goal: pacingGoal).snapshot(
        distanceM: distanceM,
        elapsedSeconds: seconds,
        english: LocaleController.instance.isEnglish,
      );
}

Widget _scroll(Widget child) => Scaffold(
  body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child),
);

const _weekly = MileagePanel(
  title: '本周里程',
  km: 15.5,
  seconds: 5546,
  count: 3,
  calories: 931,
  goal: 20,
  buckets: [4, 0, 5.5, 0, 0, 6, 0],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadCatalogFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Prefs.instance.voiceEnabled = false;
    Prefs.instance.paceTargetSecPerKm = 0;
    LocaleController.instance.pref = AppLanguage.zh;
  });
  tearDown(() => LocaleController.instance.pref = AppLanguage.system);

  testWidgets('切换主题时读数不变，周里程与用时的位置、图形和主次随主题变化', (tester) async {
    final positions = <(int, int, int, int)>{};
    for (final style in AppThemeStyle.values) {
      await openThemePage(
        tester,
        style,
        _scroll(_weekly),
        viewport: const Size(390, 844),
        textScale: 1,
      );
      await tester.pumpAndSettle();
      for (final value in ['本周里程', '15.5', '1:32:26', '3', '931 kcal']) {
        expect(find.text(value), findsOneWidget, reason: style.name);
      }
      expect(find.textContaining('78%'), findsOneWidget, reason: style.name);
      final km = tester.getCenter(find.text('15.5'));
      final time = tester.getCenter(find.text('1:32:26'));
      positions.add((
        (km.dx / 22).round(),
        (km.dy / 22).round(),
        (time.dx / 22).round(),
        (time.dy / 22).round(),
      ));
      switch (style) {
        case AppThemeStyle.alpine:
          expect(
            tester.widget<MileageTrace>(find.byType(MileageTrace)).plot,
            MileagePlot.steps,
          );
          expect(
            find.bySemanticsLabel(RegExp('累计里程.*15.50 km')),
            findsOneWidget,
          );
        case AppThemeStyle.rhythm:
          expect(
            tester.widget<MileageTrace>(find.byType(MileageTrace)).plot,
            MileagePlot.bars,
          );
        case AppThemeStyle.stopwatch:
          expect(
            find.descendant(
              of: find.byType(ElapsedDial),
              matching: find.text('1:32:26'),
            ),
            findsOneWidget,
          );
          expect(time.dx, lessThan(km.dx));
        case AppThemeStyle.clay:
          expect(
            tester.widget<TrackFrame>(find.byType(TrackFrame)).progress,
            .775,
          );
        case AppThemeStyle.blueprint:
          expect(find.byType(Table), findsOneWidget);
        case AppThemeStyle.citrus:
          expect(find.byType(GoalSegments), findsOneWidget);
        case AppThemeStyle.metro:
          expect(find.byType(StationLine), findsOneWidget);
        case AppThemeStyle.readout:
          final ruler = tester.widget<ScaleRuler>(find.byType(ScaleRuler));
          expect((ruler.value, ruler.max), (15.5, 20.0));
        default:
          break;
      }
      await tester.pumpWidget(const SizedBox());
    }
    // 只看两项读数所处的区域，不依赖字体的精确像素或主题颜色。
    expect(positions.length, greaterThanOrEqualTo(12));
  });

  testWidgets('鸿蒙里程图保留刻度间距，不缩放空字符串', (tester) async {
    for (final count in [7, 12, 28, 29, 30, 31]) {
      await openThemePage(
        tester,
        AppThemeStyle.dark,
        _scroll(
          Builder(
            builder: (context) => MileageTrace(
              km: List.filled(count, 0),
              plot: MileagePlot.splits,
              tone: HeroTone(context.colors),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final trace = find.byType(MileageTrace);
      final bounds = tester.getRect(trace);
      expect(
        find.descendant(of: trace, matching: find.text('')),
        findsNothing,
        reason: '鸿蒙 Flutter 的 FittedBox 不能用零宽文本计算缩放比例',
      );
      final labels = find.descendant(
        of: trace,
        matching: find.byType(FittedBox),
      );
      final ticks = count == 7
          ? [1, 2, 3, 4, 5, 6, 7]
          : count == 12
          ? [1, 3, 6, 9, 12]
          : [1, 5, 10, 15, 20, 25, if (count >= 30) 30];
      expect(labels, findsNWidgets(ticks.length));
      for (final (i, tick) in ticks.indexed) {
        final center = bounds.left + bounds.width * (tick - .5) / count;
        expect(tester.getCenter(labels.at(i)).dx, closeTo(center, .1));
        expect(tester.getSize(labels.at(i)).width, greaterThan(0));
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('英文窄屏双倍字号下展示长数字、带名字的记录、超额年度目标', (tester) async {
    LocaleController.instance.pref = AppLanguage.en;
    final run = RunRecord(
      start: DateTime(2026, 12, 13, 7),
      end: DateTime(2026, 12, 14, 9),
      distanceM: 126430,
      durationS: 93600,
      calories: 8100,
      title: 'Riverside long run',
    );
    for (final style in AppThemeStyle.values) {
      var edits = 0;
      await openThemePage(
        tester,
        style,
        _scroll(
          Column(
            children: [
              const MileagePanel(
                title: 'Year',
                km: 13099.4,
                seconds: 3498645,
                count: 1012,
                pace: 327,
                buckets: [0, 0, 5, 0, 12, 8, 10, 0, 3, 0, 0, 1],
              ),
              RunReadout.review(run),
              RunListEntry(run: run, when: 'Dec 13, 07:00', onTap: () {}),
              RunnerProgress(
                totals: const (1452.0, 536800, 122),
                months: const [510, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
                yearGoal: 500,
                editGoal: () => edits++,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('13099.4'), findsOneWidget, reason: style.name);
      expect(find.text('149:06:40'), findsOneWidget, reason: style.name);
      expect(find.text('126.43'), findsOneWidget, reason: style.name);
      expect(find.text('Dec 13, 07:00'), findsOneWidget, reason: style.name);
      expect(
        find.text('10.0 km over goal'),
        findsOneWidget,
        reason: style.name,
      );
      final year = find.text('Yearly goal');
      await tester.ensureVisible(year);
      await tester.tap(year);
      expect(edits, 1, reason: style.name);
      expect(tester.takeException(), isNull, reason: style.name);
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('周目标与年度目标在真正完成之前不展示百分之百', () {
    expect(goalPercentage(.775), '78%');
    expect(goalPercentage(.99999), '99%');
    expect(goalPercentage(1), '100%');
    expect(goalPercentage(1.5), '100%');
  });

  testWidgets('只有真实目标才绘制进度，零里程时不伪造活动', (tester) async {
    for (final target in [null, 0.0, double.nan]) {
      await openThemePage(
        tester,
        AppThemeStyle.rhythm,
        _scroll(
          MileagePanel(
            title: '本周里程',
            km: 0,
            seconds: 0,
            count: 0,
            calories: 0,
            buckets: const [0, 0, 0, 0, 0, 0, 0],
            goal: target,
          ),
        ),
      );
      expect(find.textContaining('%'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('每日里程.*0 km')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('周表保留七天和两位小数，今天与无活动的日期有完整朗读', (tester) async {
    for (final width in [320.0, 390.0]) {
      await openThemePage(
        tester,
        AppThemeStyle.dusk,
        _scroll(const WeekMileageLog(km: [4.1, 0, 0, .43, 0, 0, 0], today: 3)),
        viewport: Size(width, 640),
        textScale: width == 320 ? 2 : 1,
      );
      expect(find.bySemanticsLabel('今天 · 周四 · 0.43 km'), findsOneWidget);
      expect(find.bySemanticsLabel('周日 · 0.00 km'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(5));
      expect(find.text('4.10'), findsOneWidget);
      expect(find.text('0.43'), findsOneWidget);
      if (width == 390) {
        expect(
          tester.getTopLeft(find.text('一')).dy,
          tester.getTopLeft(find.text('日')).dy,
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('英文横屏双倍字号下提示可滚动，暂停和倒计时不随正文滚走', (tester) async {
    LocaleController.instance.pref = AppLanguage.en;
    for (final style in AppThemeStyle.values.skipWhile(
      (s) => s != AppThemeStyle.alpine,
    )) {
      await openThemePage(
        tester,
        style,
        CoursePage(course: stretchCourse, finishedTitle: 'Done'),
        viewport: const Size(740, 320),
      );
      final pause = find.text('Pause');
      final clock = find.byKey(const Key('course-remaining'));
      expect(pause.hitTestable(), findsOneWidget, reason: style.name);
      final timePosition = tester.getCenter(clock);
      final buttonPosition = tester.getCenter(pause);
      await tester.drag(
        find.byKey(const Key('course-step-heading')),
        const Offset(0, -130),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getCenter(clock), timePosition);
      expect(tester.getCenter(pause), buttonPosition);
      await tester.tap(pause);
      await tester.pump();
      expect(find.text('Resume').hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('Next move'));
      await tester.pump();
      expect(find.text(stretchCourse.steps[1].name.tr), findsOneWidget);
      expect(tester.takeException(), isNull, reason: style.name);
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final size in [const Size(320, 568), const Size(740, 320)]) {
    testWidgets('跑中大字 $size 锁定、暂停、长按结束固定可见，领跑文字区分领先和落后', (tester) async {
      LocaleController.instance.pref = AppLanguage.en;
      final tracker = _Track();
      addTearDown(tracker.dispose);
      await openThemePage(
        tester,
        AppThemeStyle.readout,
        ChangeNotifierProvider<RunTracker>.value(
          value: tracker,
          child: const RunningPage(),
        ),
        viewport: size,
      );
      final pause = find.byIcon(Icons.pause_rounded);
      final stop = find.byIcon(Icons.stop_rounded);
      final lock = find.byIcon(Icons.lock_open_rounded);
      expect(pause.hitTestable(), findsOneWidget);
      expect(stop.hitTestable(), findsOneWidget);
      expect(lock.hitTestable(), findsOneWidget);
      expect(
        find.textContaining('40s ahead', findRichText: true),
        findsOneWidget,
      );
      tracker.seconds = 2200;
      tracker.refresh();
      await tester.pump();
      expect(
        find.textContaining('40s behind', findRichText: true),
        findsOneWidget,
      );
      final bottom = tester.getCenter(pause);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -425));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getCenter(pause), bottom);
      expect(tester.widget<ScaleRuler>(find.byType(ScaleRuler)).max, 10);
      await tester.tap(lock);
      await tester.pump();
      expect(stop, findsNothing);
      expect(pause, findsNothing);
      final unlock = find.text('Long-press to unlock');
      final unlockTop = tester.getTopLeft(unlock).dy;
      for (final value in ['6.00', '36:40', '5\'54"']) {
        final rect = tester.getRect(find.text(value));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThan(unlockTop));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
      }
      expect(find.byType(CustomScrollView), findsNothing);
      expect(unlock.hitTestable(), findsOneWidget);
      await tester.tap(unlock);
      await tester.pump();
      expect(stop, findsNothing);
      await tester.longPress(unlock);
      await tester.pump();
      expect(stop.hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });
  }
}
