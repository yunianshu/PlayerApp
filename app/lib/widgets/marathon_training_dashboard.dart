import 'package:flutter/material.dart';

import '../core/calendar.dart';
import '../core/theme.dart';
import '../core/training_plan_style.dart';
import '../services/marathon_training_service.dart';
import '../services/training_distance_series.dart';
import '../services/training_run_results.dart';
import 'training_completion_toggle.dart';
import 'training_month_calendar.dart';
import 'training_day_pager.dart';
import 'training_distance_chart.dart';
import 'training_week_chart.dart';

/// A session-first training view. All workout content remains available, including
/// on narrow screens and with large text; motion is only a response to input.
class MarathonTrainingDashboard extends StatefulWidget {
  const MarathonTrainingDashboard({
    super.key,
    required this.tasks,
    required this.completed,
    required this.runsByDate,
    required this.feedback,
    required this.reminderEnabled,
    required this.reminderHour,
    required this.reminderMinute,
    required this.onComplete,
    required this.onFeedback,
    required this.onAiReview,
    required this.onAiSettings,
    required this.onSuggestAdjustments,
    required this.onReminderChanged,
    required this.onReminderTime,
    this.aiBusy = false,
    this.reminderBusy = false,
    this.runsLoading = false,
    this.runsError = false,
    this.onRetryRuns,
    this.usesDailySummary = false,
    this.now,
    this.planName = '厦门马拉松',
    this.goalSummary = '目标先按 5 小时 15 分评估',
  });

  final List<TrainingTask> tasks;
  final Set<String> completed;
  final Map<String, double> runsByDate;
  final Map<String, Map<String, int>> feedback;
  final bool reminderEnabled;
  final int reminderHour, reminderMinute;
  final Future<void> Function(TrainingTask task, bool completed) onComplete;
  final ValueChanged<TrainingTask> onFeedback;
  final VoidCallback onAiReview, onAiSettings, onSuggestAdjustments;
  final ValueChanged<bool> onReminderChanged;
  final VoidCallback onReminderTime;
  final bool aiBusy, reminderBusy, usesDailySummary;
  final bool runsLoading, runsError;
  final VoidCallback? onRetryRuns;
  final DateTime? now;
  final String planName, goalSummary;

  @override
  State<MarathonTrainingDashboard> createState() =>
      _MarathonTrainingDashboardState();
}

class _MarathonTrainingDashboardState extends State<MarathonTrainingDashboard> {
  String? _selectedDate;
  int _calendarReset = 0;
  final Set<String> _expandedDates = {};
  final Set<String> _savingDates = {};
  final Set<String> _collapsedNotes = {};
  bool _initializedTodayExpansion = false;

  DateTime get _now => widget.now ?? DateTime.now();
  String get _today => _dateKey(_now);
  Duration get _motion => MediaQuery.of(context).disableAnimations
      ? Duration.zero
      : const Duration(milliseconds: 240);

  static String _dateKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  static DateTime _day(String date) => DateTime.parse(date);
  static DateTime _monday(DateTime date) =>
      DateTime(date.year, date.month, date.day - date.weekday + 1);
  static String _km(double km) =>
      km.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  static String _pace(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  static String _weekday(DateTime date) =>
      const ['周一', '周二', '周三', '周四', '周五', '周六', '周日'][date.weekday - 1];

  List<TrainingTask> get _sortedTasks =>
      [...widget.tasks]..sort((a, b) => a.date.compareTo(b.date));

  TrainingRunResult _result(TrainingTask task) => TrainingRunResults.forTask(
    task,
    actualKm: widget.runsByDate[task.date],
    manuallyCompleted: widget.completed.contains(task.date),
  );

  @override
  void initState() {
    super.initState();
    _initializeTodayExpansion();
  }

  @override
  void didUpdateWidget(covariant MarathonTrainingDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _initializeTodayExpansion();
  }

  // Apply the default only once, after tasks arrive. Later rebuilds, theme
  // changes, completion saves and navigation must preserve the user's choice.
  void _initializeTodayExpansion() {
    if (_initializedTodayExpansion || widget.tasks.isEmpty) return;
    _initializedTodayExpansion = true;
    if (widget.tasks.any((task) => task.date == _today)) {
      _expandedDates.add(_today);
    }
  }

  void _select(TrainingTask task) {
    setState(() => _selectedDate = task.date);
  }

  Future<void> _complete(TrainingTask task) async {
    if (_savingDates.isNotEmpty) return;
    setState(() => _savingDates.add(task.date));
    try {
      await widget.onComplete(task, !widget.completed.contains(task.date));
    } finally {
      if (mounted) setState(() => _savingDates.remove(task.date));
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = TrainingPlanAppearance.of(context);
    final colors = TrainingPlanInk.of(context);
    final appPalette = context.colors;
    final p = style == TrainingPlanStyle.readout ? AppPalette.dark : appPalette;
    final tasks = _sortedTasks;
    if (tasks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            '暂无训练任务，请先选择或导入训练计划。',
            style: appTextStyle(p, height: 1.6),
          ),
        ),
      );
    }
    final today = _today;
    final first = tasks.first.date, last = tasks.last.date;
    final todayInPlan =
        today.compareTo(first) >= 0 && today.compareTo(last) <= 0;
    final requestedDate = _selectedDate ?? today;
    final selectedDate = requestedDate.compareTo(first) < 0
        ? first
        : requestedDate.compareTo(last) > 0
        ? last
        : requestedDate;
    final byDate = {for (final task in tasks) task.date: task};
    final selected = byDate[selectedDate];
    final todayTask = byDate[today];
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    final monday = _monday(_day(selectedDate));
    final weekTasks = tasks
        .where((task) => _monday(_day(task.date)) == monday)
        .toList();
    final completed = tasks.where((task) => _result(task).isComplete).length;
    final completedWeek = weekTasks
        .where((task) => _result(task).isComplete)
        .length;

