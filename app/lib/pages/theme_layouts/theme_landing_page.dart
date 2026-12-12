import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/calendar.dart';
import '../../core/i18n.dart';
import '../../core/prefs.dart';
import '../../core/theme_controller.dart';
import '../../data/database.dart';
import '../../services/adaptive_training_service.dart';
import '../../services/app_data.dart';
import '../../services/courses.dart';
import '../../services/marathon_training_service.dart';
import '../../services/training_plan_catalog.dart';
import '../../widgets/common.dart';
import '../../widgets/goal_dialog.dart';
import '../../widgets/load_error_page.dart';
import '../course_page.dart';
import '../detail_page.dart';
import '../history_page.dart';
import '../manual_entry_page.dart';
import '../marathon_training_page.dart';
import '../stats_page.dart';
import '../training_schedule_page.dart';
import 'record_layouts.dart';
import 'task_layouts.dart';
import 'theme_layout_data.dart';
import 'tool_layouts.dart';

/// The six original themes open the historical aggregate view. The collection
/// opens a theme-specific task, with that same aggregate available as a route.
class ThemeLandingPage extends StatelessWidget {
  const ThemeLandingPage({super.key, required this.openCourses});

  final VoidCallback openCourses;

  @override
  Widget build(BuildContext context) {
    final style = context.select((ThemeController t) => t.effectiveStyle);
    if (style.group == ThemeGroup.original) return const StatsPage();
    return _CollectionLanding(style: style, openCourses: openCourses);
  }
}

class _CollectionLanding extends StatefulWidget {
  const _CollectionLanding({required this.style, required this.openCourses});

  final AppThemeStyle style;
  final VoidCallback openCourses;

  @override
  State<_CollectionLanding> createState() => _CollectionLandingState();
}

class _CollectionLandingState extends State<_CollectionLanding> {
  ThemeLayoutData? _data;
  bool _loadError = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    AppData.instance.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    AppData.instance.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    final today = Calendar.day(DateTime.now());
    final start = Calendar.monday(today);
    try {
      final (runs, _, plan) = await (
        RunDatabase.instance.runsInRange(start, Calendar.addDays(start, 7)),
        Prefs.instance.load(),
        _todayTask(today),
      ).wait;
      if (!mounted || generation != _generation) return;
      setState(() {
        _data = ThemeLayoutData(
          today: today,
          runs: runs,
          goalKm: Prefs.instance.weeklyGoalKm,
          todayTask: plan.$1,
        );
        _loadError = plan.$2;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _loadError = true);
      }
    }
  }

  Future<(TrainingTask?, bool)> _todayTask(DateTime day) async {
    try {
      final key = day.toIso8601String().split('T').first;
      final tasks = await AdaptiveTrainingService.effectiveTasks();
      for (final task in tasks) {
        if (task.date == key) return (task, false);
      }
      return (null, false);
    } catch (_) {
      final previous = _data;
      return (previous?.today == day ? previous?.todayTask : null, true);
    }
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _stats() {
    _push(
      Scaffold(
        appBar: AppBar(title: Text('数据统计'.tr)),
        body: const StatsPage(),
      ),
    );
  }

  Future<void> _editGoal() => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => GoalDialog(
      title: '每周目标（公里）'.tr,
      current: Prefs.instance.weeklyGoalKm,
      onSave: (value) async {
        await Prefs.instance.setWeeklyGoal(value);
        AppData.instance.bump();
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    context.watch<LocaleController>();
    final data = _data;
    if (data == null) {
      if (_loadError) return LoadErrorPage(onRetry: _reload);
      return const Center(child: CircularProgressIndicator());
    }
    final actions = ThemeLayoutActions(
      openRecord: (r) => _push(DetailPage(record: r)),
      openHistory: () => _push(const HistoryPage()),
      openManual: () => _push(const ManualEntryPage()),
      openStats: _stats,
      openCourses: widget.openCourses,
      openTraining: () => _push(const _ScheduleRoute()),
      editGoal: _editGoal,
      openCourse: (course) => Navigator.of(context).push(
        CoursePage.route(course, course == warmupCourse ? '热身完成！' : '拉伸完成！'),
      ),
    );
    final style = widget.style;
    final Widget layout = switch (style) {
      AppThemeStyle.harbor || AppThemeStyle.stopwatch || AppThemeStyle.plum =>
        TaskLayouts(style: style, data: data, actions: actions),
      AppThemeStyle.clay || AppThemeStyle.metro => ToolLayouts(
        style: style,
        data: data,
        actions: actions,
      ),
      _ => RecordLayouts(style: style, data: data, actions: actions),
    };
    return Scaffold(
      body: Backdrop(
        child: SafeArea(
          top: false,
          bottom: false,
          child: ListView(
            key: PageStorageKey('collection-home-${style.name}'),
            physics: dampedPhysics,
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top + 8,
              16,
              tabScrollBottomPadding(context),
            ),
            children: [
              if (_loadError) RefreshErrorNotice(onRetry: _reload),
              KeyedSubtree(key: ValueKey(style), child: layout),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                children: [
                  if (layout is RecordLayouts)
                    TextButton.icon(
                      onPressed: _stats,
                      icon: const Icon(Icons.insights_outlined),
                      label: Text('数据统计'.tr),
                    ),
                  TextButton.icon(
                    onPressed: actions.openHistory,
                    icon: const Icon(Icons.history),
                    label: Text('历史记录'.tr),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScheduleRoute extends StatefulWidget {
  const _ScheduleRoute();
  @override
  State<_ScheduleRoute> createState() => _ScheduleRouteState();
}

class _ScheduleRouteState extends State<_ScheduleRoute> {
  late Future<(String, List<TrainingTask>)> _plan = _load();

  Future<(String, List<TrainingTask>)> _load() async {
    final id = await TrainingPlanCatalog.activeId();
    final (plan, tasks) = await (
      TrainingPlanCatalog.plan(id),
      AdaptiveTrainingService.effectiveTasks(planId: id),
    ).wait;
    return (plan['name'] as String, tasks);
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<(String, List<TrainingTask>)>(
        future: _plan,
        builder: (context, snap) {
          if (snap.hasError) {
            return LoadErrorPage(
              showBack: true,
              title: '训练日历'.tr,
              onRetry: () => setState(() => _plan = _load()),
            );
          }
          final plan = snap.data;
          if (plan == null) {
            return Scaffold(
              appBar: AppBar(title: Text('训练日历'.tr)),
              body: const Center(child: CircularProgressIndicator()),
            );
          }
          return TrainingSchedulePage(
            planName: plan.$1,
            tasks: plan.$2,
            today: DateTime.now(),
            initialWeekly: true,
            onToday: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => const MarathonTrainingPage(),
              ),
            ),
          );
        },
      );
}
