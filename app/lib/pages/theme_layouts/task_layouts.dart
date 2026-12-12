import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/theme_controller.dart';
import '../../services/courses.dart';
import '../../widgets/common.dart';
import '../courses_page.dart';
import 'theme_layout_data.dart';

part 'task_harbor.dart';
part 'task_stopwatch.dart';
part 'task_plum.dart';

/// Today's decision takes a different form in each of these three themes.
class TaskLayouts extends StatelessWidget {
  const TaskLayouts({
    super.key,
    required this.style,
    required this.data,
    required this.actions,
  });

  final AppThemeStyle style;
  final ThemeLayoutData data;
  final ThemeLayoutActions actions;

  @override
  Widget build(BuildContext context) {
    switch (style) {
      case AppThemeStyle.harbor:
        return _Harbor(data: data, actions: actions);
      case AppThemeStyle.stopwatch:
        return _StopwatchHome(data: data, actions: actions);
      case AppThemeStyle.plum:
        return _PlumHome(data: data, actions: actions);
      default:
        throw ArgumentError.value(style, 'style');
    }
  }
}

String _km(double km) =>
    km == km.truncateToDouble() ? km.toStringAsFixed(0) : km.toStringAsFixed(1);

String _summary(AssistCourse course) =>
    '{0} 个动作 · {1}'.trArgs([course.steps.length, formatDuration(course.total)]);

String _taskName(ThemeLayoutData data) =>
    data.todayTask?.title.tr ?? '今日无训练安排'.tr;

String _weekDistance(ThemeLayoutData data) =>
    '${data.weekKm.toStringAsFixed(1)} / ${_km(data.goalKm)} km';

String _shortDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatMediumDate(date);

Future<void> _openTask(BuildContext context, Widget page) =>
    Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => page));

class _TaskHeading extends StatelessWidget {
  const _TaskHeading(this.title, this.date);
  final String title;
  final DateTime date;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: titleStyle(context.colors)),
        ),
        Text(
          _shortDate(context, date),
          style: TextStyle(color: context.colors.textSecondary),
        ),
      ],
    ),
  );
}

class _TaskAction extends StatelessWidget {
  const _TaskAction(
    this.title,
    this.onTap, {
    this.subtitle,
    this.icon = Icons.chevron_right,
  });
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      children: [
        MergeSemantics(
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppLayout.touchTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: titleStyle(c, size: 17)),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(icon, size: 19, color: c.actionForeground),
                  ],
                ),
              ),
            ),
          ),
        ),
        Divider(height: 1, color: c.divider),
      ],
    );
  }
}

class _CourseStart extends StatelessWidget {
  const _CourseStart(this.course, this.actions);
  final AssistCourse course;
  final ThemeLayoutActions actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FilledButton.icon(
      onPressed: () => actions.openCourse(course),
      style: FilledButton.styleFrom(
        backgroundColor: c.buttonFill,
        foregroundColor: c.onButtonFill,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(c.startRadius),
        ),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 13),
      ),
      icon: const Icon(Icons.play_arrow, size: 18),
      label: Text('开始课程'.tr, textAlign: TextAlign.center),
    );
  }
}

/// Secondary task routes keep a natural-height heading at large text scales.
class _TaskPage extends StatelessWidget {
  const _TaskPage(this.title, this.child);
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageSafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 10),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: BackButton(
                color: context.colors.actionForeground,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Semantics(
                    header: true,
                    child: Text(title, style: titleStyle(context.colors)),
                  ),
                ),
                child,
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
