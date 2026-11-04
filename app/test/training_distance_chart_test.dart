import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/services/marathon_training_service.dart';
import 'package:runtrail/widgets/training_distance_chart.dart';

import 'marathon_dashboard_test.dart' show pumpDashboard, screenshot;

const _tasks = [
  TrainingTask('2026-11-02', 'EASY', '轻松跑', 5, ''),
  TrainingTask('2026-11-03', 'REST', '休息', 0, ''),
  TrainingTask('2026-11-04', 'LONG', '长跑', 10, ''),
  TrainingTask('2026-11-09', 'EASY', '轻松跑', 6, ''),
];

Widget _chart({
  Map<String, double> runs = const {'2026-11-02': 4, '2026-11-03': 0},
  bool loading = false,
  bool error = false,
  VoidCallback? onRetry,
  List<TrainingTask> tasks = _tasks,
}) => Scaffold(
  body: SingleChildScrollView(
    key: const ValueKey('curve-test-scroll'),
    padding: const EdgeInsets.all(16),
    child: TrainingDistanceChart(
      tasks: tasks,
      runsByDate: runs,
      selectedDate: DateTime(2026, 11, 4),
      now: DateTime(2026, 11, 4),
      runsLoading: loading,
      runsError: error,
      onRetry: onRetry,
    ),
  ),
);

TrainingDistancePainter _painter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((widget) => widget.painter)
    .whereType<TrainingDistancePainter>()
    .single;

