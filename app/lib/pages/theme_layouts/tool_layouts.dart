import 'package:flutter/material.dart';

import '../../core/calendar.dart';
import '../../core/i18n.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../core/theme_controller.dart';
import '../../services/courses.dart';
import 'theme_layout_data.dart';

/// Distance and preparation lead the clay track. The metro board instead
/// puts two destinations first and separates the weekly review below them.
class ToolLayouts extends StatelessWidget {
  const ToolLayouts({
    super.key,
    required this.style,
    required this.data,
    required this.actions,
  }) : assert(style == AppThemeStyle.clay || style == AppThemeStyle.metro);

  final AppThemeStyle style;
  final ThemeLayoutData data;
  final ThemeLayoutActions actions;

  @override
  Widget build(BuildContext context) {
    final clay = style == AppThemeStyle.clay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            clay ? '本周进度'.tr : '训练导航'.tr,
            style: titleStyle(context.colors, size: 30),
          ),
        ),
        const SizedBox(height: 16),
        if (clay)
          _ClayTrack(data: data, actions: actions)
        else
          _MetroBoard(data: data, actions: actions),
      ],
    );
  }
}

String _km(double km) =>
    km.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

String _goalPercent(ThemeLayoutData data) {
  final percent = 100 * data.weekKm / data.goalKm;
  return data.goalKm > 0 && percent.isFinite ? '${percent.round()}%' : '—';
}

String _runCount(int count) => count == 1 ? '1 次'.tr : '{0} 次'.trArgs([count]);

String _todayTraining(ThemeLayoutData data) {
  final task = data.todayTask;
  if (task == null) return '查看训练安排'.tr;
  final distance = task.isRun ? ' ${_km(task.km)} km' : '';
  return '今日 · {0}'.trArgs(['${task.title.tr}$distance']);
}

class _ClayTrack extends StatelessWidget {
  const _ClayTrack({required this.data, required this.actions});

  final ThemeLayoutData data;
  final ThemeLayoutActions actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hasGoal = data.goalKm > 0;
    final courseDetails = '{0} 个动作 · {1}'.trArgs([
      warmupCourse.steps.length,
      formatDuration(warmupCourse.total),
    ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ToolButton(
          key: const ValueKey('tool-clay-goal'),
          onTap: actions.editGoal,
          color: c.surface,
          shape: StadiumBorder(side: BorderSide(color: c.accent, width: 4)),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: StadiumBorder(side: BorderSide(color: c.accent)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                  decoration: ShapeDecoration(
                    shape: StadiumBorder(
                      side: BorderSide(color: c.accentStroke),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '周里程目标'.tr,
                        textAlign: TextAlign.center,
                        style: appTextStyle(c, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 3),
                      _Readout(text: _goalPercent(data), size: 64),
                      const SizedBox(height: 3),
                      Text(
                        hasGoal
                            ? '${_km(data.weekKm)} / ${Prefs.formatGoal(data.goalKm)} km'
                            : '设置周目标'.tr,
                        textAlign: TextAlign.center,
                        style: appTextStyle(c, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text('跑前准备'.tr, style: sectionStyle(c, size: 16)),
        ),
        const SizedBox(height: 8),
        _ToolButton(
          key: const ValueKey('tool-clay-warmup'),
          color: c.surface,
          onTap: () => actions.openCourse(warmupCourse),
          hint: '开始课程'.tr,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Image.asset(
                  'assets/exercises/course_jog_in_place.webp',
                  width: 74,
                  height: 78,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        warmupCourse.title.tr,
                        style: sectionStyle(c, size: 16),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        courseDetails,
                        style: appTextStyle(c, color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _ClayRow(
          key: const ValueKey('tool-clay-calendar'),
          title: '训练日历'.tr,
          value: _todayTraining(data),
          onTap: actions.openTraining,
        ),
        _ClayRow(
          key: const ValueKey('tool-clay-stats'),
          title: '跑步统计'.tr,
          value: _runCount(data.runs.length),
          onTap: actions.openStats,
        ),
      ],
    );
  }
}

class _ClayRow extends StatelessWidget {
  const _ClayRow({
    super.key,
    required this.title,
    required this.value,
    required this.onTap,
  });

  final String title, value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = Text(title, style: sectionStyle(c, size: 16));
    final detail = Text(value, style: appTextStyle(c, color: c.textSecondary));
    return _ToolButton(
      color: Colors.transparent,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.stroke)),
        ),
        child: Row(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stacked =
                      constraints.maxWidth <
                      270 * MediaQuery.textScalerOf(context).scale(1);
                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [name, const SizedBox(height: 4), detail],
                    );
                  }
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: name),
                      const SizedBox(width: 10),
                      Flexible(child: detail),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, size: 18, color: c.actionForeground),
          ],
        ),
      ),
    );
  }
}

class _MetroBoard extends StatelessWidget {
  const _MetroBoard({required this.data, required this.actions});

