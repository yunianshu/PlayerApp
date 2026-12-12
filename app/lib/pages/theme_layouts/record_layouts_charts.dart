part of 'record_layouts.dart';

class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.week, required this.steps});
  final _Week week;
  final bool steps;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final values = steps
        ? week.cumulative
        : week.days.map((v) => v.km).toList();
    final maxKm = values.fold<double>(steps ? week.goal : 0, math.max);
    final summary = List.generate(
      7,
      (i) => '${_date(week.date(i))}　${_km(values[i])} km',
    ).join(', ');
    return Semantics(
      label: summary,
      image: true,
      child: ExcludeSemantics(
        child: _stack([
          Align(
            alignment: Alignment.centerLeft,
            child: _label('${_km(maxKm)} km'),
          ),
          SizedBox(
            height: steps ? 100 : 60,
            child: CustomPaint(
              painter: _DistancePlot(
                values: values,
                maxKm: math.max(0.001, maxKm),
                steps: steps,
                ink: steps ? c.actionForeground : c.textPrimary,
                rule: c.divider,
              ),
            ),
          ),
          Row(
            children: List.generate(
              7,
              (i) => Expanded(
                child: Text(
                  '${week.date(i).day}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textSecondary, fontSize: 12),
                ),
              ),
            ),
          ),
        ], gap: 3),
      ),
    );
  }
}

class _DistancePlot extends CustomPainter {
  const _DistancePlot({
    required this.values,
    required this.maxKm,
    required this.steps,
    required this.ink,
    required this.rule,
  });
  final List<double> values;
  final double maxKm;
  final bool steps;
  final Color ink, rule;
  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 7;
    final h = size.height - 5;
    final line = Paint()
      ..color = rule
      ..strokeWidth = 1;
    for (var n = 0; n <= (steps ? 4 : 1); n++) {
      final y = 2 + h * n / (steps ? 4 : 1);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    final paint = Paint()..color = ink;
    final path = Path()..moveTo(0, h + 2);
    double previous = h + 2;
    for (var i = 0; i < 7; i++) {
      final center = (i + 0.5) * unit;
      final y = 2 + h * (1 - (values[i] / maxKm).clamp(0.0, 1.0));
      if (steps) {
        path
          ..lineTo(center, previous)
          ..lineTo(center, y);
        if (previous != y) canvas.drawCircle(Offset(center, y), 3.5, paint);
      } else {
        canvas.drawRect(
          Rect.fromLTRB(center - unit * .24, y, center + unit * .24, h + 3),
          paint,
        );
      }
      previous = y;
    }
    if (steps) {
      path.lineTo(size.width, previous);
      canvas.drawPath(
        path,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(_DistancePlot old) =>
      values != old.values ||
      maxKm != old.maxKm ||
      steps != old.steps ||
      ink != old.ink ||
      rule != old.rule;
}

class _GoalCells extends StatelessWidget {
  const _GoalCells({required this.week, this.selectedDay});
  final _Week week;
  final int? selectedDay;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      image: true,
      label: selectedDay == null
          ? '${week.goalLabel}　${week.progressLabel}'
          : '${_date(week.date(selectedDay!))}　${_km(week.days[selectedDay!].km)} km',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 224),
        child: AspectRatio(
          aspectRatio: 5 / 4,
          child: CustomPaint(
            painter: _CellsPainter(
              week: week,
              selectedDay: selectedDay,
              accent: c.actionForeground,
              paper: c.surface,
              detail: c.calMid,
            ),
          ),
        ),
      ),
    );
  }
}