Future<void> _show(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('weekly totals, daily gaps and recorded zeros share one scale', (
    tester,
  ) async {
    await pumpDashboard(tester, child: _chart());
    expect(find.text('21.00 km'), findsOneWidget);
    expect(find.text('4.00 km'), findsOneWidget);
    expect(_painter(tester).points.length, 2);
    expect(find.textContaining('按周显示已记录合计'), findsOneWidget);
    expect(_painter(tester).points.last.actualKm, isNull);
    await tester.tap(find.byKey(const ValueKey('training-curve-daily')));
    await tester.pumpAndSettle();
    final painter = _painter(tester);
    expect(painter.points.length, 7);
    expect(find.textContaining('按日显示已记录合计'), findsOneWidget);
    expect(painter.points[0].actualKm, 4);
    expect(painter.points[1].actualKm, 0);
    expect(painter.points[2].actualKm, isNull);
    expect(painter.points[3].plannedKm, isNull);
    expect(find.text('实际：暂无跑步记录'), findsOneWidget);
    await _show(
      tester,
      find.byKey(const ValueKey('training-curve-previous-point')),
    );
    await tester.tap(
      find.byKey(const ValueKey('training-curve-previous-point')),
    );
    await tester.pumpAndSettle();
    expect(find.text('实际：0.00 km · 1 天有记录'), findsOneWidget);
    expect(find.text('计划：0.00 km'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('day view navigates weeks and disables plan boundaries', (
    tester,
  ) async {
    await pumpDashboard(tester, child: _chart());
    await tester.tap(find.byKey(const ValueKey('training-curve-daily')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('training-curve-previous-week')),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey('training-curve-next-week')));
    await tester.pumpAndSettle();
    expect(_painter(tester).points.length, 1);
    expect(find.text('实际：尚未到期'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('training-curve-next-week')),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(
      find.byKey(const ValueKey('training-curve-previous-week')),
    );
    await tester.pumpAndSettle();
    expect(_painter(tester).points.length, 7);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'empty records, loading and failures never appear as actual zero',
    (tester) async {
      var retries = 0;
      await pumpDashboard(tester, child: _chart(runs: {}));
      expect(find.text('暂无记录'), findsOneWidget);
      expect(
        _painter(tester).points.every((point) => point.actualKm == null),
        isTrue,
      );
      await pumpDashboard(tester, child: _chart(loading: true));
      expect(find.text('正在读取跑步记录…'), findsOneWidget);
      expect(find.text('4.00 km'), findsNothing);
      await pumpDashboard(
        tester,
        child: _chart(error: true, onRetry: () => retries++),
      );
      expect(find.text('跑步记录读取失败，实际曲线暂不可用。'), findsOneWidget);
      await _show(tester, find.text('重试读取记录'));
      await tester.tap(find.text('重试读取记录'));
      expect(retries, 1);
      await pumpDashboard(tester, child: _chart(runs: {'2026-11-04': 9.5}));
      expect(find.text('9.50 km'), findsOneWidget);
      expect(_painter(tester).points.first.actualKm, 9.5);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty plan renders helpful text', (tester) async {
    await pumpDashboard(tester, child: _chart(tasks: []));
    expect(find.text('暂无训练计划，添加计划后查看训练曲线。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final mode in [
    AppThemeMode.light,
    AppThemeMode.dark,
    AppThemeMode.editorial,
  ]) {
    for (final size in [const Size(320, 750), const Size(640, 360)]) {
      testWidgets('curve is legible without overflow: $mode $size at 2x', (
        tester,
      ) async {
        await pumpDashboard(
          tester,
          child: _chart(),
          mode: mode,
          width: size.width,
          height: size.height,
          scale: 2,
        );
        await _show(
          tester,
          find.byKey(const ValueKey('training-curve-detail')),
        );
        expect(tester.takeException(), isNull);
        await _show(tester, find.byKey(const ValueKey('training-curve-daily')));
        await tester.tap(find.byKey(const ValueKey('training-curve-daily')));
        await tester.pumpAndSettle();
        await _show(
          tester,
          find.byKey(const ValueKey('training-curve-detail')),
        );
        expect(tester.takeException(), isNull);
      });
    }
    testWidgets('curve preview $mode', (tester) async {
      if (Platform.environment['TRAINING_SCREENSHOT_DIR'] != null) {
        await tester.runAsync(() async {
          final regular = await rootBundle.load(
            'assets/fonts/NotoSansSC-Regular.ttf',
          );
          for (final family in ['Roboto', 'Noto Sans SC']) {
            await (FontLoader(family)..addFont(Future.value(regular))).load();
          }
          await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
              .load();
        });
      }
      await pumpDashboard(
        tester,
        child: _chart(),
        mode: mode,
        width: 430,
        height: 1100,
      );
      await screenshot(tester, 'training-curves-${mode.name}');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('long plan keeps weeks individually selectable', (tester) async {
    await pumpDashboard(
      tester,
      child: _chart(
        tasks: const [
          TrainingTask('2026-11-02', 'EASY', '轻松跑', 5, ''),
          TrainingTask('2027-08-02', 'RACE', '比赛', 42.195, ''),
        ],
      ),
    );
    expect(find.text('左右滑动查看全程'), findsOneWidget);
    expect(_painter(tester).points.length, greaterThan(12));
    expect(
      TrainingDistancePainter.axisMaximum(_painter(tester).points),
      greaterThanOrEqualTo(42.195),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'millennia-span plan renders bounded labelled segments and a real daily week',
    (tester) async {
      await pumpDashboard(
        tester,
        child: _chart(
          tasks: const [
            TrainingTask('0001-01-01', 'EASY', '', 5, ''),
            TrainingTask('9999-12-31', 'RACE', '', 42.195, ''),
          ],
        ),
      );
      expect(find.text('全程 · 分段'), findsOneWidget);
      expect(find.textContaining('分段显示已记录合计'), findsOneWidget);
      expect(find.textContaining('计划跨度较长'), findsOneWidget);
      expect(_painter(tester).points.length, lessThanOrEqualTo(104));
      expect(_painter(tester).points.first.start, DateTime(1, 1, 1));
      expect(_painter(tester).points.last.end, DateTime(9999, 12, 31));
      await tester.tap(find.byKey(const ValueKey('training-curve-daily')));
      await tester.pumpAndSettle();
      expect(_painter(tester).points.length, 7);
      expect(_painter(tester).points.first.start, DateTime(2026, 11, 2));
      expect(find.textContaining('按日显示已记录合计'), findsOneWidget);
      expect(find.textContaining('分段显示已记录合计'), findsNothing);
      expect(_painter(tester).points.first.actualKm, 4);
      expect(tester.takeException(), isNull);
    },
  );
}
