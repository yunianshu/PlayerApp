part of 'task_layouts.dart';

const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

class _PlumDate extends StatelessWidget {
  const _PlumDate(this.date);
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      header: true,
      child: Container(
        padding: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.stroke)),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 13,
          runSpacing: 4,
          children: [
            Text(
              '${date.day}',
              style: numberStyle(c, size: 48, color: c.actionForeground),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  MaterialLocalizations.of(context).formatMonthYear(date),
                  style: titleStyle(c, size: 22),
                ),
                Text(
                  _weekdays[date.weekday - 1].tr,
                  style: TextStyle(color: c.textSecondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PlumHome extends StatefulWidget {
  const _PlumHome({required this.data, required this.actions});
  final ThemeLayoutData data;
  final ThemeLayoutActions actions;

  @override
  State<_PlumHome> createState() => _PlumHomeState();
}

class _PlumHomeState extends State<_PlumHome> {
  late final _current = ValueNotifier<ThemeLayoutData>(widget.data);

  @override
  void didUpdateWidget(_PlumHome previous) {
    super.didUpdateWidget(previous);
    if (previous.data == widget.data) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _current.value = widget.data;
    });
  }

  @override
  void dispose() {
    _current.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data, actions = widget.actions;
    final c = context.colors;
    final task = data.todayTask;
    return Column(
      key: const ValueKey('plum-home'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PlumDate(data.today),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 8, top: 15),
          child: _LetterPaper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('今日课表'.tr, style: TextStyle(color: c.textSecondary)),
                const SizedBox(height: 3),
                Semantics(
                  header: true,
                  child: Text(_taskName(data), style: titleStyle(c, size: 29)),
                ),
                if (task != null && task.isRun)
                  Text(
                    '${_km(task.km)} km',
                    style: numberStyle(c, size: 28, color: c.actionForeground),
                  ),
                if (task != null && task.notes.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Text(
                      task.notes,
                      style: titleStyle(c, size: 18).copyWith(height: 1.55),
                    ),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _openTask(
                    context,
                    ValueListenableBuilder<ThemeLayoutData>(
                      valueListenable: _current,
                      builder: (context, latest, child) =>
                          _JournalDay(latest, actions),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: c.actionForeground,
                  ),
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: Text('翻开今日手记'.tr),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _Ledger(data: data, actions: actions),
        const SizedBox(height: 16),
        Text('跑前与跑后'.tr, style: titleStyle(c, size: 20)),
        for (final course in [warmupCourse, stretchCourse])
          _TaskAction(
            course.title.tr,
            () => actions.openCourse(course),
            subtitle: _summary(course),
            icon: Icons.play_arrow_outlined,
          ),
        _TaskAction(
          '训练计划'.tr,
          actions.openTraining,
          icon: Icons.calendar_month_outlined,
        ),
      ],
    );
  }
}

class _LetterPaper extends StatelessWidget {
  const _LetterPaper({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return CustomPaint(
      painter: _PaperRules(c.divider, c.accent),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 4, 10),
        child: child,
      ),
    );
  }
}

class _PaperRules extends CustomPainter {
  const _PaperRules(this.rule, this.margin);
  final Color rule, margin;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 1
      ..color = rule;
    for (var y = 35.0; y < size.height; y += 35) {
      canvas.drawLine(Offset(1, y), Offset(size.width, y), paint);
    }
    paint.color = margin;
    canvas.drawLine(Offset.zero, Offset(0, size.height), paint);
  }

  @override
  bool shouldRepaint(_PaperRules oldDelegate) =>
      rule != oldDelegate.rule || margin != oldDelegate.margin;
}

class _Ledger extends StatelessWidget {
  const _Ledger({required this.data, required this.actions});
  final ThemeLayoutData data;
  final ThemeLayoutActions actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget row(String label, String amount) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 3,
        children: [
          Text(label, style: TextStyle(color: c.textSecondary)),
          Text(amount, style: numberStyle(c, size: 17)),
        ],
      ),
    );
    return InkWell(
      onTap: actions.openStats,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          border: Border.symmetric(horizontal: BorderSide(color: c.stroke)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row('本周里程'.tr, _weekDistance(data)),
            row('总时长'.tr, formatDuration(Duration(seconds: data.weekSeconds))),
            row('跑步次数'.tr, '记录 {0} 次'.trArgs([data.runs.length])),
          ],
        ),
      ),
    );
  }
}

class _JournalDay extends StatelessWidget {
  const _JournalDay(this.data, this.actions);
  final ThemeLayoutData data;
  final ThemeLayoutActions actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors, task = data.todayTask;
    final todayRuns = data.runs
        .where((run) => DateUtils.isSameDay(data.today, run.start.toLocal()))
        .toList()
        .reversed;
    return _TaskPage(
      '今日手记'.tr,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PlumDate(data.today),
          const SizedBox(height: 14),
          _LetterPaper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_taskName(data), style: titleStyle(c, size: 24)),
                if (task?.isRun == true)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '计划里程 {0} km'.trArgs([_km(task!.km)]),
                      style: numberStyle(
                        c,
                        size: 19,
                        color: c.actionForeground,
                      ),
                    ),
                  ),
                if (task != null &&
                    task.easyPace != null &&
                    task.slowPace != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '配速 {0}–{1} /km'.trArgs([
                        formatPace(task.easyPace!.toDouble()),
                        formatPace(task.slowPace!.toDouble()),
                      ]),
                    ),
                  ),
                if (task != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      task.notes.trim().isEmpty ? '本日未填写训练说明。'.tr : task.notes,
                      style: TextStyle(height: 1.55, color: c.textPrimary),
                    ),
                  ),
              ],
            ),
          ),
          _TaskAction(
            '训练计划'.tr,
            actions.openTraining,
            icon: Icons.calendar_month_outlined,
          ),
          const SizedBox(height: 18),
          Text('当天的跑步记录'.tr, style: titleStyle(c, size: 19)),
          if (todayRuns.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Text('暂无记录'.tr, style: TextStyle(color: c.textSecondary)),
            ),
          for (final run in todayRuns)
            _TaskAction(
              run.displayTitle.isEmpty
                  ? '${run.distanceKm.toStringAsFixed(1)} km'
                  : run.displayTitle,
              () => actions.openRecord(run),
              subtitle:
                  '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(run.start.toLocal()))} · ${formatDuration(Duration(seconds: run.durationS))}',
            ),
          _TaskAction('手动补录'.tr, actions.openManual, icon: Icons.edit_outlined),
        ],
      ),
    );
  }
}