  final ThemeLayoutData data;
  final ThemeLayoutActions actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dates = MaterialLocalizations.of(context);
    final weekStart = data.weekStart;
    final weekRange =
        '${dates.formatShortMonthDay(weekStart)} – ${dates.formatShortMonthDay(Calendar.addDays(weekStart, 6))}';
    final goal = _ReviewTile(
      key: const ValueKey('tool-metro-goal'),
      title: '周目标'.tr,
      reading: _goalPercent(data),
      detail: data.goalKm > 0
          ? '已跑 {0} / {1} km'.trArgs([
              _km(data.weekKm),
              Prefs.formatGoal(data.goalKm),
            ])
          : '设置周目标'.tr,
      onTap: actions.editGoal,
    );
    final stats = _ReviewTile(
      key: const ValueKey('tool-metro-stats'),
      title: '跑步统计'.tr,
      reading: _runCount(data.runs.length),
      detail: '累计 {0} 分钟'.trArgs([(data.weekSeconds / 60).round()]),
      onTap: actions.openStats,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: c.heroA,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BoardHeader(
                title: '训练前'.tr,
                date: dates.formatMediumDate(data.today),
                onBlue: true,
              ),
              _Destination(
                key: const ValueKey('tool-metro-calendar'),
                first: true,
                title: '训练日历'.tr,
                detail: _todayTraining(data),
                onTap: actions.openTraining,
              ),
              _Destination(
                key: const ValueKey('tool-metro-courses'),
                first: false,
                title: '跑步课程'.tr,
                detail: '跑前热身 / 跑后拉伸'.tr,
                onTap: actions.openCourses,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ColoredBox(
          color: c.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Divider(color: c.textPrimary, height: 2, thickness: 2),
              _BoardHeader(title: '本周回顾'.tr, date: weekRange),
              Divider(color: c.stroke, height: 1),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth <
                      290 * MediaQuery.textScalerOf(context).scale(1)) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        goal,
                        Divider(color: c.stroke, height: 1),
                        stats,
                      ],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: goal),
                        VerticalDivider(color: c.stroke, width: 1),
                        Expanded(child: stats),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BoardHeader extends StatelessWidget {
  const _BoardHeader({
    required this.title,
    required this.date,
    this.onBlue = false,
  });

  final String title, date;
  final bool onBlue;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 4,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: sectionStyle(
                c,
                size: 14,
                color: onBlue ? c.heroInk : c.textPrimary,
              ),
            ),
          ),
          Text(
            date,
            style: appTextStyle(
              c,
              fontSize: 13,
              color: onBlue ? c.heroMuted : c.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({
    super.key,
    required this.first,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final bool first;
  final String title, detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _ToolButton(
      color: c.heroA,
      onTap: onTap,
      child: Stack(
        children: [
          Positioned(
            left: 17,
            top: 0,
            bottom: 0,
            width: 15,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: first
                      ? Alignment.bottomCenter
                      : Alignment.topCenter,
                  child: FractionallySizedBox(
                    heightFactor: .5,
                    child: Container(width: 3, color: c.heroMuted),
                  ),
                ),
                Container(
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.heroA,
                    border: Border.all(color: c.heroMuted, width: 3),
                  ),
                ),
              ],
            ),
          ),
          Container(
            constraints: const BoxConstraints(minHeight: 90),
            margin: const EdgeInsets.only(left: 45, right: 14),
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: first
                ? BoxDecoration(
                    border: Border(bottom: BorderSide(color: c.heroTrack!)),
                  )
                : null,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: titleStyle(c, size: 27, color: c.heroInk),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        detail,
                        style: appTextStyle(
                          c,
                          fontSize: 13,
                          color: c.heroMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 7),
                Icon(Icons.north_east_rounded, size: 32, color: c.heroMuted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({
    super.key,
    required this.title,
    required this.reading,
    required this.detail,
    required this.onTap,
  });

  final String title, reading, detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _ToolButton(
      color: c.surface,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: sectionStyle(c, size: 16))),
                Icon(
                  Icons.north_east_rounded,
                  size: 16,
                  color: c.actionForeground,
                ),
              ],
            ),
            const SizedBox(height: 6),
            _Readout(text: reading, size: 48),
            const SizedBox(height: 5),
            Text(
              detail,
              style: appTextStyle(c, fontSize: 13, color: c.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({required this.text, required this.size});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final digits = RegExp(r'^\d+').stringMatch(text) ?? text;
    final unit = text.substring(digits.length);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: digits,
              style: displayNumberStyle(
                c,
                size: size,
                color: c.actionForeground,
              ),
            ),
            if (unit.isNotEmpty)
              TextSpan(
                text: unit,
                style: numberStyle(
                  c,
                  size: size * .43,
                  color: c.actionForeground,
                ),
              ),
          ],
        ),
        semanticsLabel: text,
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    super.key,
    required this.color,
    required this.onTap,
    required this.child,
    this.shape,
    this.hint,
  });

  final Color color;
  final VoidCallback onTap;
  final Widget child;
  final ShapeBorder? shape;
  final String? hint;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      hint: hint,
      child: Material(
        color: color,
        shape: shape,
        child: InkWell(customBorder: shape, onTap: onTap, child: child),
      ),
    ),
  );
}
