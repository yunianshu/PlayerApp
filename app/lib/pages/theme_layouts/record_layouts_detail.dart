part of 'record_layouts.dart';

class _RecordLayoutDetail extends StatefulWidget {
  const _RecordLayoutDetail({
    required this.style,
    required this.latest,
    required this.actions,
    this.initialDay,
    this.initialRunKey,
    required this.initialPeriod,
  });
  final AppThemeStyle style;
  final ValueNotifier<_Week> latest;
  final ThemeLayoutActions actions;
  final int? initialDay;
  final String? initialRunKey;
  final int initialPeriod;
  @override
  State<_RecordLayoutDetail> createState() => _RecordLayoutDetailState();
}

class _RecordLayoutDetailState extends State<_RecordLayoutDetail> {
  late int? _day = widget.initialDay;
  late int _period = widget.initialPeriod;
  late String? _expandedRun = widget.initialRunKey;
  bool _compareTime = false;

  String get title => switch (widget.style) {
    AppThemeStyle.press => '训练纪事',
    AppThemeStyle.alpine => '里程节点',
    AppThemeStyle.blueprint => '参数比较',
    AppThemeStyle.dusk => '分时段记录',
    AppThemeStyle.citrus => '目标分解',
    _ => throw ArgumentError.value(widget.style),
  };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.latest, LocaleController.instance]),
    builder: (context, child) {
      final w = widget.latest.value;
      final activeDays = w.activeDays.toList();
      final selected = activeDays.contains(_day)
          ? _day!
          : (activeDays.isEmpty ? 0 : activeDays.first);
      final filterDay =
          widget.style == AppThemeStyle.citrus ||
          widget.style == AppThemeStyle.alpine;
      final rows = filterDay
          ? w.runs.where((r) => r.start.weekday - 1 == selected).toList()
          : widget.style == AppThemeStyle.dusk
          ? w.runs.where((r) => (r.start.hour < 12 ? 0 : 1) == _period).toList()
          : w.runs;
      // A headline opens the exact run even when several runs share a date.
      final pinned =
          widget.style == AppThemeStyle.press && widget.initialRunKey != null
          ? rows.indexWhere((r) => r.sessionKey == widget.initialRunKey)
          : -1;
      final records = pinned > 0
          ? [rows[pinned], ...rows.take(pinned), ...rows.skip(pinned + 1)]
          : rows;
      final maximum = widget.style == AppThemeStyle.blueprint
          ? records.fold<double>(
              0,
              (value, r) => math.max(
                value,
                _compareTime ? r.durationS.toDouble() : r.distanceKm,
              ),
            )
          : 0.0;
      return Scaffold(
        key: ValueKey('record-layout-detail-${widget.style.name}'),
        appBar: AppBar(
          title: Text(title.tr),
          backgroundColor: context.colors.bg,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: context.colors.isDarkSurface
                ? Brightness.light
                : Brightness.dark,
            statusBarBrightness: context.colors.brightness,
          ),
        ),
        body: PageSafeArea(
          top: false,
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            itemCount: records.length + 1,
            itemBuilder: (listContext, index) => Builder(
              builder: (context) {
                if (index == 0) {
                  return _stack([
                    _header(context, w, selected),
                    if (w.runs.isEmpty)
                      _empty(context, widget.actions)
                    else if (records.isEmpty)
                      Text('当前时段没有跑步记录'.tr),
                    const SizedBox(height: 4),
                  ]);
                }
                final record = records[index - 1];
                return _row(context, w, record, maximum, index == 1);
              },
            ),
          ),
        ),
      );
    },
  );

  Widget _header(BuildContext context, _Week w, int selected) {
    final c = context.colors;
    final groups = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final day in w.activeDays)
          ChoiceChip(
            label: Text(_date(w.date(day))),
            selected: selected == day,
            onSelected: (_) => setState(() => _day = day),
          ),
      ],
    );
    switch (widget.style) {
      case AppThemeStyle.press:
        return _Masthead(period: w.period, detail: true);
      case AppThemeStyle.alpine:
        return _stack([
          _label('${'里程测绘'.tr}　${w.period}'),
          _section(context, '累计里程阶梯'.tr),
          _WeekChart(week: w, steps: true),
          if (w.runs.isNotEmpty) ...[
            groups,
            _RuleCaption(
              text:
                  '${_cumulative(w.cumulative[selected])}　·　${'当天增加 {0} km'.trArgs([_km(w.days[selected].km)])}',
            ),
          ],
        ]);
      case AppThemeStyle.blueprint:
        return _stack([
          _RuleCaption(text: '${'周数据量表'.tr}　${w.period}'),
          _section(context, '参数比较'.tr, large: true),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in [false, true])
                ChoiceChip(
                  selected: t == _compareTime,
                  label: Text((t ? '按用时' : '按距离').tr),
                  onSelected: (_) => setState(() => _compareTime = t),
                ),
            ],
          ),
        ]);
      case AppThemeStyle.dusk:
        final group = w.bins[_period];
        return _stack([
          _label(w.period),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (int i = 0; i < 2; i++)
                ChoiceChip(
                  label: Text(_bin(i)),
                  selected: _period == i,
                  onSelected: (_) => setState(() => _period = i),
                ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(30),
                topRight: Radius.circular(8),
              ),
            ),
            child: _stack([
              _label(_period == 0 ? '00:00 – 11:59' : '12:00 – 23:59'),
              _metric(context, '${_km(group.km)} km', 36),
              Text('${_count(group.count)}　${_minutes(group.seconds)}'),
            ]),
          ),
        ]);
      case AppThemeStyle.citrus:
        return _stack([
          _label('${w.goalLabel}　${w.period}'),
          if (w.runs.isNotEmpty) groups,
          Center(
            child: _GoalCells(week: w, selectedDay: selected),
          ),
          if (w.runs.isNotEmpty)
            _section(context, '当天增加 {0} km'.trArgs([_km(w.days[selected].km)])),
          Text('${w.cellLegend}　·　${w.remaining}'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: widget.actions.editGoal,
              child: Text('调整周目标'.tr),
            ),
          ),
        ]);
      default:
        throw ArgumentError.value(widget.style);
    }
  }

  Widget _row(
    BuildContext context,
    _Week w,
    RunRecord r,
    double maximum,
    bool first,
  ) {
    final c = context.colors;
    final heading = r.displayTitle.isNotEmpty
        ? r.displayTitle
        : '${_date(r.start)}　${_clock(r.start)}';
    void open() => widget.actions.openRecord(r);
    if (widget.style == AppThemeStyle.press) {
      final expanded =
          _expandedRun == r.sessionKey || (_expandedRun == null && first);
      return Container(
        key: ValueKey('record-layout-entry-${r.sessionKey}'),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.textPrimary)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: _stack([
          _RecordButton(
            label:
                '$heading\n${_weekdays[r.start.weekday - 1].tr}\n${_km(r.distanceKm)} km　${_minutes(r.durationS)}',
            expanded: expanded,
            onTap: () =>
                setState(() => _expandedRun = expanded ? '' : r.sessionKey),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text(
                      '${r.start.day}',
                      style: numberStyle(c, size: 28),
                    ),
                  ),
                  Expanded(
                    child: _stack([
                      _section(
                        context,
                        r.displayTitle.isEmpty
                            ? _weekdays[r.start.weekday - 1].tr
                            : r.displayTitle,
                      ),
                      Text('${_km(r.distanceKm)} km　${_minutes(r.durationS)}'),
                    ], gap: 2),
                  ),
                  Icon(expanded ? Icons.remove : Icons.add, size: 18),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Text(
              '${_date(r.start)}　${_clock(r.start)}　·　${'每公里 {0}'.trArgs([formatPace(r.avgPaceSecPerKm)])}',
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: open, child: Text('查看跑步详情'.tr)),
            ),
          ],
        ], gap: 3),
      );
    }
    final value = _compareTime ? r.durationS.toDouble() : r.distanceKm;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: widget.style == AppThemeStyle.alpine
                ? c.actionForeground
                : Colors.transparent,
            width: widget.style == AppThemeStyle.alpine ? 2 : 0,
          ),
          bottom: BorderSide(color: c.divider),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: _stack([
          if (widget.style == AppThemeStyle.blueprint)
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: maximum > 0
                    ? (value / maximum).clamp(0, 1).toDouble()
                    : 0,
                color: c.actionForeground,
                backgroundColor: c.surface2,
                minHeight: 5,
              ),
            ),
          _TapRow(
            key: ValueKey('record-layout-entry-${r.sessionKey}'),
            label: heading,
            detail: _recordMetrics(r),
            onTap: open,
          ),
        ], gap: 2),
      ),
    );
  }
}
