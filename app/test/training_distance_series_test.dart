import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/services/marathon_training_service.dart';
import 'package:runtrail/services/training_distance_series.dart';
import 'package:runtrail/services/training_run_results.dart';

void main() {
  TrainingDistanceSeries series({
    List<TrainingTask> tasks = const [
      TrainingTask('2026-11-02', 'EASY', '轻松跑', 5, ''),
      TrainingTask('2026-11-03', 'REST', '休息', 0, ''),
      TrainingTask('2026-11-04', 'LONG', '长跑', 10, ''),
      TrainingTask('2026-11-09', 'EASY', '轻松跑', 6, ''),
    ],
    Map<String, double> runs = const {},
    DateTime? now,
  }) => TrainingDistanceSeries(
    tasks: tasks,
    runsByDate: runs,
    now: now ?? DateTime(2026, 11, 4),
  );

  test('missing, recorded zero, unscheduled and future days stay distinct', () {
    final result = series(
      runs: {'2026-11-03': 0, '2026-11-05': 8, '2026-11-09': 6},
    );
    expect(result.days.length, 4);
    expect(result.daysInWeek(DateTime(2026, 11, 4)).length, 7);
    expect(result.days[0].actualKm, isNull);
    expect(result.days[0].unrecordedRunDays, 1);
    expect(result.days[1].plannedKm, 0);
    expect(result.days[1].actualKm, 0);
    expect(result.days[1].recordedDays, 1);
    expect(result.pointOn(DateTime(2026, 11, 5))!.plannedKm, isNull);
    expect(result.pointOn(DateTime(2026, 11, 5))!.actualKm, isNull);
    expect(result.days.last.actualKm, isNull);
    expect(result.days.last.plannedToDateKm, 0);
    expect(result.days.last.unrecordedRunDays, 0);
  });

  test('multiple runs sum in km, duplicates are excluded, crossing midnight uses start', () {
    final start = DateTime(2026, 11, 2, 23, 30);
    final run = RunRecord(
      start: start,
      end: start.add(const Duration(hours: 2)),
      distanceM: 10500,
      durationS: 7200,
      calories: 0,
      source: 'gps',
    );
    final manual = RunRecord(
      start: DateTime(2026, 11, 2, 8),
      end: DateTime(2026, 11, 2, 9),
      distanceM: 3250,
      durationS: 3600,
      calories: 0,
      source: 'manual',
    );
    final result = series(
      runs: TrainingRunResults.aggregate([run, manual, run]),
    );
    expect(result.days.first.actualKm, 13.75);
    expect(result.days[1].actualKm, isNull);
    expect(result.weeks.first.actualKm, 13.75);
    expect(result.weeks.first.recordedDays, 1);
  });

  test(
    'non-running tasks exclude distance; race and extra runs are included',
    () {
      final result = series(
        tasks: const [
          TrainingTask('2026-11-02', 'EASY', '晨跑', 5, ''),
          TrainingTask('2026-11-02', 'EASY', '晚跑', 3, ''),
          TrainingTask('2026-11-03', 'STRENGTH', '力量', 20, ''),
          TrainingTask('2026-11-04', 'CROSS', '骑行', 30, ''),
          TrainingTask('2026-11-06', 'RACE', '比赛', 42.195, ''),
        ],
        runs: {'2026-11-03': 4, '2026-11-05': 2},
        now: DateTime(2026, 11, 10),
      );
      expect(result.days.first.plannedKm, 8);
      expect(result.days[1].plannedKm, 0);
      expect(result.days[2].plannedKm, 0);
      expect(result.days[3].plannedKm, isNull);
      expect(result.days[3].actualKm, 2);
      expect(result.weeks.single.plannedKm, 50.195);
      expect(result.weeks.single.actualKm, 6);
    },
  );

  test(
    'natural weeks clip to plan bounds and do not count outside records',
    () {
      final result = series(
        tasks: const [
          TrainingTask('2026-12-30', 'EASY', '轻松跑', 5, ''),
          TrainingTask('2027-01-05', 'LONG', '长跑', 10, ''),
        ],
        runs: {'2026-12-28': 30, '2027-01-01': 4, '2027-01-06': 40},
        now: DateTime(2027, 1, 5),
      );
      expect(result.weeks.length, 2);
      expect(result.weeks.first.start, DateTime(2026, 12, 30));
      expect(result.weeks.first.end, DateTime(2027, 1, 3));
      expect(result.weeks.first.actualKm, 4);
      expect(result.weeks.last.start, DateTime(2027, 1, 4));
      expect(result.weeks.last.end, DateTime(2027, 1, 5));
      expect(result.weeks.last.actualKm, isNull);
    },
  );

  test(
    'empty or gap weeks remain missing, and partial totals use today cutoff',
    () {
      final result = series(
        tasks: const [
          TrainingTask('2026-11-02', 'EASY', '轻松跑', 5, ''),
          TrainingTask('2026-11-04', 'EASY', '轻松跑', 8, ''),
          TrainingTask('2026-11-07', 'LONG', '长跑', 10, ''),
          TrainingTask('2026-11-16', 'LONG', '长跑', 12, ''),
        ],
        runs: {'2026-11-02': 4},
      );
      expect(result.weeks.first.plannedKm, 23);
      expect(result.weeks.first.plannedToDateKm, 13);
      expect(result.weeks.first.actualKm, 4);
      expect(result.weeks.first.unrecordedRunDays, 1);
      expect(result.weeks[1].plannedKm, isNull);
      expect(result.weeks[1].actualKm, isNull);
      expect(series(tasks: []).days, isEmpty);
      expect(series(tasks: []).weeks, isEmpty);
    },
  );

  test('invalid values do not contaminate the plot and zero remains valid', () {
    final result = series(
      runs: {
        '2026-11-02': double.nan,
        '2026-11-03': double.infinity,
        '2026-11-04': -1,
      },
    );
    expect(result.days.every((day) => day.actualKm == null), isTrue);
    expect(series(runs: {'2026-11-02': 0}).weeks.first.actualKm, 0);
    expect(
      series(tasks: const [TrainingTask('bad', 'EASY', '', 5, '')]).days,
      isEmpty,
    );
  });

  test('calendar iteration covers leap day and DST changes without duplicate dates', () {
    for (final range in [
      ['2024-02-28', '2024-03-01', '2024-02-29'],
      ['2026-03-07', '2026-03-09', '2026-03-08'],
      ['2026-10-31', '2026-11-02', '2026-11-01'],
    ]) {
      final result = series(
        tasks: [
          TrainingTask(range[0], 'EASY', '', 5, ''),
          TrainingTask(range[1], 'EASY', '', 5, ''),
        ],
      );
      expect(result.days.length, 2);
      final middle = DateTime.parse(range[2]);
      expect(
        TrainingDistanceSeries.dateKey(result.pointOn(middle)!.start),
        range[2],
      );
      final week = result.daysInWeek(middle);
      expect(week.length, lessThanOrEqualTo(7));
      expect(week.map((point) => point.start).toSet().length, week.length);
      expect(week.any((point) => point.start == middle), isTrue);
    }
  });

  test('sparse millennia plan preserves all data with bounded work and continuous buckets', () {
    final result = series(
      tasks: const [
        TrainingTask('0001-01-01', 'EASY', '', 5, ''),
        TrainingTask('9999-12-31', 'RACE', '', 42.195, ''),
      ],
      runs: {'0001-01-01': 4, '5000-06-15': 0, '9999-12-31': 42.2},
      now: DateTime(9999, 12, 31),
    );
    expect(result.days.length, 3);
    final overview = result.weeks;
    expect(
      overview.length,
      lessThanOrEqualTo(TrainingDistanceSeries.maxOverviewPoints),
    );
    expect(result.weeksPerBucket, greaterThan(1));
    expect(overview.first.start, DateTime(1, 1, 1));
    expect(overview.last.end, DateTime(9999, 12, 31));
    for (var i = 1; i < overview.length; i++) {
      final end = overview[i - 1].end;
      expect(overview[i].start, DateTime(end.year, end.month, end.day + 1));
    }
    final total = TrainingDistancePoint.combine(overview);
    expect(total.plannedKm, closeTo(47.195, 0.00001));
    expect(total.actualKm, closeTo(46.2, 0.00001));
    expect(total.recordedDays, 3);
    expect(overview.where((point) => point.actualKm == null), isNotEmpty);
    final middleWeek = result.daysInWeek(DateTime(5000, 6, 15));
    expect(middleWeek.length, 7);
    expect(result.pointOn(DateTime(5000, 6, 15))!.actualKm, 0);
    expect(result.pointOn(DateTime(5000, 6, 16))!.actualKm, isNull);
    expect(result.pointOn(DateTime(10000)), isNull);
  });

  test('104-week boundary stays weekly and longer plans aggregate without truncation', () {
    final first = DateTime(2026, 11, 2);
    for (final length in [104, 105, 157]) {
      final last = DateTime(
        first.year,
        first.month,
        first.day + length * 7 - 1,
      );
      final result = series(
        tasks: [
          TrainingTask(
            TrainingDistanceSeries.dateKey(first),
            'EASY',
            '',
            5,
            '',
          ),
          TrainingTask(
            TrainingDistanceSeries.dateKey(last),
            'LONG',
            '',
            10,
            '',
          ),
        ],
      );
      expect(result.days.length, 2);
      expect(result.weeksPerBucket, length == 104 ? 1 : 2);
      expect(result.weeks.length, lessThanOrEqualTo(104));
      expect(result.weeks.last.end, last);
      expect(TrainingDistancePoint.combine(result.weeks).plannedKm, 15);
      expect(result.daysInWeek(last).last.end, last);
    }
  });
}
