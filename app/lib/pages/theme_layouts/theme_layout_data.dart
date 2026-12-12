import 'package:flutter/foundation.dart';

import '../../core/calendar.dart';
import '../../models/run_record.dart';
import '../../services/courses.dart';
import '../../services/marathon_training_service.dart';

class ThemeLayoutData {
  ThemeLayoutData({
    required this.today,
    required List<RunRecord> runs,
    required this.goalKm,
    this.todayTask,
  }) : runs = List.unmodifiable(runs);

  final DateTime today;
  final List<RunRecord> runs;
  final double goalKm;
  final TrainingTask? todayTask;
  DateTime get weekStart => Calendar.monday(today);
  late final double weekKm = runs.fold<double>(0, (v, r) => v + r.distanceKm);
  late final int weekSeconds = runs.fold<int>(0, (v, r) => v + r.durationS);
}

class ThemeLayoutActions {
  const ThemeLayoutActions({
    required this.openRecord,
    required this.openHistory,
    required this.openManual,
    required this.openStats,
    required this.openCourses,
    required this.openTraining,
    required this.editGoal,
    required this.openCourse,
  });

  final ValueChanged<RunRecord> openRecord;
  final VoidCallback openHistory;
  final VoidCallback openManual;
  final VoidCallback openStats;
  final VoidCallback openCourses;
  final VoidCallback openTraining;
  final VoidCallback editGoal;
  final ValueChanged<AssistCourse> openCourse;
}