class _CellsPainter extends CustomPainter {
  const _CellsPainter({
    required this.week,
    required this.selectedDay,
    required this.accent,
    required this.paper,
    required this.detail,
  });
  final _Week week;
  final int? selectedDay;
  final Color accent, paper, detail;
  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 5;
    final unit = week.goal / 20;
    final active = week.activeDays.toList();
    for (var i = 0; i < 20; i++) {
      final left = (i % 5) * cell + 2,
          top = (i ~/ 5) * cell + 2,
          side = cell - 4;
      final r = Rect.fromLTWH(left, top, side, side);
      final leaf = RRect.fromRectAndCorners(
        r,
        topLeft: Radius.circular(side * .64),
        topRight: Radius.circular(side * .28),
        bottomRight: Radius.circular(side * .62),
        bottomLeft: Radius.circular(side * .32),
      );
      canvas.drawRRect(leaf, Paint()..color = paper);
      canvas.save();
      canvas.clipRRect(leaf);
      if (unit > 0) {
        for (var j = 0; j < active.length; j++) {
          final d = active[j];
          final from = ((week.cumulative[d] - week.days[d].km) / unit - i)
              .clamp(0.0, 1.0);
          final to = (week.cumulative[d] / unit - i).clamp(0.0, 1.0);
          if (to <= from) continue;
          final area = Rect.fromLTRB(
            left + side * from,
            top,
            left + side * to,
            top + side,
          );
          final highlighted = selectedDay == null || selectedDay == d;
          final fill = j % 3 == 0
              ? accent
              : Color.lerp(accent, detail, j % 3 == 1 ? .52 : .85)!;
          canvas.drawRect(
            area,
            Paint()..color = highlighted ? fill : Color.lerp(paper, fill, .22)!,
          );
          if (j % 3 == 1 && highlighted) {
            canvas.save();
            canvas.clipRect(area);
            for (double x = area.left - side; x < area.right; x += 6) {
              canvas.drawLine(
                Offset(x, top + side),
                Offset(x + side, top),
                Paint()
                  ..color = paper.withAlpha(179)
                  ..strokeWidth = 1.5,
              );
            }
            canvas.restore();
          }
        }
      }
      canvas.restore();
      canvas.drawRRect(
        leaf,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
  }

  @override
  bool shouldRepaint(_CellsPainter old) =>
      week != old.week ||
      selectedDay != old.selectedDay ||
      accent != old.accent ||
      paper != old.paper ||
      detail != old.detail;
}

class _TimeChart extends StatelessWidget {
  const _TimeChart({required this.runs});
  final List<RunRecord> runs;
  @override
  Widget build(BuildContext context) {
    final minutes = runs
        .map((r) => r.start.hour * 60 + r.start.minute)
        .toList();
    final c = context.colors;
    return _stack([
      ExcludeSemantics(
        child: SizedBox(
          height: 44,
          child: CustomPaint(
            painter: _TimesPainter(minutes, c.actionForeground, c.divider),
          ),
        ),
      ),
      const Row(
        children: [
          Expanded(child: Text('00')),
          Expanded(child: Text('12', textAlign: TextAlign.center)),
          Expanded(child: Text('24', textAlign: TextAlign.right)),
        ],
      ),
    ], gap: 4);
  }
}

class _TimesPainter extends CustomPainter {
  const _TimesPainter(this.minutes, this.accent, this.rule);
  final List<int> minutes;
  final Color accent, rule;
  @override
  void paint(Canvas canvas, Size size) {
    final baseline = size.height - 4;
    canvas.drawLine(
      Offset(0, baseline),
      Offset(size.width, baseline),
      Paint()
        ..color = rule
        ..strokeWidth = 2,
    );
    final counts = <int, int>{};
    for (final m in minutes) {
      counts[m] = (counts[m] ?? 0) + 1;
    }
    final p = Paint()
      ..color = accent
      ..strokeWidth = 2;
    for (final entry in counts.entries) {
      final x = 3 + (size.width - 6) * entry.key / 1440;
      final y = baseline - math.min(34, 12 + entry.value * 5);
      canvas.drawLine(Offset(x, baseline), Offset(x, y), p);
      canvas.drawCircle(Offset(x, y), 3, p);
    }
  }

  @override
  bool shouldRepaint(_TimesPainter old) =>
      minutes != old.minutes || accent != old.accent || rule != old.rule;
}

class _Measurements extends StatelessWidget {
  const _Measurements({required this.runs, required this.onTap});
  final List<RunRecord> runs;
  final ValueChanged<RunRecord> onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 250) {
          return _stack([
            for (final r in runs)
              _TapRow(
                label: '${_date(r.start)}　${_clock(r.start)}',
                detail: _recordMetrics(r),
                onTap: () => onTap(r),
              ),
          ], gap: 0);
        }
        Widget cell(String text) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13),
          ),
        );
        return Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder.all(color: c.divider),
          children: [
            TableRow(
              children: [
                cell('日期'.tr),
                for (final r in runs)
                  _RecordButton(
                    label:
                        '${_date(r.start)} ${_clock(r.start)}\n${_recordMetrics(r)}',
                    onTap: () => onTap(r),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Center(child: cell(_date(r.start))),
                    ),
                  ),
              ],
            ),
            TableRow(
              children: [
                cell('km'),
                for (final r in runs) cell(_km(r.distanceKm)),
              ],
            ),
            TableRow(
              children: [
                cell('分钟'.tr),
                for (final r in runs) cell(_km(r.durationS / 60)),
              ],
            ),
            TableRow(
              children: [
                cell('/km'),
                for (final r in runs) cell(formatPace(r.avgPaceSecPerKm)),
              ],
            ),
          ],
        );
      },
    );
  }
}

String _recordMetrics(RunRecord r) =>
    '${_km(r.distanceKm)} km　${formatDuration(Duration(seconds: r.durationS))}　${formatPace(r.avgPaceSecPerKm)} /km';
