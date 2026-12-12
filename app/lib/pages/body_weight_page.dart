import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/calendar.dart';
import '../core/theme.dart';
import '../services/body_weight_service.dart';
import '../widgets/ai_plan_design.dart';
import '../widgets/app_toast.dart';

String _formatKg(double kg) =>
    kg.toStringAsFixed((kg * 100).round() % 10 == 0 ? 1 : 2);

class BodyWeightPage extends StatefulWidget {
  const BodyWeightPage({
    super.key,
    this.service,
    this.now,
    this.openToday = false,
  });
  final BodyWeightService? service;
  final DateTime? now;
  final bool openToday;
  @override
  State<BodyWeightPage> createState() => _BodyWeightPageState();
}

class _BodyWeightPageState extends State<BodyWeightPage> {
  BodyWeightService get _service =>
      widget.service ?? BodyWeightService.instance;
  List<BodyWeightRecord> _records = [];
  bool _loading = true, _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load(openToday: widget.openToday);
  }

  Future<void> _load({bool openToday = false}) async {
    try {
      final result = await _service.snapshot();
      if (!mounted) return;
      setState(() {
        _records = result.records;
        _loading = false;
        _error = null;
      });
      if (openToday) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
          final today = BodyWeightRecord.dateKey(widget.now ?? DateTime.now());
          _edit(_records.where((record) => record.date == today).firstOrNull);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '体重记录读取失败，原数据未改动'.tr;
        });
      }
    }
  }

  Future<void> _edit([BodyWeightRecord? old]) async {
    final record = await showDialog<BodyWeightRecord>(
      context: context,
      builder: (ctx) => Theme(
        data: PlanDesign.theme(context),
        child: _WeightRecordDialog(
          old: old,
          records: _records,
          now: widget.now,
        ),
      ),
    );
    if (record == null || !mounted) return;
    await _mutate(
      () => _service.save(record, replace: old != null, now: widget.now),
    );
  }

  Future<void> _delete(BodyWeightRecord record) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => Theme(
        data: PlanDesign.theme(context),
        child: AlertDialog(
          title: Text('删除这条体重记录？'.tr),
          content: Text(
            '{0} · {1} kg\n删除后无法撤销，不会改变训练计划。'.trArgs([record.date, _formatKg(record.kg)]),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('取消'.tr),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('删除'.tr),
            ),
          ],
        ),
      ),
    );
    if (confirm == true && mounted) {
      await _mutate(() => _service.delete(record.date), deleting: true);
    }
  }

  Future<void> _mutate(
    Future<void> Function() action, {
    bool deleting = false,
  }) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (_) {
      if (mounted) {
        showAppToast(context, deleting ? '删除失败，请重试'.tr : '保存失败，原记录保持不变，请重试'.tr);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: PlanDesign.theme(context),
    child: Builder(
      builder: (context) {
        final p = PlanDesign.of(context).palette;
        final recent = _records
            .where(
              (r) =>
                  r.date.compareTo(
                    BodyWeightRecord.dateKey(
                      Calendar.addDays(widget.now ?? DateTime.now(), -89),
                    ),
                  ) >=
                  0,
            )
            .toList();
        return Scaffold(
          appBar: AppBar(title: Text('体重记录'.tr)),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: AppLayout.contentWidth),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      '记录变化，不给身体打分。'.tr,
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '数据默认仅保存在本机。只有主动生成或调整 AI 计划并勾选同意时，才发送最近 28 天的摘要。体重变化不会自动修改训练量。'.tr,
                      style: TextStyle(color: p.textSecondary, height: 1.6),
                    ),
                    const SizedBox(height: 20),
                    if (_loading)
                      const Center(child: CircularProgressIndicator())
                    else if (_error != null) ...[
                      Text(_error!),
                      TextButton(
                        onPressed: () {
                          setState(() => _loading = true);
                          _load(openToday: widget.openToday);
                        },
                        child: Text('重试'.tr),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        key: const Key('weight-add'),
                        onPressed: _busy ? null : () => _edit(),
                        icon: const Icon(Icons.add),
                        label: Text('记录体重'.tr),
                      ),
                      const SizedBox(height: 20),
                      if (_records.isNotEmpty) ...[
                        AnimatedSwitcher(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: current == null
                                ? previous
                                : [...previous, current],
                          ),
                          child: Text(
                            '${_formatKg(_records.last.kg)} kg',
                            key: ValueKey((
                              _records.last.date,
                              _records.last.kg,
                            )),
                            style: const TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          '最近一次 · {0}'.trArgs([_records.last.date]),
                          style: TextStyle(color: p.textSecondary),
                        ),
                        const SizedBox(height: 20),
                      ],
                      if (recent.isNotEmpty) ...[
                        Text('近 90 天实测记录'.tr),
                        const SizedBox(height: 12),
                        Semantics(
                          label:
                              '体重曲线图，横轴为真实日期，数值标在实测点上方，未记录的日期不推算。完整数值见下方记录列表。'.tr,
                          child: SizedBox(
                            height: 150,
                            child: CustomPaint(
                              painter: WeightTrendPainter(
                                recent,
                                p.actionForeground,
                                p.stroke,
                                p.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        Wrap(
                          alignment: recent.length == 1
                              ? WrapAlignment.center
                              : WrapAlignment.spaceBetween,
                          spacing: 8,
                          children: [
                            Text(recent.first.date),
                            if (recent.length > 1) Text(recent.last.date),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '曲线只把相邻实测点平滑相连；未记录的日期仍无数据，不推算每日数值。'.tr,
                          style: TextStyle(color: p.textMuted, fontSize: 12),
                        ),
                        const SizedBox(height: 24),
                      ],
                      if (_records.isEmpty)
                        Padding(
                          padding: EdgeInsets.all(24),
                          child: Text('还没有体重记录，从一次真实测量开始。'.tr),
                        ),
                      for (final record in _records.reversed)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${_formatKg(record.kg)} kg'),
                          subtitle: Text(record.date),
                          onTap: _busy ? null : () => _edit(record),
                          trailing: IconButton(
                            tooltip: '删除 {0} 的体重记录'.trArgs([record.date]),
                            onPressed: _busy ? null : () => _delete(record),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ),
                    ],
                    const SizedBox(height: 24),
                    Text(
                      '体重不是体能或恢复程度的判断标准。如果体重持续无意下降，或伴随不适，请寻求专业评估。'.tr,
                      style: TextStyle(color: p.textSecondary, height: 1.6),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Curve uses elapsed calendar days, not equally spaced record indexes. The
/// line is a monotone cubic (Fritsch–Carlson) through measured points only: it
/// never overshoots, so the drawing stays inside the measured weight range.
class WeightTrendPainter extends CustomPainter {
  final List<BodyWeightRecord> records;
  final Color color, grid, labelColor;
  WeightTrendPainter(this.records, this.color, this.grid, this.labelColor);
  static double dayPosition(
    BodyWeightRecord record,
    BodyWeightRecord first,
    BodyWeightRecord last,
  ) {
    final start = DateTime.parse(first.date);
    final span = Calendar.daysBetween(start, DateTime.parse(last.date));
    return span == 0
        ? .5
        : Calendar.daysBetween(start, DateTime.parse(record.date)) / span;
  }

  /// Monotone cubic sampling: passes exactly through every input point and
  /// never overshoots, so the curve draws no value that was not measured
  /// between two adjacent records.
  static List<Offset> smoothCurve(List<Offset> points) {
    final n = points.length;
    if (n < 3) return points;
    for (var i = 1; i < n; i++) {
      if (points[i].dx <= points[i - 1].dx) return points;
    }
    final h = List.generate(n - 1, (i) => points[i + 1].dx - points[i].dx);
    final slopes = List.generate(n - 1, (i) {
      final dy = points[i + 1].dy - points[i].dy;
      return h[i] == 0 ? 0.0 : dy / h[i];
    });
    final m = List<double>.filled(n, 0);
    m[0] = slopes[0];
    m[n - 1] = slopes[n - 2];
    for (var i = 1; i < n - 1; i++) {
      m[i] = slopes[i - 1] * slopes[i] <= 0
          ? 0
          : (slopes[i - 1] + slopes[i]) / 2;
    }
    for (var i = 0; i < n - 1; i++) {
      if (slopes[i] == 0) {
        m[i] = 0;
        m[i + 1] = 0;
        continue;
      }
      final a = m[i] / slopes[i];
      final b = m[i + 1] / slopes[i];
      final squared = a * a + b * b;
      if (squared > 9) {
        final tau = 3 / math.sqrt(squared);
        m[i] = tau * a * slopes[i];
        m[i + 1] = tau * b * slopes[i];
      }
    }
    final sampled = <Offset>[points.first];
    for (var i = 0; i < n - 1; i++) {
      final steps = math.max(1, (h[i] / 6).ceil());
      for (var s = 1; s <= steps; s++) {
        final t = s / steps, t2 = t * t, t3 = t2 * t;
        sampled.add(
          Offset(
            points[i].dx + h[i] * t,
            (2 * t3 - 3 * t2 + 1) * points[i].dy +
                (t3 - 2 * t2 + t) * h[i] * m[i] +
                (-2 * t3 + 3 * t2) * points[i + 1].dy +
                (t3 - t2) * h[i] * m[i + 1],
          ),
        );
      }
    }
    return sampled;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (records.isEmpty) return;
    const labelRoom = 18.0, bottom = 8.0;
    final low = records.map((r) => r.kg).reduce(math.min);
    final high = records.map((r) => r.kg).reduce(math.max);
    canvas.drawLine(
      Offset(8, size.height - bottom),
      Offset(size.width - 8, size.height - bottom),
      Paint()..color = grid,
    );
    Offset position(BodyWeightRecord record) => Offset(
      8 + dayPosition(record, records.first, records.last) * (size.width - 16),
      high == low
          ? (labelRoom + size.height - bottom) / 2
          : labelRoom +
                (high - record.kg) /
                    (high - low) *
                    (size.height - bottom - labelRoom - 2),
    );

    final points = records.map(position).toList();
    if (points.length > 1) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in smoothCurve(points).skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..isAntiAlias = true,
      );
    }
    final marker = Paint()..color = color;
    for (final point in points) {
      canvas.drawCircle(point, 2.5, marker);
    }
    _paintLabels(canvas, size, points);
  }

  /// Value labels sit above their measured point. First and last always show;
  /// middle ones only when horizontal room keeps neighbouring labels apart.
  void _paintLabels(Canvas canvas, Size size, List<Offset> points) {
    final painters = [
      for (final record in records)
        TextPainter(
          text: TextSpan(
            text: _formatKg(record.kg),
            style: TextStyle(
              color: labelColor,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(),
    ];
    double? lastEnd;
    final lastStart = points.last.dx - painters.last.width / 2;
    for (var i = 0; i < points.length; i++) {
      final start = points[i].dx - painters[i].width / 2;
      final end = points[i].dx + painters[i].width / 2;
      final isEdge = i == 0 || i == points.length - 1;
      final fitsAfterPrevious = lastEnd == null || start - lastEnd >= 6;
      final fitsBeforeLast = isEdge || end + 6 <= lastStart;
      if (isEdge || (fitsAfterPrevious && fitsBeforeLast)) {
        painters[i].paint(
          canvas,
          Offset(
            start.clamp(0, math.max(0, size.width - painters[i].width)),
            points[i].dy - painters[i].height - 3,
          ),
        );
        lastEnd = end;
      }
      painters[i].dispose();
    }
  }

  @override
  bool shouldRepaint(covariant WeightTrendPainter old) =>
      old.records != records ||
      old.color != color ||
      old.grid != grid ||
      old.labelColor != labelColor;
}

/// Own the controller until the dialog actually unmounts. A timer cannot
/// approximate route lifetime, especially while its exit animation is running.
class _WeightRecordDialog extends StatefulWidget {
  const _WeightRecordDialog({
    required this.old,
    required this.records,
    this.now,
  });
  final BodyWeightRecord? old;
  final List<BodyWeightRecord> records;
  final DateTime? now;
  @override
  State<_WeightRecordDialog> createState() => _WeightRecordDialogState();
}

class _WeightRecordDialogState extends State<_WeightRecordDialog> {
  late String date;
  late final TextEditingController controller;
  final form = GlobalKey<FormState>();
  @override
  void initState() {
    super.initState();
    date =
        widget.old?.date ??
        BodyWeightRecord.dateKey(widget.now ?? DateTime.now());
    controller = TextEditingController(text: widget.old?.kg.toString() ?? '');
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final compact = media.size.width < 360 && media.textScaler.scale(14) >= 21;
    final day = DateTime.parse(date);
    final dates = MaterialLocalizations.of(context);
    final dateHint = Text(
      widget.old == null ? '选择测量日期'.tr : '日期固定；修改后会替换当天记录'.tr,
    );
    return AlertDialog(
      insetPadding: compact
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 24)
          : null,
      title: Text(widget.old == null ? '记录体重'.tr : '编辑体重'.tr),
      content: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  dates.formatCompactDate(day),
                  key: const Key('weight-measurement-date'),
                  semanticsLabel: dates.formatFullDate(day),
                ),
                subtitle: compact
                    ? Row(
                        children: [
                          const Icon(Icons.calendar_month_outlined, size: 20),
                          const SizedBox(width: 8),
                          Expanded(child: dateHint),
                        ],
                      )
                    : dateHint,
                trailing: compact
                    ? null
                    : const Icon(Icons.calendar_month_outlined),
                onTap: widget.old != null
                    ? null
                    : () async {
                        final chosen = await showDatePicker(
                          context: context,
                          initialDate: day,
                          firstDate: DateTime(1900),
                          lastDate: widget.now ?? DateTime.now(),
                          builder: (ctx, child) => Theme(
                            data: PlanDesign.theme(context),
                            child: child!,
                          ),
                        );
                        if (chosen != null && mounted) {
                          setState(
                            () => date = BodyWeightRecord.dateKey(chosen),
                          );
                        }
                      },
              ),
              TextFormField(
                key: const Key('weight-kg'),
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: '体重（kg）'.tr,
                  helperText: '每天保留一条记录，不设置目标体重'.tr,
                  helperMaxLines: 5,
                  errorMaxLines: 5,
                ),
                validator: (value) {
                  final kg = double.tryParse(value?.trim() ?? '');
                  if (kg == null) return '请输入体重（kg）'.tr;
                  try {
                    BodyWeightRecord(
                      date: date,
                      kg: kg,
                    ).validate(now: widget.now);
                  } catch (_) {
                    return '请核对输入，支持 20–500 kg'.tr;
                  }
                  if (widget.old == null &&
                      widget.records.any((r) => r.date == date)) {
                    return '当天已有记录，请取消后编辑当天记录'.tr;
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('取消'.tr),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(
                context,
                BodyWeightRecord(
                  date: date,
                  kg: double.parse(controller.text.trim()),
                ),
              );
            }
          },
          child: Text('保存'.tr),
        ),
      ],
    );
  }
}
