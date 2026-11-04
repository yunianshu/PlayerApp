import '../core/calendar.dart';
import 'marathon_training_service.dart';

/// Running distance, not completion check marks or cross-training. The input
/// map comes from TrainingRunResults.aggregate: duplicate activities are removed
/// and each run belongs to its local start day. Missing records remain null.
///
/// Store explicit dates only. Imported plans may contain only two tasks many
/// years apart, so memory and work must never grow with the number of gap days.
class TrainingDistanceSeries {
  TrainingDistanceSeries._(this.days, this.today)
    : _byDate = {for (final day in days) dateKey(day.start): day};

  factory TrainingDistanceSeries({
    required List<TrainingTask> tasks,
    required Map<String, double> runsByDate,
    required DateTime now,
  }) {
    final today = Calendar.day(now.toLocal());
    final byDate = <String, List<TrainingTask>>{};
    for (final task in tasks) {
      final date = DateTime.tryParse(task.date);
      if (date == null || dateKey(date) != task.date) continue;
      byDate.putIfAbsent(task.date, () => []).add(task);
    }
    final taskDates = byDate.keys.toList()..sort();
    if (taskDates.isEmpty) return TrainingDistanceSeries._(const [], today);
    final first = DateTime.parse(taskDates.first);
    final last = DateTime.parse(taskDates.last);
    final actualByDate = <String, double>{};
    for (final entry in runsByDate.entries) {
      final date = DateTime.tryParse(entry.key);
      if (date == null ||
          dateKey(date) != entry.key ||
          date.isBefore(first) ||
          date.isAfter(last) ||
          date.isAfter(today) ||
          !entry.value.isFinite ||
          entry.value < 0) {
        continue;
      }
      actualByDate[entry.key] = entry.value;
    }
    final dates = {...taskDates, ...actualByDate.keys}.toList()..sort();
    final days = <TrainingDistancePoint>[];
    for (final key in dates) {
      final date = DateTime.parse(key);
      final planned = byDate[key]?.fold<double>(0, (sum, task) {
        final isRun = !const {
          'REST',
          'STRENGTH',
          'CROSS',
        }.contains(task.type.toUpperCase());
        return sum + (isRun && task.km.isFinite && task.km > 0 ? task.km : 0);
      });
      final actual = actualByDate[key];
      final eligible = !date.isAfter(today);
      days.add(
        TrainingDistancePoint(
          start: date,
          end: date,
          plannedKm: planned,
          plannedToDateKm: eligible ? planned ?? 0 : 0,
          actualKm: actual,
          recordedDays: actual == null ? 0 : 1,
          unrecordedRunDays: eligible && (planned ?? 0) > 0 && actual == null
              ? 1
              : 0,
        ),
      );
    }
    return TrainingDistanceSeries._(List.unmodifiable(days), today);
  }

  /// Sparse, sorted task/record dates. The first and last dates are plan bounds.
  final List<TrainingDistancePoint> days;
  final Map<String, TrainingDistancePoint> _byDate;
  final DateTime today;
  static const maxOverviewPoints = 104;

  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  /// Includes empty dates inside the plan, but never invents zero-distance runs.
  TrainingDistancePoint? pointOn(DateTime value) {
    final date = Calendar.day(value);
    if (days.isEmpty ||
        date.isBefore(days.first.start) ||
        date.isAfter(days.last.end)) {
      return null;
    }
    return _byDate[dateKey(date)] ??
        TrainingDistancePoint.summarize(
          start: date,
          end: date,
          points: const [],
        );
  }

  /// Materialize at most seven days, using calendar arithmetic across DST.
  List<TrainingDistancePoint> daysInWeek(DateTime selected) {
    final monday = Calendar.monday(selected);
    final result = <TrainingDistancePoint>[];
    for (var offset = 0; offset < 7; offset++) {
      final point = pointOn(Calendar.addDays(monday, offset));
      if (point != null) result.add(point);
    }
    return result;
  }

  /// Normal plans remain weekly. Exceptionally long ranges use explicit groups
  /// of calendar weeks, covering every date without allocating millions of empty
  /// points or compressing missing weeks out of the time axis.
  int get weeksPerBucket {
    if (days.isEmpty) return 1;
    final totalWeeks =
        Calendar.daysBetween(
              days.last.end,
              Calendar.monday(days.first.start),
            ) ~/
            7 +
        1;
    return (totalWeeks + maxOverviewPoints - 1) ~/ maxOverviewPoints;
  }

  List<TrainingDistancePoint> get weeks {
    if (days.isEmpty) return const [];
    final firstMonday = Calendar.monday(days.first.start);
    final bucketDays = weeksPerBucket * 7;
    final count =
        Calendar.daysBetween(days.last.end, firstMonday) ~/ bucketDays + 1;
    final groups = List.generate(count, (_) => <TrainingDistancePoint>[]);
    for (final day in days) {
      groups[Calendar.daysBetween(day.start, firstMonday) ~/ bucketDays].add(
        day,
      );
    }
    return [
      for (var i = 0; i < count; i++)
        TrainingDistancePoint.summarize(
          start: i == 0
              ? days.first.start
              : Calendar.addDays(firstMonday, i * bucketDays),
          end: i == count - 1
              ? days.last.end
              : Calendar.addDays(firstMonday, (i + 1) * bucketDays - 1),
          points: groups[i],
        ),
    ];
  }
}

class TrainingDistancePoint {
  const TrainingDistancePoint({
    required this.start,
    required this.end,
    required this.plannedKm,
    required this.plannedToDateKm,
    required this.actualKm,
    required this.recordedDays,
    required this.unrecordedRunDays,
  });

  factory TrainingDistancePoint.combine(List<TrainingDistancePoint> days) =>
      TrainingDistancePoint.summarize(
        start: days.first.start,
        end: days.last.end,
        points: days,
      );

  factory TrainingDistancePoint.summarize({
    required DateTime start,
    required DateTime end,
    required List<TrainingDistancePoint> points,
  }) => TrainingDistancePoint(
    start: start,
    end: end,
    plannedKm: points.every((day) => day.plannedKm == null)
        ? null
        : points.fold<double>(0, (sum, day) => sum + (day.plannedKm ?? 0)),
    plannedToDateKm: points.fold<double>(
      0,
      (sum, day) => sum + day.plannedToDateKm,
    ),
    actualKm: points.every((day) => day.actualKm == null)
        ? null
        : points.fold<double>(0, (sum, day) => sum + (day.actualKm ?? 0)),
    recordedDays: points.fold<int>(0, (sum, day) => sum + day.recordedDays),
    unrecordedRunDays: points.fold<int>(
      0,
      (sum, day) => sum + day.unrecordedRunDays,
    ),
  );

  final DateTime start, end;
  final double? plannedKm, actualKm;
  final double plannedToDateKm;
  final int recordedDays, unrecordedRunDays;

  bool contains(DateTime date) =>
      !Calendar.day(date).isBefore(start) && !Calendar.day(date).isAfter(end);
}
