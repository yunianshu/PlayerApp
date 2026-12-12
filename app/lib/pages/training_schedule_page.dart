import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/calendar.dart';
import '../core/theme.dart';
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
    this.onToday,
  });

  final String planName;
  final List<TrainingTask> tasks;
  final DateTime today;
  final bool initialWeekly;
  final VoidCallback? onToday;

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

  static String _monthDay(DateTime d) => '{0}月{1}日'.trArgs([d.month, d.day]);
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
    final p = context.colors;
    final style = p.trainingLayout;
    return Scaffold(
      backgroundColor: p.surface,
      appBar: AppBar(
        toolbarHeight: 49,
        backgroundColor: p.surface,
        foregroundColor: p.textPrimary,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        title: Text(
          widget.planName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            color: style == TrainingLayout.journal ? p.textPrimary : p.stroke,
          ),
        ),
      ),
      bottomNavigationBar: TrainingPlanNavBar(
        index: _page + 1,
        onSelected: (index) {
          if (index == 0) {
            final onToday = widget.onToday;
            if (onToday != null) {
              onToday();
            } else {
              Navigator.maybePop(context);
            }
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
            constraints: const BoxConstraints(maxWidth: AppLayout.contentWidth),
            child: PageView(
              controller: _pages,
              onPageChanged: (page) => setState(() => _page = page),
              children: [
                _upcoming.isEmpty
                    ? _empty(
                        p,
                        _days.isEmpty ? '这份计划还没有训练安排'.tr : '从今天起没有后续训练安排'.tr,
                      )
                    : _upcomingView(p, style),
                _days.isEmpty
                    ? _empty(p, '这份计划还没有训练安排'.tr)
                    : _weeklyView(p, style),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty(AppPalette p, String text) => Center(
    child: Text(text, style: TextStyle(color: p.textPrimary)),
  );
  // 数字字体：读数用紧凑体，手账用衬线体，主卡版式跟随主题自己的数字字体。
  String? _numberFont(AppPalette p, TrainingLayout style) => switch (style) {
    TrainingLayout.readout => 'Barlow Condensed',
    TrainingLayout.journal => 'Playfair Display',
    TrainingLayout.card => p.numberFont,
  };

  Widget _scheduleHeading({
    required Text title,
    required List<Widget> actions,
  }) {
    return SizedBox(
      width: double.infinity,
      child: OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        overflowAlignment: OverflowBarAlignment.start,
        spacing: 8,
        overflowSpacing: 4,
        children: [
          Semantics(header: true, child: title),
          if (actions.isNotEmpty)
            Row(mainAxisSize: MainAxisSize.min, children: actions),
        ],
      ),
    );
  }

  Widget _upcomingView(AppPalette p, TrainingLayout style) {
    final journal = style == TrainingLayout.journal;
    final endLabel = _byDay[_days.last]!.type.toUpperCase() == 'RACE'
        ? '比赛日'.tr
        : '计划结束'.tr;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _scheduleHeading(
                title: Text(
                  journal
                      ? '计划总目'.tr
                      : style == TrainingLayout.card
                      ? '全部日程'.tr
                      : '全部安排'.tr,
                  style: TextStyle(
                    fontSize: 28,
                    height: 1.16,
                    fontWeight: FontWeight.w800,
                    fontFamily: journal ? 'Training Journal Kai' : null,
                    fontFamilyFallback: journal ? const ['Noto Sans SC'] : null,
                    color: p.textPrimary,
                  ),
                ),
                actions: [
                  if (style == TrainingLayout.card)
                    Text(
                      '{0} 天'.trArgs([_upcoming.length]),
                      style: TextStyle(
                        color: p.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (_months.length > 1 && !journal)
                    PopupMenuButton<DateTime>(
                      key: const Key('schedule-month-picker'),
                      tooltip: '定位月份'.tr,
                      color: p.surface,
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
                              '{0}年{1}月'.trArgs([m.year, m.month]),
                              style: TextStyle(color: p.textPrimary),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
              if (style == TrainingLayout.readout)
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
                        color: p.textPrimary,
                      ),
                    ),
                    Text(
                      '天安排'.tr,
                      style: TextStyle(fontSize: 13, color: p.textPrimary),
                    ),
                    Text(
                      '${_today.year}.${_numericDay(_today)} – ${_days.last.year}.${_numericDay(_days.last)}',
                      style: TextStyle(
                        fontFamily: 'Barlow Condensed',
                        fontSize: 16,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    journal
                        ? '从今天到{0}，共 {1} 天'.trArgs([endLabel, _upcoming.length])
                        : '今天至{0}　{1}.{2}'.trArgs([
                            endLabel,
                            _days.last.year,
                            _numericDay(_days.last),
                          ]),
                    style: TextStyle(fontSize: 13, color: p.textSecondary),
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
                              ? p.surface
                              : p.textPrimary,
                          backgroundColor: month == _anchorMonth
                              ? p.textPrimary
                              : p.surface,
                          side: BorderSide(color: p.stroke),
                          shape: const RoundedRectangleBorder(),
                          minimumSize: const Size(48, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: Semantics(
                          label: '定位至{0}年{1}月'.trArgs([
                            month.year,
                            month.month,
                          ]),
                          excludeSemantics: true,
                          child: Text('{0} 月'.trArgs([month.month])),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Divider(height: 1, color: p.stroke),
        Expanded(
          child: CustomScrollView(
            key: const PageStorageKey('schedule-upcoming'),
            controller: _upcomingScroll,
            center: ValueKey(_anchorMonth!),
            slivers: [
              for (final month in _months.entries) ...[
                SliverToBoxAdapter(
                  key: ValueKey(month.key),
                  child: style == TrainingLayout.card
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
                          if (style == TrainingLayout.card &&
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

  Widget _monthHeading(AppPalette p, TrainingLayout style, DateTime month) {
    final journal = style == TrainingLayout.journal;
    return Container(
      margin: journal
          ? const EdgeInsets.fromLTRB(16, 8, 16, 0)
          : EdgeInsets.zero,
      padding: EdgeInsets.fromLTRB(journal ? 0 : 16, 8, 16, 6),
      decoration: BoxDecoration(
        color: journal ? p.surface : p.bg,
        border: Border(
          bottom: BorderSide(
            color: journal ? p.textPrimary : p.stroke,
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
                    color: p.textPrimary,
                  ),
                ),
                Text(
                  ' 月'.tr,
                  style: TextStyle(fontSize: 14, color: p.textPrimary),
                ),
                const Spacer(),
                Text(
                  '${month.year}',
                  style: TextStyle(
                    fontFamily: 'Barlow Condensed',
                    fontSize: 18,
                    color: p.textSecondary,
                  ),
                ),
              ],
            )
          : Text(
              '{0}年{1}月'.trArgs([month.year, month.month]),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
    );
  }

  Widget _weekStrip(AppPalette p, DateTime monday) {
    final distances = [for (final day in _weekDays(monday)) _planned[day]];
    final peak = distances.fold(
      1.0,
      (max, value) => value != null && value > max ? value : max,
    );
    return Container(
      margin: const EdgeInsets.only(top: 9, bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: p.bg,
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
              color: p.textPrimary,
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
                '全周 {0} km'.trArgs([_km(_weekKm(monday))]),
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

  Widget _weeklyView(AppPalette p, TrainingLayout style) {
    final days = _weekDays(_week), sunday = days.last;
    final journal = style == TrainingLayout.journal,
        readout = style == TrainingLayout.readout;
    final year = sunday.year == _week.year ? '' : '{0}年'.trArgs([sunday.year]);
    final range = '{0}年{1} – {2}{3}'.trArgs([
      _week.year,
      _monthDay(_week),
      year,
      _monthDay(sunday),
    ]);
    final scheduled = days.where(_byDay.containsKey).length;
    final runs = days.where((d) => (_planned[d] ?? 0) > 0).length;
    final total = _km(_weekKm(_week));
    final weekLabel = switch (Calendar.daysBetween(
      _week,
      Calendar.monday(_today),
    )) {
      -7 => '上周'.tr,
      0 => '本周'.tr,
      7 => '下周'.tr,
      _ => '所选周'.tr,
    };
    Widget button(bool next) {
      final enabled = next
          ? _week.isBefore(Calendar.monday(_days.last))
          : _week.isAfter(Calendar.monday(_days.first));
      return IconButton(
        constraints: const BoxConstraints(
          minWidth: AppLayout.touchTarget,
          minHeight: AppLayout.touchTarget,
        ),
        tooltip: next ? '下一周'.tr : '上一周'.tr,
        color: p.textPrimary,
        disabledColor: p.textSecondary.withAlpha(106),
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
      label: '{0}计划 {1} km'.trArgs([weekLabel, total]),
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: total,
              style: TextStyle(
                fontSize: journal ? 58 : 49,
                fontFamily: _numberFont(p, style),
                height: 1.05,
              ),
            ),
            const TextSpan(text: ' km', style: TextStyle(fontSize: 17)),
          ],
        ),
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: readout ? p.accent : p.textPrimary,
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
        _scheduleHeading(
          title: Text(
            journal
                ? '{0}课表'.trArgs([weekLabel])
                : readout
                ? '周计划'.tr
                : '每周训练'.tr,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: p.textPrimary,
              fontSize: 28,
              height: 1.2,
              fontFamily: journal ? 'Training Journal Kai' : null,
              fontFamilyFallback: journal ? const ['Noto Sans SC'] : null,
            ),
          ),
          actions: [button(false), button(true)],
        ),
        if (!journal)
          Text(
            range,
            style: TextStyle(
              color: p.textSecondary,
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
                ? p.surface
                : readout
                ? p.heroA
                : p.bg,
            borderRadius: style == TrainingLayout.card
                ? BorderRadius.circular(14)
                : null,
            border: journal
                ? Border(bottom: BorderSide(width: 2, color: p.textPrimary))
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                journal ? '计划里程'.tr : '{0}计划跑量'.trArgs([weekLabel]),
                style: TextStyle(color: p.textSecondary, fontSize: 13),
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  number,
                  if (!journal && !readout)
                    Text(
                      '{0} 天跑步 · {1} 天非跑步'.trArgs([runs, scheduled - runs]),
                      style: TextStyle(
                        fontSize: 12,
                        color: p.textPrimary,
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
              color: p.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        if (style == TrainingLayout.card)
          Text(
            '逐日安排'.tr,
            style: TextStyle(
              color: p.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        for (final day in days) _dayRow(p, style, day, weekly: true),
      ],
    );
  }

  Widget _dayRow(
    AppPalette p,
    TrainingLayout style,
    DateTime day, {
    bool weekly = false,
  }) {
    final task = _byDay[day], today = day == _today;
    final journal = style == TrainingLayout.journal;
    final weekday = _weekdays[day.weekday - 1].tr;
    final title =
        task?.title ??
        (day.isBefore(_days.first)
            ? '计划开始前'.tr
            : day.isAfter(_days.last)
            ? '计划已结束'.tr
            : '无训练安排'.tr);
    final paces = [
      task?.easyPace,
      task?.slowPace,
    ].whereType<int>().toSet().map(_pace).join('–');
    final km = _planned[day] ?? 0;
    final type = switch (task?.type.toUpperCase()) {
      'REST' when !title.contains('休息') => '休息日'.tr,
      'STRENGTH' when !title.contains('力量') => '力量训练'.tr,
      'CROSS' when !title.contains('交叉') => '交叉训练'.tr,
      _ => '',
    };
    final summary = [
      if (km > 0) '${_km(km)} km',
      if (km > 0 && paces.isNotEmpty) '$paces /km',
    ].join('  ·  ');
    final rhythm = style == TrainingLayout.card;
    final stamp = today && journal;
    final figure = stamp
        ? p.onHighlight
        : today
        ? p.accent
        : p.textPrimary;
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
                fontFamily: rhythm ? p.numberFont : 'Barlow Condensed',
              ),
            ),
          Container(
            padding: today && rhythm
                ? const EdgeInsets.symmetric(horizontal: 3)
                : null,
            color: today && rhythm ? p.highlight : null,
            child: Text(
              today ? '今天'.tr : weekday,
              style: TextStyle(
                color: today && rhythm
                    ? p.onHighlight
                    : stamp
                    ? figure
                    : p.textSecondary,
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
            : journal || style == TrainingLayout.readout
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
                      color: task == null ? p.textSecondary : p.textPrimary,
                      fontSize: 15,
                      fontWeight: km > 0 || today
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                  if (type.isNotEmpty)
                    Text(
                      type,
                      style: TextStyle(color: p.textSecondary, fontSize: 12),
                    ),
                  if (!inline && km > 0)
                    Text(
                      mileage,
                      style: TextStyle(
                        color: p.textPrimary,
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
                  color: km > 0 ? p.textPrimary : p.textSecondary,
                  fontSize: rhythm ? 15 : 18,
                  fontWeight: FontWeight.w700,
                  fontFamily: rhythm ? p.numberFont : 'Barlow Condensed',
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
            collapsedIconColor: p.textSecondary,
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
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 15,
                    height: 1.55,
                  ),
                ),
            ],
          ),
        Divider(height: 1, color: p.stroke),
      ],
    );
  }
}
