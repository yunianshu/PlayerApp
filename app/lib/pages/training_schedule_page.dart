import 'package:flutter/material.dart';

import '../core/calendar.dart';
import '../core/training_plan_style.dart';
import '../services/marathon_training_service.dart';
import '../services/training_distance_series.dart';
import '../widgets/training_week_chart.dart';
import '../widgets/training_plan_nav_bar.dart';

class TrainingSchedulePage extends StatefulWidget {
  const TrainingSchedulePage({
    super.key,
    required this.planName,
    required this.tasks,
    required this.today,
    this.initialWeekly = false,
  });

  final String planName;
  final List<TrainingTask> tasks;
  final DateTime today;
  final bool initialWeekly;

  @override
  State<TrainingSchedulePage> createState() => _TrainingSchedulePageState();
}

class _TrainingSchedulePageState extends State<TrainingSchedulePage> {
  late DateTime _today, _week;
  late Map<DateTime, TrainingTask> _byDay;
  late List<DateTime> _days, _upcoming;
  late Map<DateTime, double> _planned;
  final _months = <DateTime, List<DateTime>>{};
  final _weekStarts = <DateTime>{};
  final _upcomingScroll = ScrollController();
  DateTime? _anchorMonth;
  late int _page = widget.initialWeekly ? 1 : 0;
  late final _pages = PageController(initialPage: _page, keepPage: false);

  @override
  void initState() {
    super.initState();
    _indexPlan();
  }