    final sideInset = portrait && MediaQuery.sizeOf(context).width >= 345
        ? 22.0
        : 16.0;
    final topInset = portrait
        ? (MediaQuery.sizeOf(context).height <= 720 ? 8.0 : 18.0)
        : 4.0;
    Widget dashboard(double viewportHeight) => ListView(
      key: const ValueKey('training-dashboard-scroll'),
      padding: EdgeInsets.fromLTRB(sideInset, topInset, sideInset, 32),
      children: [
        if (portrait) ...[
          TrainingDayPager(
            key: const ValueKey('training-primary-session'),
            firstDate: _day(tasks.first.date),
            lastDate: _day(tasks.last.date),
            selectedDate: _day(selectedDate),
            onDate: (date) => setState(() => _selectedDate = _dateKey(date)),
            builder: (date) {
              final key = _dateKey(date);
              final task = byDate[key];
              final heading = _dayHeading(
                key,
                style,
                colors,
                first,
                last,
                currentPage: key == selectedDate,
                todayInPlan: todayInPlan,
              );
              if (task != null) {
                return _sessionCard(
                  task,
                  heading: heading,
                  minimumHeight: key == today && _result(task).isRunningTask
                      ? (viewportHeight - topInset - 10)
                            .clamp(0.0, 850.0)
                            .toDouble()
                      : 0,
                  weekSummary:
                      style == TrainingPlanStyle.rhythm && key == selectedDate
                      ? _weekSummary(weekTasks, monday, style, colors)
                      : null,
                  next: byDate[_dateKey(Calendar.addDays(date, 1))],
                );
              }
              return Column(
                children: [
                  heading,
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 44),
                    child: Column(
                      children: [
                        Icon(
                          Icons.event_available_outlined,
                          color: colors.muted,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          key == today ? '今日无训练安排' : '$key 无训练安排',
                          style: TextStyle(color: colors.ink),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '可滑动查看相邻日期',
                          style: TextStyle(color: colors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (style != TrainingPlanStyle.rhythm || selected == null)
                _weekSummary(weekTasks, monday, style, colors),
              if (selected != null) _sessionRecord(selected, colors),
              const SizedBox(height: 18),
              _planHeader(p, tasks, completed),
            ],
          ),
        ] else ...[
          _planHeader(p, tasks, completed),
          const SizedBox(height: 8),
          if (todayInPlan) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: p.inverseSurface,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Text(
                todayTask == null
                    ? '今日无训练安排'
                    : '今日训练 · ${todayTask.title}${todayTask.isRun ? '  ${_km(todayTask.km)} km' : ''}',
                style: appTextStyle(
                  p,
                  color: p.onInverse,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          ColoredBox(
            color: appPalette.bg,
            child: TrainingMonthCalendar(
              resetRevision: _calendarReset,
              tasks: tasks,
              completed: widget.completed,
              runsByDate: widget.runsByDate,
              selectedDate: selectedDate,
              today: _today,
              onSelect: _select,
              onToday: !todayInPlan
                  ? null
                  : () {
                      setState(() {
                        _selectedDate = today;
                        _calendarReset++;
                      });
                    },
            ),
          ),
          const SizedBox(height: 16),
          AnimatedSize(
            key: const ValueKey('training-primary-session'),
            duration: _motion,
            child: selected != null
                ? _sessionCard(selected)
                : Text(
                    selectedDate == today ? '今日无训练安排' : '$selectedDate 无训练安排',
                    style: appTextStyle(p),
                  ),
          ),
          _weekSummary(weekTasks, monday, style, colors),
          if (selected != null) _sessionRecord(selected, colors),
        ],
        const SizedBox(height: 24),
        TrainingDistanceChart(
          tasks: tasks,
          runsByDate: widget.runsByDate,
          selectedDate: _day(selectedDate),
          now: _now,
          runsLoading: widget.runsLoading,
          runsError: widget.runsError,
          onRetry: widget.onRetryRuns,
        ),
        const SizedBox(height: 24),
        _coachPanel(p),
        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(
              child: Text(
                '本周一览',
                style: appTextStyle(
                  p,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              '$completedWeek / ${weekTasks.length} 已完成',
              style: appTextStyle(p, fontSize: 12, color: p.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '本周计划跑步 ${TrainingRunResults.plannedRunDays(weekTasks)} 天（不含力量/休息/比赛）。点选日期查看详情。',
          style: appTextStyle(p, fontSize: 12, color: p.textSecondary),
        ),
        const SizedBox(height: 14),
        ...weekTasks.map(
          (task) => _weekRow(p, task, task.date == selectedDate),
        ),
        const SizedBox(height: 20),
        _reminderPanel(p),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.health_and_safety_outlined,
              size: 16,
              color: p.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '疼痛持续或加重时停止训练。未完成的公里数不补跑，调整计划前会再次确认。',
                style: appTextStyle(
                  p,
                  fontSize: 12,
                  color: p.textSecondary,
                  height: 1.6,
                ),
              ),
            ),
          ],
        ),
      ],
    );
    // The calendar and day pager have different scroll extents. A fresh
    // viewport on rotation keeps the previous layout's offsets out of the new one.
    return KeyedSubtree(
      key: ValueKey(portrait),
      child: ColoredBox(
        color: style == TrainingPlanStyle.readout
            ? colors.canvas
            : colors.paper,
        child: LayoutBuilder(
          builder: (context, bounds) => dashboard(bounds.maxHeight),
        ),
      ),
    );
  }

  void _moveDay(String from, int offset) {
    final date = _day(from);
    setState(
      () => _selectedDate = _dateKey(
        DateTime(date.year, date.month, date.day + offset),
      ),
    );
  }

  Widget _planHeader(AppPalette p, List<TrainingTask> tasks, int completed) {
    final race = tasks.where((task) => task.type == 'RACE').lastOrNull;
    final raceDate = race == null ? null : _day(race.date);
    final days = raceDate
        ?.difference(DateTime(_now.year, _now.month, _now.day))
        .inDays;
    final progress = completed / tasks.length;
    if (MediaQuery.orientationOf(context) == Orientation.landscape) {
      return Row(
        key: const ValueKey('training-countdown-header'),
        children: [
          Expanded(
            child: Text(
              widget.planName,
              style: appTextStyle(p, fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          if (days != null && days >= 0)
            Text(
              '$days 天后出发',
              style: appTextStyle(p, fontSize: 18, fontWeight: FontWeight.w700),
            ),
        ],
      );
    }
    return Column(
      key: const ValueKey('training-countdown-header'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.planName,
                    style: appTextStyle(
                      p,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    raceDate == null
                        ? '循序渐进，稳稳向前'
                        : '${raceDate.year}.${raceDate.month.toString().padLeft(2, '0')}.${raceDate.day.toString().padLeft(2, '0')}  比赛日',
                    style: appTextStyle(
                      p,
                      fontSize: 13,
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (days != null && days >= 0)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('$days', style: displayNumberStyle(p, size: 40)),
                  const SizedBox(height: 5),
                  Text(
                    '天后出发',
                    style: appTextStyle(
                      p,
                      fontSize: 11,
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                '备赛进度',
                style: appTextStyle(
                  p,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '$completed / ${tasks.length} 天',
              style: appTextStyle(p, fontSize: 12, color: p.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 9),
        TweenAnimationBuilder<double>(
          duration: _motion,
          curve: Curves.easeOutCubic,
          tween: Tween(end: progress),
          builder: (context, value, child) => ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 5,
              color: p.isEditorial ? p.textPrimary : p.accent,
              backgroundColor: p.stroke,
              semanticsLabel: '训练计划完成进度，已完成 $completed / ${tasks.length} 天',
            ),
          ),
        ),
        const SizedBox(height: 9),
        Text(
          widget.goalSummary,
          style: appTextStyle(p, fontSize: 11, color: p.textSecondary),
        ),
      ],
    );
  }

  Widget _sessionCard(
    TrainingTask task, {
    Widget? heading,
    double minimumHeight = 0,
    Widget? weekSummary,
    TrainingTask? next,
  }) {
    final style = TrainingPlanAppearance.of(context);
    final colors = TrainingPlanInk.of(context);
    final result = _result(task);
    final saving = _savingDates.contains(task.date);
    final autoOnly = result.distanceCompleted && !result.manuallyCompleted;
    final journal = style == TrainingPlanStyle.journal;
    final readout = style == TrainingPlanStyle.readout;
    final radius = BorderRadius.circular(journal || readout ? 4 : 10);
    final buttonColor = journal ? colors.ink : colors.accent;
    final onButton = journal ? colors.paper : colors.onAccent;
    final notesOpen = !_collapsedNotes.contains(task.date);
    return ConstrainedBox(
      key: ValueKey('training-session-${task.date}'),
      constraints: BoxConstraints(minHeight: minimumHeight),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (heading != null)
                heading
              else
                Text(
                  task.date == _today ? '今日训练' : '所选训练',
                  style: TextStyle(
                    color: colors.accent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              _sessionHero(task, style, colors),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Divider(color: colors.line, height: 22),
              if (style == TrainingPlanStyle.rhythm)
                InkWell(
                  onTap: () => setState(() {
                    if (notesOpen) {
                      _collapsedNotes.add(task.date);
                    } else {
                      _collapsedNotes.remove(task.date);
                    }
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '训练说明',
                            style: TextStyle(
                              color: colors.ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Icon(
                          notesOpen ? Icons.expand_less : Icons.expand_more,
                          size: 18,
                          color: colors.muted,
                        ),
                      ],
                    ),
                  ),
                )
              else
                Text(
                  '训练说明',
                  style: TextStyle(
                    color: colors.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (notesOpen || style != TrainingPlanStyle.rhythm) ...[
                const SizedBox(height: 5),
                Text(
                  task.notes.isEmpty ? '本日未填写训练说明。' : task.notes,
                  key: ValueKey('training-full-notes-${task.date}'),
                  style: TextStyle(
                    color: colors.ink,
                    fontSize: journal ? 19 : 16,
                    height: 1.5,
                    fontFamily: journal ? 'Training Journal Kai' : null,
                    fontFamilyFallback: const ['Noto Sans SC'],
                  ),
                ),
              ],
              const SizedBox(height: 13),
            ],
          ),
          FilledButton.icon(
            key: ValueKey('training-complete-${task.date}'),
            onPressed: _savingDates.isNotEmpty || autoOnly
                ? null
                : () => _complete(task),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 46),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              foregroundColor: style == TrainingPlanStyle.rhythm
                  ? colors.accent
                  : onButton,
              backgroundColor: style == TrainingPlanStyle.rhythm
                  ? colors.paper
                  : buttonColor,
              disabledBackgroundColor: colors.line,
              disabledForegroundColor: colors.ink,
              side: style == TrainingPlanStyle.rhythm
                  ? BorderSide(color: colors.accent)
                  : null,
              shape: RoundedRectangleBorder(borderRadius: radius),
            ),
            icon: Icon(
              saving
                  ? Icons.hourglass_top_rounded
                  : result.isComplete
                  ? Icons.check_circle_rounded
                  : Icons.check_circle_outline,
              size: 18,
            ),
            label: Text(
              saving
                  ? '正在保存…'
                  : result.manuallyCompleted
                  ? '已手动完成 · 点击撤销'
                  : autoOnly
                  ? '跑步距离已自动达标'
                  : '手动标记为已完成',
            ),
          ),
          if (next != null && (readout || journal))
            _nextSession(next, task.date == _today, style, colors),
          if (weekSummary != null) weekSummary,
        ],
      ),
    );
  }

  Widget _nextSession(
    TrainingTask next,
    bool today,
    TrainingPlanStyle style,
    TrainingPlanInk colors,
  ) {
    final day = _day(next.date);
    final journal = style == TrainingPlanStyle.journal;
    final title = Text(
      today ? '明日安排' : '次日安排',
      style: TextStyle(
        color: colors.ink,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
    return Padding(
      padding: EdgeInsets.only(top: journal ? 18 : 7),
      child: InkWell(
        onTap: () => _select(next),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (journal) ...[Divider(height: 14, color: colors.ink), title],
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  if (journal)
                    Text(
                      '${day.month}.${day.day}  ',
                      style: TextStyle(color: colors.ink, fontSize: 15),
                    )
                  else
                    title,
                  if (!journal) const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      next.title,
                      textAlign: journal ? TextAlign.left : TextAlign.right,
                      style: TextStyle(
                        color: colors.ink,
                        fontSize: journal ? 18 : 14,
                        fontFamily: journal ? 'Training Journal Kai' : null,
                        fontFamilyFallback: const ['Noto Sans SC'],
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: colors.muted, size: 17),
                ],
              ),
            ),
            Divider(color: colors.line, height: 1),
          ],
        ),
      ),
    );
  }

  Widget _dayHeading(
    String date,
    TrainingPlanStyle style,
    TrainingPlanInk colors,
    String first,
    String last, {
    required bool currentPage,
    required bool todayInPlan,
  }) {
    final day = _day(date);
    final rhythm = style == TrainingPlanStyle.rhythm,
        journal = style == TrainingPlanStyle.journal;
    final picked = _selectedDate != null || date == first || date == last;
    const numerals = '零一二三四五六七八九';
    final year = day.year
        .toString()
        .split('')
        .map((digit) => numerals[int.parse(digit)])
        .join();
    const months = [
      '一',
      '二',
      '三',
      '四',
      '五',
      '六',
      '七',
      '八',
      '九',
      '十',
      '十一',
      '十二',
    ];
    final compactDate = journal
        ? '$year年  ${months[day.month - 1]}月'
        : '${day.month}.${day.day} ${_weekday(day)}';
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (style == TrainingPlanStyle.readout) ...[
          Icon(Icons.circle, color: colors.accent, size: 8),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            date == _today ? '今日训练' : '所选训练',
            style: TextStyle(
              color: style == TrainingPlanStyle.readout
                  ? colors.accent
                  : colors.ink,
              fontWeight: FontWeight.w800,
              fontSize: rhythm ? 26 : 14,
            ),
          ),
        ),
      ],
    );
    IconButton arrow(
      String label,
      IconData icon,
      VoidCallback? onPressed, {
      Key? key,
    }) => IconButton(
      key: key,
      tooltip: label,
      onPressed: onPressed,
      color: colors.muted,
      disabledColor: colors.line,
      iconSize: 16,
      constraints: const BoxConstraints(minWidth: 37, minHeight: 46),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon),
    );
    final dateControls = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.end,
      children: [
        arrow(
          '前一天',
          Icons.chevron_left_rounded,
          date == first ? null : () => _moveDay(date, -1),
        ),
        TextButton(
          key: currentPage ? const ValueKey('training-date-picker') : null,
          style: TextButton.styleFrom(
            foregroundColor: colors.muted,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            minimumSize: const Size(0, 42),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () async {
            final chosen = await showDatePicker(
              context: context,
              initialDate: day,
              firstDate: _day(first),
              lastDate: _day(last),
            );
            if (chosen != null && mounted) {
              setState(() => _selectedDate = _dateKey(chosen));
            }
          },
          child: Text(
            picked ? '$date ${_weekday(day)}' : compactDate,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        if (todayInPlan && date != _today)
          arrow(
            '回到今天',
            Icons.today_outlined,
            () => setState(() => _selectedDate = _today),
            key: currentPage ? const ValueKey('training-return-today') : null,
          ),
        arrow(
          '后一天',
          Icons.chevron_right_rounded,
          date == last ? null : () => _moveDay(date, 1),
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: rhythm ? 12 : 0),
      child: LayoutBuilder(
        builder: (context, bounds) {
          if (MediaQuery.textScalerOf(context).scale(14) > 20 ||
              bounds.maxWidth < 285) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [heading, dateControls],
            );
          }
          return Row(
            children: [
              Expanded(child: heading),
              dateControls,
            ],
          );
        },
      ),
    );
  }

  Widget _sessionHero(
    TrainingTask task,
    TrainingPlanStyle style,
    TrainingPlanInk colors,
  ) {
    final day = _day(task.date);
    final journal = style == TrainingPlanStyle.journal;
    final readout = style == TrainingPlanStyle.readout;
    final run = _result(task).isRunningTask;
    final fast = task.easyPace, slow = task.slowPace;
    final pace = fast == null && slow == null
        ? null
        : fast != null && slow != null && slow != fast
        ? '${_pace(fast)}–${_pace(slow)}'
        : _pace((fast ?? slow)!);
    final ink = colors.onHero;
    final km = readout && task.km == double.parse(task.km.toStringAsFixed(2))
        ? task.km.toStringAsFixed(2)
        : _km(task.km);
    final title = Text(
      task.title,
      style: TextStyle(
        color: ink,
        fontSize: readout
            ? 38
            : journal
            ? 33
            : 32,
        fontWeight: FontWeight.w800,
        height: 1.28,
        fontFamily: journal ? 'Training Journal Kai' : null,
        fontFamilyFallback: const ['Noto Sans SC'],
      ),
    );
    final distance = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: km,
            style: TextStyle(
              fontFamily: readout || journal ? 'Barlow Condensed' : 'Inter',
              fontWeight: FontWeight.w700,
              fontSize: readout
                  ? 100
                  : journal
                  ? 33
                  : 48,
              height: 1.06,
            ),
          ),
          TextSpan(
            text: ' km',
            style: TextStyle(
              fontFamily: readout ? 'Barlow Condensed' : null,
              fontSize: readout ? 24 : 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      style: TextStyle(color: readout ? colors.accent : ink),
    );
    Widget field(String label, Widget value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: readout ? colors.muted : ink, fontSize: 12),
        ),
        const SizedBox(height: 3),
        value,
      ],
    );
    final paceValue = pace == null
        ? null
        : Text(
            pace,
            style: TextStyle(
              color: ink,
              fontSize: readout
                  ? 34
                  : journal
                  ? 30
                  : 24,
              height: 1.22,
              fontWeight: FontWeight.w700,
              fontFamily: readout || journal ? 'Barlow Condensed' : 'Inter',
            ),
          );
    final distanceField = run
        ? field(
            readout
                ? '目标距离'
                : journal
                ? '计划里程'
                : '计划距离',
            distance,
          )
        : null;
    final paceField = paceValue == null
        ? null
        : field(
            readout
                ? '建议配速'
                : journal
                ? '目标配速'
                : '建议配速 / km',
            readout || journal
                ? Wrap(
                    spacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      paceValue,
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          readout ? '分 / 公里' : '/km',
                          style: TextStyle(color: ink, fontSize: 13),
                        ),
                      ),
                    ],
                  )
                : paceValue,
          );
    if (readout) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              if (run && MediaQuery.textScalerOf(context).scale(16) < 22)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: 120,
                  child: ExcludeSemantics(
                    child: CustomPaint(
                      painter: _TrackPainter(const Color(0x88889964)),
                    ),
                  ),
                ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  if (distanceField != null) ...[
                    const SizedBox(height: 10),
                    distanceField,
                  ],
                ],
              ),
            ],
          ),
          if (run && task.km > 0) ...[
            const SizedBox(height: 5),
            _DistanceRuler(
              km: task.km,
              ink: colors.muted,
              accent: colors.accent,
            ),
          ],
          if (paceField != null) ...[
            Divider(color: colors.line, height: 26),
            paceField,
          ],
          if (fast != null && slow != null && slow > fast) ...[
            const SizedBox(height: 5),
            _PaceScale(
              fast: fast,
              slow: slow,
              ink: colors.muted,
              accent: colors.accent,
            ),
          ],
        ],
      );
    }
    final fields = LayoutBuilder(
      builder: (context, bounds) {
        final metrics = [
          if (distanceField != null) distanceField,
          if (paceField != null) paceField,
        ];
        if (metrics.length < 2 ||
            MediaQuery.textScalerOf(context).scale(16) > 22 ||
            bounds.maxWidth < 240) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final metric in metrics)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: metric,
                ),
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(flex: 4, child: distanceField!),
              if (journal)
                VerticalDivider(width: 18, thickness: 1, color: colors.line),
              Expanded(flex: 6, child: paceField!),
            ],
          ),
        );
      },
    );
    if (journal) {
      final weekday = const [
        '一',
        '二',
        '三',
        '四',
        '五',
        '六',
        '日',
      ][day.weekday - 1];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 0),
            child: Wrap(
              spacing: 14,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${day.day}',
                  style: TextStyle(
                    color: colors.accent,
                    fontFamily: 'Playfair Display',
                    fontSize: 138,
                    height: 1.04,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -5,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.only(left: 8),
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: colors.line)),
                  ),
                  child: Text(
                    '星\n期\n$weekday',
                    style: TextStyle(
                      color: ink,
                      fontFamily: 'Training Journal Kai',
                      fontFamilyFallback: const ['Noto Sans SC'],
                      fontSize: 16,
                      height: 1.18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          title,
          if (distanceField != null || paceField != null) ...[
            Divider(color: ink, height: 23, thickness: 2),
            fields,
          ],
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(17, 16, 17, 15),
      decoration: BoxDecoration(
        color: colors.hero,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          if (distanceField != null || paceField != null) ...[
            Divider(color: scaleAlpha(ink, .32), height: 20),
            fields,
          ],
        ],
      ),
    );
  }

  Widget _weekSummary(
    List<TrainingTask> weekTasks,
    DateTime monday,
    TrainingPlanStyle style,
    TrainingPlanInk colors,
  ) {
    final series = TrainingDistanceSeries(
      tasks: weekTasks,
      runsByDate: const {},
      now: _now,
    );
    final km = series.days.fold(0.0, (sum, day) => sum + (day.plannedKm ?? 0));
    final sunday = Calendar.addDays(monday, 6);
    final current = monday == Calendar.monday(_now);
    final distance = _km(km);
    return Padding(
      key: const ValueKey('training-selected-week-summary'),
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                '${current ? '本周' : '该周'}${style == TrainingPlanStyle.rhythm ? '' : '计划'}跑量',
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$distance km',
                style: TextStyle(
                  color: colors.ink,
                  fontFamily: 'Barlow Condensed',
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (style != TrainingPlanStyle.rhythm)
            Text(
              '${monday.month}月${monday.day}日 — ${sunday.month}月${sunday.day}日',
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
          if (style == TrainingPlanStyle.rhythm) ...[
            const SizedBox(height: 6),
            TrainingWeekChart(tasks: weekTasks, monday: monday, today: _now),
          ],
        ],
      ),
    );
  }

  Widget _sessionRecord(TrainingTask task, TrainingPlanInk colors) {
    final result = _result(task);
    final description = [
      if (widget.runsLoading)
        '正在读取跑步记录…'
      else if (widget.runsError)
        '跑步记录读取失败'
      else ...[
        if (result.actualKm != null) result.statusLabel,
        result.summary,
        if (result.distanceCompleted) '距离达标不代表配速或训练质量已达标。',
      ],
      if (result.manuallyCompleted) '手动完成已保留，跑步距离单独核对。',
    ].join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(color: colors.line, height: 16),
        Text(
          description,
          style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
        ),
        TextButton.icon(
          onPressed: () => widget.onFeedback(task),
          style: TextButton.styleFrom(foregroundColor: colors.ink),
          icon: Icon(
            widget.feedback.containsKey(task.date)
                ? Icons.health_and_safety
                : Icons.monitor_heart_outlined,
            size: 18,
          ),
          label: Text(
            widget.feedback.containsKey(task.date) ? '查看 / 更新训练反馈' : '记录疼痛与疲劳',
          ),
        ),
      ],
    );
  }

  Widget _coachPanel(AppPalette p) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.all(color: p.stroke),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  Icons.auto_awesome_outlined,
                  size: 21,
                  color: p.isEditorial ? p.textPrimary : p.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AI 训练教练',
                      style: appTextStyle(
                        p,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '结合跑量与恢复，审慎调整',
                      style: appTextStyle(
                        p,
                        fontSize: 12,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const ValueKey('training-ai-settings'),
                tooltip: '配置 AI API',
                onPressed: widget.aiBusy ? null : widget.onAiSettings,
                style: IconButton.styleFrom(
                  foregroundColor: p.actionForeground,
                ),
                icon: const Icon(Icons.tune_rounded, size: 21),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: widget.aiBusy ? null : widget.onAiReview,
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.actionForeground,
                ),
                icon: Icon(
                  widget.aiBusy
                      ? Icons.hourglass_top_rounded
                      : Icons.chat_bubble_outline_rounded,
                  size: 16,
                ),
                label: Text(widget.aiBusy ? '分析中…' : 'AI 调整计划'),
              ),
              TextButton.icon(
                onPressed: widget.onSuggestAdjustments,
                style: TextButton.styleFrom(
                  foregroundColor: p.actionForeground,
                ),
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text('本地规则评估 7 天'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '分析前确认发送内容；建议仅供参考。',
            style: appTextStyle(
              p,
              fontSize: 11,
              height: 1.5,
              color: p.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _weekRow(AppPalette p, TrainingTask task, bool selected) {
    final result = _result(task);
    final done = result.isComplete;
    final expanded = _expandedDates.contains(task.date);
    final date = _day(task.date);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AnimatedContainer(
        duration: _motion,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : p.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: selected ? p.accentStroke : p.stroke),
        ),
        child: Material(
          color: Colors.transparent,
          child: Column(
            children: [
              InkWell(
                key: ValueKey('training-week-row-${task.date}'),
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: () => setState(() {
                  _selectedDate = task.date;
                  if (expanded) {
                    _expandedDates.remove(task.date);
                  } else {
                    _expandedDates.add(task.date);
                  }
                }),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 42,
                        child: Column(
                          children: [
                            Text(
                              _weekday(date),
                              style: appTextStyle(
                                p,
                                fontSize: 10,
                                color: p.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${date.day}',
                              style: appTextStyle(
                                p,
                                fontSize: 21,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              task.title,
                              style: appTextStyle(
                                p,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${task.date == _today ? '今天 · ' : ''}${result.statusLabel}\n${result.summary}',
                              style: appTextStyle(
                                p,
                                fontSize: 12,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      AnimatedRotation(
                        turns: expanded ? .5 : 0,
                        duration: _motion,
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 19,
                          color: p.textSecondary,
                        ),
                      ),
                      TrainingCompletionToggle(
                        key: ValueKey('training-week-complete-${task.date}'),
                        value: done,
                        label:
                            '${task.date} ${task.title} ${result.statusLabel}${result.manuallyCompleted ? '，点击撤销手动完成' : ''}',
                        palette: p,
                        busy: _savingDates.contains(task.date),
                        onPressed:
                            _savingDates.isNotEmpty ||
                                (result.distanceCompleted &&
                                    !result.manuallyCompleted)
                            ? null
                            : () => _complete(task),
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedSize(
                duration: _motion,
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: expanded
                    ? Padding(
                        key: ValueKey('training-week-details-${task.date}'),
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Divider(color: p.stroke, height: 1),
                            const SizedBox(height: 12),
                            if (task.easyPace != null) ...[
                              Text(
                                '配速 ${_pace(task.easyPace!)}${task.slowPace == null ? '' : '–${_pace(task.slowPace!)}'}/km',
                                style: appTextStyle(
                                  p,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 7),
                            ],
                            Text(
                              task.notes.isEmpty ? '按计划训练，注意身体反馈。' : task.notes,
                              style: appTextStyle(
                                p,
                                fontSize: 13,
                                color: p.textSecondary,
                                height: 1.7,
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () => widget.onFeedback(task),
                                style: TextButton.styleFrom(
                                  foregroundColor: p.actionForeground,
                                ),
                                icon: const Icon(
                                  Icons.monitor_heart_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  widget.feedback.containsKey(task.date)
                                      ? '更新训练反馈'
                                      : '记录训练反馈',
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _reminderPanel(AppPalette p) {
    final time =
        '${widget.reminderHour.toString().padLeft(2, '0')}:${widget.reminderMinute.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 10, 8),
      decoration: BoxDecoration(
        border: Border.all(color: p.stroke),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_none_rounded,
                size: 22,
                color: p.textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '每日训练提醒',
                  style: appTextStyle(p, fontWeight: FontWeight.w600),
                ),
              ),
              Switch(
                value: widget.reminderEnabled,
                onChanged: widget.reminderBusy
                    ? null
                    : widget.onReminderChanged,
              ),
            ],
          ),
          if (widget.usesDailySummary)
            Padding(
              padding: const EdgeInsets.only(left: 34, right: 6, bottom: 4),
              child: Text(
                '每日提醒打开今日计划，至本期计划结束',
                style: appTextStyle(
                  p,
                  fontSize: 12,
                  height: 1.5,
                  color: p.textSecondary,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: TextButton.icon(
              onPressed: widget.reminderBusy ? null : widget.onReminderTime,
              style: TextButton.styleFrom(foregroundColor: p.actionForeground),
              icon: const Icon(Icons.schedule_rounded, size: 16),
              label: Text('$time  更改时间'),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  const _TrackPainter(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (var i = 0; i < 6; i++) {
      final x = i * 6.0;
      canvas.drawPath(
        Path()
          ..moveTo(size.width * .60 + x, -7)
          ..lineTo(12 + x, size.height * .69)
          ..quadraticBezierTo(
            -7 + x,
            size.height * .96,
            22 + x,
            size.height + 8,
          )
          ..quadraticBezierTo(
            40 + x,
            size.height + 14,
            54 + x,
            size.height * .85,
          )
          ..lineTo(size.width + 20 + x, size.height * .12),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_TrackPainter old) => old.ink != ink;
}

class _DistanceRuler extends StatelessWidget {
  const _DistanceRuler({
    required this.km,
    required this.ink,
    required this.accent,
  });
  final double km;
  final Color ink, accent;
  @override
  Widget build(BuildContext context) {
    final divisions = km <= 10 && km == km.roundToDouble() ? km.toInt() : 4;
    return ExcludeSemantics(
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 7,
            child: CustomPaint(painter: _RulerPainter(divisions, ink)),
          ),
          const SizedBox(height: 1),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i <= divisions; i++)
                Flexible(
                  child: Text(
                    _MarathonTrainingDashboardState._km(km * i / divisions),
                    style: TextStyle(
                      color: i == divisions ? accent : ink,
                      fontSize: 12,
                      fontFamily: 'Barlow Condensed',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  const _RulerPainter(this.divisions, this.ink);
  final int divisions;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = ink
      ..strokeWidth = .65;
    canvas.drawLine(Offset.zero, Offset(size.width, 0), pen);
    for (var i = 0; i <= divisions * 8; i++) {
      final x = size.width * i / (divisions * 8);
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, i % 8 == 0 ? size.height : 3),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.divisions != divisions || old.ink != ink;
}

/// The highlighted section uses seconds per kilometre on a linear scale.
class _PaceScale extends StatelessWidget {
  const _PaceScale({
    required this.fast,
    required this.slow,
    required this.ink,
    required this.accent,
  });
  final int fast, slow;
  final Color ink, accent;

  @override
  Widget build(BuildContext context) {
    final start = (fast ~/ 30) * 30;
    final end = ((slow + 29) ~/ 30) * 30;
    return ExcludeSemantics(
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 10,
            child: CustomPaint(
              painter: _PaceScalePainter(
                start: (fast - start) / (end - start),
                end: (slow - start) / (end - start),
                ink: scaleAlpha(ink, .48),
                accent: accent,
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final value in [start, (start + end) ~/ 2, end])
                Text(
                  _MarathonTrainingDashboardState._pace(value),
                  style: TextStyle(
                    color: ink,
                    fontSize: 12,
                    fontFamily: 'Barlow Condensed',
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaceScalePainter extends CustomPainter {
  const _PaceScalePainter({
    required this.start,
    required this.end,
    required this.ink,
    required this.accent,
  });
  final double start, end;
  final Color ink, accent;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()..color = ink;
    for (var i = 0; i <= 12; i++) {
      final x = size.width * i / 12;
      canvas.drawLine(
        Offset(x, i % 3 == 0 ? 0 : 4),
        Offset(x, size.height),
        pen,
      );
    }
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      pen,
    );
    pen.color = accent;
    canvas.drawRect(
      Rect.fromLTRB(start * size.width, 4, end * size.width, size.height),
      pen,
    );
  }

  @override
  bool shouldRepaint(_PaceScalePainter old) =>
      old.start != start ||
      old.end != end ||
      old.ink != ink ||
      old.accent != accent;
}
