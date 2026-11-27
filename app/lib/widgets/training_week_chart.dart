import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/calendar.dart';
import '../core/training_plan_style.dart';
import '../services/marathon_training_service.dart';
import '../services/training_distance_series.dart';

/// One column per calendar day. An unscheduled day has no mark; a planned
/// non-running session has a short baseline. Heights represent planned km.
class TrainingWeekChart extends StatelessWidget {
  const TrainingWeekChart({
    super.key,
    required this.tasks,
    required this.monday,
    required this.today,
  });

  final List<TrainingTask> tasks;
  final DateTime monday, today;

  @override
  Widget build(BuildContext context) {
    final colors = TrainingPlanInk.of(context);
    final readout =
        TrainingPlanAppearance.of(context) == TrainingPlanStyle.readout;
    final series = TrainingDistanceSeries(
      tasks: tasks,
      runsByDate: const {},
      now: today,
    );
    final days = List.generate(7, (i) => Calendar.addDays(monday, i));
    final distances = days
        .map((date) => series.pointOn(date)?.plannedKm)
        .toList();
    final peak = distances.whereType<double>().fold(0.0, math.max);
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    final minimumWidth = MediaQuery.textScalerOf(context).scale(31) * 7;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(constraints.maxWidth, minimumWidth);
        final showWeekPrefix = MediaQuery.textScalerOf(context).scale(12) < 19;
        final chart = SizedBox(
          width: width,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(7, (i) {
              final date = days[i];
              final km = distances[i];
              final current = date == Calendar.day(today);
              final label = current
                  ? '今天'
                  : '${showWeekPrefix ? '周' : ''}${weekdays[i]}';
              final ink = current
                  ? (readout ? colors.accent : colors.onHighlight)
                  : colors.ink;
              final distance = km == null
                  ? ''
                  : km.toString().replaceFirst(RegExp(r'\.0$'), '');
              return Expanded(
                child: Semantics(
                  label:
                      '${date.month}月${date.day}日，周${weekdays[i]}${current ? '，今天' : ''}，${km == null
                          ? '无训练安排'
                          : km == 0
                          ? '非跑步训练日'
                          : '计划 $distance 公里'}',
                  child: ExcludeSemantics(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 6,
                      ),
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: current && !readout ? colors.highlight : null,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height:
                                64 + MediaQuery.textScalerOf(context).scale(18),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (km != null && km > 0)
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        distance,
                                        style: TextStyle(
                                          color: ink,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                if (km != null)
                                  Container(
                                    width: km == 0 ? 18 : 17,
                                    height: km > 0
                                        ? math.max(3, 56 * km / peak)
                                        : 2,
                                    decoration: BoxDecoration(
                                      color: readout
                                          ? (current
                                                ? colors.accent
                                                : colors.muted)
                                          : current
                                          ? colors.onHighlight
                                          : km > 0
                                          ? colors.accent
                                          : colors.muted,
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(3),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: ink,
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: current
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        );
        Widget legend(String label, bool running) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: running ? 7 : 10,
              height: running ? 7 : 2,
              decoration: BoxDecoration(
                color: running && !readout ? colors.accent : colors.muted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(color: colors.muted, fontSize: 12)),
          ],
        );
        final scrollableChart = width > constraints.maxWidth
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: chart,
              )
            : chart;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            scrollableChart,
            const SizedBox(height: 7),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [legend('跑步', true), legend('非跑步日', false)],
            ),
          ],
        );
      },
    );
  }
}