  @override
  void dispose() {
    _pages.dispose();
    _upcomingScroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TrainingSchedulePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.today != oldWidget.today || widget.tasks != oldWidget.tasks) {
      _indexPlan();
    }
  }

  void _indexPlan() {
    _today = Calendar.day(widget.today);
    _byDay = {for (final t in widget.tasks) DateTime.parse(t.date): t};
    _days = _byDay.keys.toList()..sort();
    _upcoming = _days.where((date) => !date.isBefore(_today)).toList();
    _months.clear();
    _weekStarts.clear();
    DateTime? previousMonday;
    for (final date in _upcoming) {
      final month = DateTime(date.year, date.month);
      (_months[month] ??= []).add(date);
      final monday = Calendar.monday(date);
      if (monday != previousMonday) _weekStarts.add(date);
      previousMonday = monday;
    }
    if (!_months.containsKey(_anchorMonth)) {
      _anchorMonth = _months.keys.firstOrNull;
    }
    final series = TrainingDistanceSeries(
      tasks: widget.tasks,
      runsByDate: const {},
      now: _today,
    );
    _planned = {
      for (final point in series.days) point.start: point.plannedKm ?? 0,
    };
    final anchor = _days.isEmpty
        ? _today
        : _today.isBefore(_days.first)
        ? _days.first
        : _today.isAfter(_days.last)
        ? _days.last
        : _today;
    _week = Calendar.monday(anchor);
  }

  static String _monthDay(DateTime d) => '${d.month}月${d.day}日';
  static String _numericDay(DateTime d) =>
      '${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
  static String _km(double km) =>
      km.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  static String _pace(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  static const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  List<DateTime> _weekDays(DateTime monday) =>
      List.generate(7, (i) => Calendar.addDays(monday, i));
  double _weekKm(DateTime monday) =>
      _weekDays(monday).fold(0, (sum, date) => sum + (_planned[date] ?? 0));

  void _locateMonth(DateTime month) {
    if (_upcomingScroll.hasClients) _upcomingScroll.jumpTo(0);
    setState(() => _anchorMonth = month);
  }

  @override
  Widget build(BuildContext context) {
    final p = TrainingPlanInk.of(context);
    final style = TrainingPlanAppearance.of(context);
    return Scaffold(
      backgroundColor: p.paper,
      appBar: AppBar(
        toolbarHeight: 49,
        backgroundColor: p.paper,
        foregroundColor: p.ink,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        title: Text(
          widget.planName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: p.ink,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            color: style == TrainingPlanStyle.journal ? p.ink : p.line,
          ),
        ),
      ),
      bottomNavigationBar: TrainingPlanNavBar(
        index: _page + 1,
        onSelected: (index) {
          if (index == 0) {
            Navigator.maybePop(context);
            return;
          }
          _pages.jumpToPage(index - 1);
        },
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: PageView(
              controller: _pages,
              onPageChanged: (page) => setState(() => _page = page),
              children: [
                _upcoming.isEmpty
                    ? _empty(p, _days.isEmpty ? '这份计划还没有训练安排' : '从今天起没有后续训练安排')
                    : _upcomingView(p, style),
                _days.isEmpty
                    ? _empty(p, '这份计划还没有训练安排')
                    : _weeklyView(p, style),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty(TrainingPlanInk p, String text) => Center(
    child: Text(text, style: TextStyle(color: p.ink)),
  );
  String? _numberFont(TrainingPlanStyle style) => switch (style) {
    TrainingPlanStyle.readout => 'Barlow Condensed',
    TrainingPlanStyle.journal => 'Playfair Display',
    TrainingPlanStyle.rhythm => null,
  };

  Widget _upcomingView(TrainingPlanInk p, TrainingPlanStyle style) {
    final journal = style == TrainingPlanStyle.journal;
    final endLabel = _byDay[_days.last]!.type.toUpperCase() == 'RACE'
        ? '比赛日'
        : '计划结束';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      journal
                          ? '计划总目'
                          : style == TrainingPlanStyle.rhythm
                          ? '全部日程'
                          : '全部安排',
                      style: TextStyle(
                        fontSize: 28,
                        height: 1.16,
                        fontWeight: FontWeight.w800,
                        fontFamily: journal ? 'Training Journal Kai' : null,
                        fontFamilyFallback: journal
                            ? const ['Noto Sans SC']
                            : null,
                        color: p.ink,
                      ),
                    ),
                  ),
                  if (style == TrainingPlanStyle.rhythm)
                    Text(
                      '${_upcoming.length} 天',
                      style: TextStyle(
                        color: p.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (_months.length > 1 && !journal)
                    PopupMenuButton<DateTime>(
                      key: const Key('schedule-month-picker'),
                      tooltip: '定位月份',
                      color: p.paper,
                      icon: Icon(
                        Icons.calendar_month_outlined,
                        size: 21,
                        color: p.accent,
                      ),
                      onSelected: _locateMonth,
                      itemBuilder: (_) => [
                        for (final m in _months.keys)
                          PopupMenuItem(
                            value: m,
                            child: Text(
                              '${m.year}年${m.month}月',
                              style: TextStyle(color: p.ink),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
              if (style == TrainingPlanStyle.readout)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 7,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${_upcoming.length}',
                      style: TextStyle(
                        fontFamily: 'Barlow Condensed',
                        fontWeight: FontWeight.w800,
                        fontSize: 46,
                        height: 1.1,
                        color: p.ink,
                      ),
                    ),
                    Text('天安排', style: TextStyle(fontSize: 13, color: p.ink)),
                    Text(
                      '${_today.year}.${_numericDay(_today)} – ${_days.last.year}.${_numericDay(_days.last)}',
                      style: TextStyle(
                        fontFamily: 'Barlow Condensed',
                        fontSize: 16,
                        color: p.muted,
                      ),
                    ),
                  ],
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    journal
                        ? '从今天到$endLabel，共 ${_upcoming.length} 天'
                        : '今天至$endLabel　${_days.last.year}.${_numericDay(_days.last)}',
                    style: TextStyle(fontSize: 13, color: p.muted),
                  ),
                ),
            ],
          ),
        ),
        if (journal && _months.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final month in _months.keys)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: OutlinedButton(
                        key: ValueKey(
                          'schedule-month-${month.year}-${month.month}',
                        ),
                        onPressed: () => _locateMonth(month),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: month == _anchorMonth
                              ? p.paper
                              : p.ink,
                          backgroundColor: month == _anchorMonth
                              ? p.ink
                              : p.paper,
                          side: BorderSide(color: p.line),
                          shape: const RoundedRectangleBorder(),
                          minimumSize: const Size(48, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: Semantics(
                          label: '定位至${month.year}年${month.month}月',
                          excludeSemantics: true,
                          child: Text('${month.month} 月'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Divider(height: 1, color: p.line),
        Expanded(
          child: CustomScrollView(
            key: const PageStorageKey('schedule-upcoming'),
            controller: _upcomingScroll,
            center: ValueKey(_anchorMonth!),
            slivers: [
              for (final month in _months.entries) ...[
                SliverToBoxAdapter(
                  key: ValueKey(month.key),
                  child: style == TrainingPlanStyle.rhythm
                      ? const SizedBox.shrink()
                      : _monthHeading(p, style, month.key),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, offset) {
                      // 选中月作为滚动原点，前面的月份向上布局，按时间顺序读。
                      final index = month.key.isBefore(_anchorMonth!)
                          ? month.value.length - 1 - offset
                          : offset;
                      final day = month.value[index];
                      final monday = Calendar.monday(day);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (style == TrainingPlanStyle.rhythm &&
                              _weekStarts.contains(day))
                            _weekStrip(p, monday),
                          _dayRow(p, style, day),
                        ],
                      );
                    }, childCount: month.value.length),
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _monthHeading(
    TrainingPlanInk p,
    TrainingPlanStyle style,
    DateTime month,
  ) {
    final journal = style == TrainingPlanStyle.journal;
    return Container(
      margin: journal
          ? const EdgeInsets.fromLTRB(16, 8, 16, 0)
          : EdgeInsets.zero,
      padding: EdgeInsets.fromLTRB(journal ? 0 : 16, 8, 16, 6),
      decoration: BoxDecoration(
        color: journal ? p.paper : p.canvas,
        border: Border(
          bottom: BorderSide(
            color: journal ? p.ink : p.line,
            width: journal ? 2 : 1,
          ),
        ),
      ),
      child: journal
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '${month.month}',
                  style: TextStyle(
                    fontFamily: 'Playfair Display',
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                Text(' 月', style: TextStyle(fontSize: 14, color: p.ink)),
                const Spacer(),
                Text(
                  '${month.year}',
                  style: TextStyle(
                    fontFamily: 'Barlow Condensed',
                    fontSize: 18,
                    color: p.muted,
                  ),
                ),
              ],
            )
          : Text(
              '${month.year}年${month.month}月',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
    );
  }

  Widget _weekStrip(TrainingPlanInk p, DateTime monday) {
    final distances = [for (final day in _weekDays(monday)) _planned[day]];
    final peak = distances.fold(
      1.0,
      (max, value) => value != null && value > max ? value : max,
    );
    return Container(
      margin: const EdgeInsets.only(top: 9, bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: p.canvas,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 4,
        children: [
          Text(
            '${_numericDay(monday)} – ${_numericDay(Calendar.addDays(monday, 6))}',
            style: TextStyle(
              fontSize: 13,
              color: p.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ExcludeSemantics(
                child: SizedBox(
                  height: 18,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final distance in distances)
                        Container(
                          width: 5,
                          margin: const EdgeInsets.only(right: 2),
                          height: distance == null
                              ? 0
                              : distance <= 0
                              ? 1
                              : 2 + 14 * distance / peak,
                          decoration: BoxDecoration(
                            color: p.accent.withAlpha(168),
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Text(
                '全周 ${_km(_weekKm(monday))} km',
                style: TextStyle(
                  fontSize: 12,
                  color: p.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _weeklyView(TrainingPlanInk p, TrainingPlanStyle style) {
    final days = _weekDays(_week), sunday = days.last;
    final journal = style == TrainingPlanStyle.journal,
        readout = style == TrainingPlanStyle.readout;
    final year = sunday.year == _week.year ? '' : '${sunday.year}年';
    final range =
        '${_week.year}年${_monthDay(_week)} – $year${_monthDay(sunday)}';
    final scheduled = days.where(_byDay.containsKey).length;
    final runs = days.where((d) => (_planned[d] ?? 0) > 0).length;
    final total = _km(_weekKm(_week));
    final weekLabel = switch (Calendar.daysBetween(
      _week,
      Calendar.monday(_today),
    )) {
      -7 => '上周',
      0 => '本周',
      7 => '下周',
      _ => '所选周',
    };
    Widget button(bool next) {
      final enabled = next
          ? _week.isBefore(Calendar.monday(_days.last))
          : _week.isAfter(Calendar.monday(_days.first));
      return IconButton(
        tooltip: next ? '下一周' : '上一周',
        color: p.ink,
        disabledColor: p.muted.withAlpha(106),
        onPressed: enabled
            ? () =>
                  setState(() => _week = Calendar.addDays(_week, next ? 7 : -7))
            : null,
        icon: Icon(
          next ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
        ),
      );
    }

    final number = Semantics(
      container: true,
      label: '$weekLabel计划 $total km',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: total,
              style: TextStyle(
                fontSize: journal ? 58 : 49,
                fontFamily: _numberFont(style),
                height: 1.05,
              ),
            ),
            const TextSpan(text: ' km', style: TextStyle(fontSize: 17)),
          ],
        ),
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: readout ? p.accent : p.ink,
        ),
      ),
    );
    final chart = TrainingWeekChart(
      tasks: [
        for (final d in days)
          if (_byDay.containsKey(d)) _byDay[d]!,
      ],
      monday: _week,
      today: _today,
    );
    return ListView(
      key: PageStorageKey('schedule-week-$_week'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                journal
                    ? '$weekLabel课表'
                    : readout
                    ? '周计划'
                    : '每周训练',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                  fontSize: 28,
                  height: 1.2,
                  fontFamily: journal ? 'Training Journal Kai' : null,
                  fontFamilyFallback: journal ? const ['Noto Sans SC'] : null,
                ),
              ),
            ),
            button(false),
            button(true),
          ],
        ),
        if (!journal)
          Text(
            range,
            style: TextStyle(
              color: p.muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        const SizedBox(height: 10),
        Container(
          padding: journal
              ? const EdgeInsets.only(bottom: 7)
              : const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: journal
                ? p.paper
                : readout
                ? p.hero
                : p.canvas,
            borderRadius: style == TrainingPlanStyle.rhythm
                ? BorderRadius.circular(14)
                : null,
            border: journal
                ? Border(bottom: BorderSide(width: 2, color: p.ink))
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                journal ? '计划里程' : '$weekLabel计划跑量',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  number,
                  if (!journal && !readout)
                    Text(
                      '$runs 天跑步 · ${scheduled - runs} 天非跑步',
                      style: TextStyle(
                        fontSize: 12,
                        color: p.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              if (!journal) ...[const SizedBox(height: 6), chart],
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (journal)
          Text(
            range,
            style: TextStyle(
              color: p.ink,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        if (style == TrainingPlanStyle.rhythm)
          Text(
            '逐日安排',
            style: TextStyle(
              color: p.ink,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        for (final day in days) _dayRow(p, style, day, weekly: true),
      ],
    );
  }

  Widget _dayRow(
    TrainingPlanInk p,
    TrainingPlanStyle style,
    DateTime day, {
    bool weekly = false,
  }) {
    final task = _byDay[day], today = day == _today;
    final journal = style == TrainingPlanStyle.journal;
    final weekday = _weekdays[day.weekday - 1];
    final title =
        task?.title ??
        (day.isBefore(_days.first)
            ? '计划开始前'
            : day.isAfter(_days.last)
            ? '计划已结束'
            : '无训练安排');
    final paces = [
      task?.easyPace,
      task?.slowPace,
    ].whereType<int>().toSet().map(_pace).join('–');
    final km = _planned[day] ?? 0;
    final type = switch (task?.type.toUpperCase()) {
      'REST' when !title.contains('休息') => '休息日',
      'STRENGTH' when !title.contains('力量') => '力量训练',
      'CROSS' when !title.contains('交叉') => '交叉训练',
      _ => '',
    };
    final summary = [
      if (km > 0) '${_km(km)} km',
      if (km > 0 && paces.isNotEmpty) '$paces /km',
    ].join('  ·  ');
    final rhythm = style == TrainingPlanStyle.rhythm;
    final stamp = today && journal;
    final figure = stamp
        ? p.onHighlight
        : today
        ? p.accent
        : p.ink;
    final date = Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      decoration: stamp ? BoxDecoration(color: p.highlight) : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!weekly || !rhythm)
            Text(
              rhythm ? _numericDay(day) : '${day.day}',
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: figure,
                fontSize: rhythm ? 15 : 22,
                height: 1.12,
                fontWeight: FontWeight.w700,
                fontFamily: rhythm ? 'Inter' : 'Barlow Condensed',
              ),
            ),
          Container(
            padding: today && rhythm
                ? const EdgeInsets.symmetric(horizontal: 3)
                : null,
            color: today && rhythm ? p.highlight : null,
            child: Text(
              today ? '今天' : weekday,
              style: TextStyle(
                color: today && rhythm
                    ? p.onHighlight
                    : stamp
                    ? figure
                    : p.muted,
                fontSize: 12,
                fontWeight: weekly && rhythm
                    ? FontWeight.w700
                    : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
    final body = LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context);
        final inline = box.maxWidth >= scale.scale(190);
        final mileage = km > 0
            ? '${_km(km)} km'
            : journal || style == TrainingPlanStyle.readout
            ? '—'
            : '';
        return Row(
          children: [
            SizedBox(
              width: scale
                  .scale(rhythm && !weekly ? 58 : 39)
                  .clamp(38.0, 112.0),
              child: Align(alignment: Alignment.centerLeft, child: date),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: task == null ? p.muted : p.ink,
                      fontSize: 15,
                      fontWeight: km > 0 || today
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                  if (type.isNotEmpty)
                    Text(type, style: TextStyle(color: p.muted, fontSize: 12)),
                  if (!inline && km > 0)
                    Text(
                      mileage,
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
            if (inline && mileage.isNotEmpty) ...[
              const SizedBox(width: 5),
              Text(
                mileage,
                style: TextStyle(
                  color: km > 0 ? p.ink : p.muted,
                  fontSize: rhythm ? 15 : 18,
                  fontWeight: FontWeight.w700,
                  fontFamily: rhythm ? null : 'Barlow Condensed',
                ),
              ),
            ],
          ],
        );
      },
    );
    return Column(
      children: [
        if (task == null || (task.notes.isEmpty && paces.isEmpty))
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: body)
        else
          ExpansionTile(
            key: PageStorageKey(task.date),
            tilePadding: EdgeInsets.zero,
            dense: true,
            shape: const Border(),
            collapsedShape: const Border(),
            iconColor: p.accent,
            collapsedIconColor: p.muted,
            title: body,
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
            children: [
              if (summary.isNotEmpty)
                Text(
                  summary,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (task.notes.isNotEmpty)
                Text(
                  task.notes,
                  style: TextStyle(color: p.ink, fontSize: 15, height: 1.55),
                ),
            ],
          ),
        Divider(height: 1, color: p.line),
      ],
    );
  }
}
