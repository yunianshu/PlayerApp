import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/calendar.dart';
import '../core/theme.dart';
import '../services/marathon_training_service.dart';
import '../services/training_distance_series.dart';

/// Planned and observed running distance use the same scale. No interpolation
/// across missing records, and no completion checkbox is converted into km.
class TrainingDistanceChart extends StatefulWidget {
  const TrainingDistanceChart({
    super.key,
    required this.tasks,
    required this.runsByDate,
    required this.selectedDate,
    required this.now,
    this.runsLoading = false,
    this.runsError = false,
    this.onRetry,
  });

  final List<TrainingTask> tasks;
  final Map<String, double> runsByDate;
  final DateTime selectedDate, now;
  final bool runsLoading, runsError;
  final VoidCallback? onRetry;

  @override
  State<TrainingDistanceChart> createState() => _TrainingDistanceChartState();
}

class _TrainingDistanceChartState extends State<TrainingDistanceChart> {
  bool _weekly = true;
  DateTime? _focusDate;
  final ScrollController _plotScroll = ScrollController();
  String? _plotSelection;

  @override
  void dispose() {
    _plotScroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TrainingDistanceChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDate != widget.selectedDate) _focusDate = null;
  }

  static String _km(double value) => value.toStringAsFixed(2);
  static String _shortDate(DateTime date) => '${date.month}/${date.day}';
  static String _range(TrainingDistancePoint point) => point.start == point.end
      ? TrainingDistanceSeries.dateKey(point.start)
      : '${TrainingDistanceSeries.dateKey(point.start)} ~ ${TrainingDistanceSeries.dateKey(point.end)}';

  @override
  Widget build(BuildContext context) {
    final p = context.colors;
    final series = TrainingDistanceSeries(
      tasks: widget.tasks,
      runsByDate: widget.runsLoading || widget.runsError
          ? const {}
          : widget.runsByDate,
      now: widget.now,
    );
    if (series.days.isEmpty) {
      return Text('暂无训练计划，添加计划后查看训练曲线。'.tr, style: appTextStyle(p));
    }
    var focus = Calendar.day(_focusDate ?? widget.selectedDate);
    if (focus.isBefore(series.days.first.start)) {
      focus = series.days.first.start;
    }
    if (focus.isAfter(series.days.last.end)) focus = series.days.last.end;
    final groupedWeeks = series.weeksPerBucket > 1;
    final points = _weekly ? series.weeks : series.daysInWeek(focus);
    final selected = points.indexWhere((point) => point.contains(focus));
    final selectedIndex = selected < 0 ? 0 : selected;
    final point = points[selectedIndex];
    final total = TrainingDistancePoint.combine(points);
    final unavailable = widget.runsLoading || widget.runsError;
    final actualColor = p.actionForeground;
    final monday = Calendar.monday(focus);
    final previousWeek = Calendar.addDays(monday, -1);
    final nextWeek = Calendar.addDays(monday, 7);
    final labelSize = MediaQuery.textScalerOf(context).scale(11);

    return Container(
      key: const ValueKey('training-distance-chart'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.all(color: p.stroke),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '训练曲线'.tr,
            style: appTextStyle(p, fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            '马拉松计划与实际跑量 · 公里（km）'.tr,
            style: appTextStyle(p, fontSize: 12, color: p.textSecondary),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                key: const ValueKey('training-curve-weekly'),
                label: Text(groupedWeeks ? '全程 · 分段'.tr : '全程 · 按周'.tr),
                selected: _weekly,
                onSelected: (_) => setState(() => _weekly = true),
              ),
              ChoiceChip(
                key: const ValueKey('training-curve-daily'),
                label: Text('单周 · 按日'.tr),
                selected: !_weekly,
                onSelected: (_) => setState(() => _weekly = false),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (!_weekly)
            Row(
              children: [
                IconButton(
                  key: const ValueKey('training-curve-previous-week'),
                  tooltip: '上一周曲线'.tr,
                  onPressed: previousWeek.isBefore(series.days.first.start)
                      ? null
                      : () => setState(() => _focusDate = previousWeek),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
                ),
                Expanded(
                  child: Text(
                    '${_shortDate(points.first.start)} ~ ${_shortDate(points.last.end)}',
                    textAlign: TextAlign.center,
                    style: appTextStyle(p, fontSize: 13),
                  ),
                ),
                IconButton(
                  key: const ValueKey('training-curve-next-week'),
                  tooltip: '下一周曲线'.tr,
                  onPressed: nextWeek.isAfter(series.days.last.end)
                      ? null
                      : () => setState(() => _focusDate = nextWeek),
                  icon: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                ),
              ],
            )
          else
            Text(
              _range(total),
              style: appTextStyle(p, fontSize: 12, color: p.textSecondary),
            ),
          if (_weekly && groupedWeeks) ...[
            const SizedBox(height: 6),
            Text(
              '计划跨度较长，每 {0} 周汇总为一段，保留全部日期和里程。'.trArgs([series.weeksPerBucket]),
              style: appTextStyle(p, fontSize: 12, color: p.textSecondary),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              _metric(p, '区间计划'.tr, '${_km(total.plannedKm ?? 0)} km'),
              _metric(
                p,
                '已记录跑量'.tr,
                unavailable
                    ? '暂不可用'.tr
                    : total.actualKm == null
                    ? '暂无记录'.tr
                    : '${_km(total.actualKm!)} km',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '截至 {0} 的区间计划：{1} km'.trArgs([_shortDate(series.today), _km(total.plannedToDateKm)]),
            style: appTextStyle(p, fontSize: 12, color: p.textSecondary),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              _legend(p, p.textSecondary, '计划（虚线）'.tr, dashed: true),
              _legend(p, actualColor, '实际（实线）'.tr),
            ],
          ),
          if (unavailable) ...[
            const SizedBox(height: 10),
            Text(
              widget.runsLoading ? '正在读取跑步记录…'.tr : '跑步记录读取失败，实际曲线暂不可用。'.tr,
              style: appTextStyle(p, fontSize: 12, color: p.textSecondary),
            ),
            if (widget.runsError && widget.onRetry != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: widget.onRetry,
                  child: Text('重试读取记录'.tr),
                ),
              ),
          ],
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              // Long plans can be inspected without squeezing weeks together.
              final width = math.max(
                constraints.maxWidth,
                points.length > 12 ? points.length * 36.0 + 52 : 0.0,
              );
              final selection =
                  '$_weekly:$selectedIndex:${points.length}:$width';
              if (_plotSelection != selection) {
                _plotSelection = selection;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || !_plotScroll.hasClients) return;
                  final left = math.max(44.0, labelSize * 3.4);
                  final x = points.length == 1
                      ? width / 2
                      : left +
                            (width - left - 12) *
                                selectedIndex /
                                (points.length - 1);
                  _plotScroll.jumpTo(
                    (x - constraints.maxWidth / 2).clamp(
                      0.0,
                      _plotScroll.position.maxScrollExtent,
                    ),
                  );
                });
              }
              return SingleChildScrollView(
                key: const ValueKey('training-curve-plot-scroll'),
                controller: _plotScroll,
                scrollDirection: Axis.horizontal,
                child: Semantics(
                  label:
                      '计划与实际跑量曲线，单位公里。{0} 个{1}。可点选图表或使用下方按钮查看数值。'.trArgs([points.length, _weekly ? (groupedWeeks ? '时间段'.tr : '周'.tr) : '日期'.tr]),
                  child: GestureDetector(
                    key: const ValueKey('training-curve-plot'),
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) {
                      final left = math.max(44.0, labelSize * 3.4);
                      final span = width - left - 12;
                      final index = points.length == 1
                          ? 0
                          : ((details.localPosition.dx - left) /
                                    span *
                                    (points.length - 1))
                                .round()
                                .clamp(0, points.length - 1);
                      setState(() => _focusDate = points[index].start);
                    },
                    child: CustomPaint(
                      size: Size(width, 190 + labelSize * 2.4),
                      painter: TrainingDistancePainter(
                        points: points,
                        selectedIndex: selectedIndex,
                        palette: p,
                        labelSize: labelSize,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (points.length > 12)
            Text(
              '左右滑动查看全程'.tr,
              style: appTextStyle(p, fontSize: 11, color: p.textSecondary),
            ),
          Container(
            key: const ValueKey('training-curve-detail'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.surface2,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _range(point),
                        style: appTextStyle(
                          p,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('training-curve-previous-point'),
                      tooltip: _weekly
                          ? (groupedWeeks ? '上一段数值'.tr : '上一周数值'.tr)
                          : '前一天数值'.tr,
                      onPressed: selectedIndex == 0
                          ? null
                          : () => setState(
                              () =>
                                  _focusDate = points[selectedIndex - 1].start,
                            ),
                      icon: const Icon(Icons.keyboard_arrow_left_rounded),
                    ),
                    IconButton(
                      key: const ValueKey('training-curve-next-point'),
                      tooltip: _weekly
                          ? (groupedWeeks ? '下一段数值'.tr : '下一周数值'.tr)
                          : '后一天数值'.tr,
                      onPressed: selectedIndex == points.length - 1
                          ? null
                          : () => setState(
                              () =>
                                  _focusDate = points[selectedIndex + 1].start,
                            ),
                      icon: const Icon(Icons.keyboard_arrow_right_rounded),
                    ),
                  ],
                ),
                Text(
                  point.plannedKm == null
                      ? '计划：无训练安排'.tr
                      : '计划：{0} km'.trArgs([_km(point.plannedKm!)]),
                  style: appTextStyle(p, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  unavailable
                      ? '实际：暂不可用'.tr
                      : point.start.isAfter(series.today)
                      ? '实际：尚未到期'.tr
                      : point.actualKm == null
                      ? '实际：暂无跑步记录'.tr
                      : '实际：{0} km · {1} 天有记录'.trArgs([_km(point.actualKm!), point.recordedDays]),
                  style: appTextStyle(p, fontSize: 13),
                ),
                if (!unavailable && point.unrecordedRunDays > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    '截至今天，{0} 个计划跑步日暂无记录。'.trArgs([point.unrecordedRunDays]),
                    style: appTextStyle(
                      p,
                      fontSize: 12,
                      color: p.textSecondary,
                    ),
                  ),
                ],
                if (point.contains(series.today) && _weekly) ...[
                  const SizedBox(height: 6),
                  Text(
                    '{0}进行中，实际仅统计截至今天的记录。'.trArgs([groupedWeeks ? '本段'.tr : '本周'.tr]),
                    style: appTextStyle(
                      p,
                      fontSize: 12,
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '点选曲线查看数值。无记录留空，不等于 0 km 或漏训；{0}显示已记录合计。休息、力量和交叉训练不计入计划跑量，比赛计入。实际包含计划日期范围内的所有跑步，同日多次相加，按本地开始日期归属；手动完成不生成里程。'.trArgs([_weekly ? (groupedWeeks ? '分段'.tr : '按周'.tr) : '按日'.tr]),
            style: appTextStyle(
              p,
              fontSize: 11,
              color: p.textSecondary,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric(AppPalette p, String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: appTextStyle(p, fontSize: 12, color: p.textSecondary)),
      const SizedBox(height: 4),
      Text(
        value,
        style: appTextStyle(p, fontSize: 20, fontWeight: FontWeight.w700),
      ),
    ],
  );

  Widget _legend(
    AppPalette p,
    Color color,
    String label, {
    bool dashed = false,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: 24,
        child: Row(
          children: List.generate(
            dashed ? 3 : 1,
            (_) => Expanded(
              child: Container(
                margin: EdgeInsets.only(right: dashed ? 3 : 0),
                height: 2,
                color: color,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: appTextStyle(p, fontSize: 12, color: p.textSecondary)),
    ],
  );
}

class TrainingDistancePainter extends CustomPainter {
  TrainingDistancePainter({
    required this.points,
    required this.selectedIndex,
    required this.palette,
    required this.labelSize,
  });

  final List<TrainingDistancePoint> points;
  final int selectedIndex;
  final AppPalette palette;
  final double labelSize;

  static double axisMaximum(Iterable<TrainingDistancePoint> points) {
    var maximum = 0.0;
    for (final point in points) {
      maximum = math.max(
        maximum,
        math.max(point.plannedKm ?? 0, point.actualKm ?? 0),
      );
    }
    if (maximum <= 0) return 1;
    final step = _axisStep(maximum);
    return (maximum / step).ceil() * step;
  }

  static double _axisStep(double maximum) {
    final magnitude = math
        .pow(10, (math.log(maximum / 4) / math.ln10).floor())
        .toDouble();
    final rough = maximum / 4 / magnitude;
    return (rough <= 1
            ? 1
            : rough <= 2
            ? 2
            : rough <= 5
            ? 5
            : 10) *
        magnitude;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final p = palette;
    final left = math.max(44.0, labelSize * 3.4);
    final top = labelSize + 12;
    final bottom = size.height - labelSize * 1.8 - 12;
    final right = size.width - 12;
    final maxKm = axisMaximum(points);
    double x(int i) => points.length == 1
        ? (left + right) / 2
        : left + (right - left) * i / (points.length - 1);
    double y(double km) => bottom - (bottom - top) * km / maxKm;
    final grid = Paint()
      ..color = p.stroke
      ..strokeWidth = 1;
    final step = _axisStep(maxKm);
    final precision = step >= 1
        ? 0
        : (-math.log(step) / math.ln10).ceil().clamp(1, 4);
    for (var tick = 0; tick <= (maxKm / step).round(); tick++) {
      final value = step * tick;
      final at = y(value);
      canvas.drawLine(Offset(left, at), Offset(right, at), grid);
      _text(
        canvas,
        value.toStringAsFixed(precision),
        Offset(0, at - labelSize * .65),
        left - 6,
        p.textSecondary,
        TextAlign.right,
      );
    }
    _text(
      canvas,
      'km',
      Offset(0, 0),
      left - 6,
      p.textSecondary,
      TextAlign.right,
    );
    canvas.drawLine(
      Offset(x(selectedIndex), top),
      Offset(x(selectedIndex), bottom),
      Paint()
        ..color = p.textMuted
        ..strokeWidth = 1,
    );
    void drawSeries(bool actual) {
      Offset? previous;
      final color = actual ? p.actionForeground : p.textSecondary;
      final paint = Paint()
        ..color = color
        ..strokeWidth = actual ? 2.5 : 2
        ..style = PaintingStyle.stroke;
      for (var i = 0; i < points.length; i++) {
        final km = actual ? points[i].actualKm : points[i].plannedKm;
        if (km == null) {
          previous = null;
          continue;
        }
        final current = Offset(x(i), y(km));
        if (previous != null) {
          if (actual) {
            canvas.drawLine(previous, current, paint);
          } else {
            final vector = current - previous;
            final distance = vector.distance;
            for (var d = 0.0; d < distance; d += 10) {
              canvas.drawLine(
                previous + vector * (d / distance),
                previous + vector * (math.min(d + 6, distance) / distance),
                paint,
              );
            }
          }
        }
        canvas.drawCircle(
          current,
          i == selectedIndex ? 4.5 : 3,
          Paint()..color = actual ? color : p.surface,
        );
        canvas.drawCircle(current, i == selectedIndex ? 4.5 : 3, paint);
        previous = current;
      }
    }

    drawSeries(false);
    drawSeries(true);
    final labelWidth = math.max(48.0, labelSize * 4.8);
    final maxLabels = math.max(2, ((right - left) / labelWidth).floor());
    final stride = math.max(1, ((points.length - 1) / (maxLabels - 1)).ceil());
    for (var i = 0; i < points.length; i++) {
      if (i % stride != 0 && i != points.length - 1) continue;
      // Avoid a crowded final pair when the last point is off the normal stride.
      if (i != points.length - 1 && points.length - 1 - i < stride && i != 0) {
        continue;
      }
      final date = points[i].start;
      final labelLeft = (x(i) - labelWidth / 2).clamp(
        0.0,
        size.width - labelWidth,
      );
      _text(
        canvas,
        '${date.month}/${date.day}',
        Offset(labelLeft, bottom + 10),
        labelWidth,
        p.textSecondary,
        TextAlign.center,
      );
    }
  }

  void _text(
    Canvas canvas,
    String value,
    Offset offset,
    double width,
    Color color,
    TextAlign align,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: appTextStyle(
          palette,
          fontSize: labelSize,
          color: color,
        ).copyWith(fontFamily: 'Noto Sans SC'),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: 1,
      ellipsis: '…',
    )..layout(minWidth: width, maxWidth: width);
    painter.paint(canvas, offset);
    painter.dispose();
  }

  @override
  bool shouldRepaint(covariant TrainingDistancePainter oldDelegate) => true;
}
