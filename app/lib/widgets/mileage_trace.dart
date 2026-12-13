import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';

enum MileagePlot { steps, bars, stems, splits }

/// 自然周和月按天，年按月。缺跑的日期保留空位，不能把两次跑步拼成连续两天。
class MileageTrace extends StatelessWidget {
  const MileageTrace({
    super.key,
    required this.km,
    required this.plot,
    required this.tone,
    this.height = 52,
    this.axis = true,
  });

  final List<double> km;
  final MileagePlot plot;
  final HeroTone tone;
  final double height;
  final bool axis;

  String _tick(int i) {
    if (km.length == 7) return ['一', '二', '三', '四', '五', '六', '日'][i].tr;
    return '${i + 1}';
  }

  String get _title => plot == MileagePlot.steps
      ? '累计里程'.tr
      : km.length == 12
      ? '每月里程'.tr
      : '每日里程'.tr;

  String _description() {
    double total = 0;
    final values = <String>[];
    for (final (i, v) in km.indexed) {
      total += v;
      if (v > 0) {
        final label = km.length == 7
            ? ['周一', '周二', '周三', '周四', '周五', '周六', '周日'][i].tr
            : km.length == 12
            ? '{0}月'.trArgs([i + 1])
            : '{0}日'.trArgs([i + 1]);
        final value = plot == MileagePlot.steps ? total : v;
        values.add('$label ${value.toStringAsFixed(2)} km');
      }
    }
    return '$_title · ${values.isEmpty ? '0 km' : values.join('，'.tr)}';
  }

  @override
  Widget build(BuildContext context) {
    if (km.isEmpty) return const SizedBox.shrink();
    return Semantics(
      label: _description(),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (axis) ...[
            Text('$_title · km', style: tone.mutedText(size: 11)),
            const SizedBox(height: 6),
          ],
          SizedBox(
            height: height,
            child: CustomPaint(painter: _MileagePainter(km, plot, tone.number)),
          ),
          if (axis) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                for (var i = 0; i < km.length; i++)
                  if (km.length == 7 ||
                      i == 0 ||
                      (i + 1) % (km.length == 12 ? 3 : 5) == 0)
                    Expanded(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _tick(i),
                            style: tone.mutedText(size: 11),
                          ),
                        ),
                      ),
                    )
                  else
                    // 鸿蒙 Flutter 无法计算零宽文本的缩放比例，空刻度仍占一格。
                    const Spacer(),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 在已有趋势图及偏重表格的主题中，按天列出具体里程。无记录的天数保留空位。
class WeekMileageLog extends StatelessWidget {
  const WeekMileageLog({super.key, required this.km, required this.today});

  final List<double> km;
  final int today;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const days = ['一', '二', '三', '四', '五', '六', '日'];
    const full = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    Widget day(int i, double value, bool large) {
      final current = i == today;
      final distance = value > 0 ? value.toStringAsFixed(2) : '—';
      final label =
          "${current ? '${'今天'.tr} · ' : ''}${full[i].tr} · ${value.toStringAsFixed(2)} km";
      return Semantics(
        label: label,
        excludeSemantics: true,
        child: Tooltip(
          message: label,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
            decoration: BoxDecoration(
              color: current ? c.accentSoft : null,
              border: Border(
                top: BorderSide(color: current ? c.actionForeground : c.stroke),
                bottom: BorderSide(color: c.stroke),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    (large ? full : days)[i].tr,
                    style: appTextStyle(
                      c,
                      fontSize: 12,
                      color: current ? c.actionForeground : c.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    distance,
                    style: numberStyle(
                      c,
                      size: 14,
                      color: value > 0 ? c.textPrimary : c.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final large =
            box.maxWidth < MediaQuery.textScalerOf(context).scale(12) * 22;
        final columns = large ? (box.maxWidth < 300 ? 2 : 3) : 7;
        return Wrap(
          runSpacing: 6,
          children: [
            for (final (i, value) in km.take(7).indexed)
              SizedBox(
                width: box.maxWidth / columns,
                child: day(i, value, large),
              ),
          ],
        );
      },
    );
  }
}

class _MileagePainter extends CustomPainter {
  const _MileagePainter(this.values, this.plot, this.color);
  final List<double> values;
  final MileagePlot plot;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cumulative = plot == MileagePlot.steps;
    final max = cumulative
        ? values.fold<double>(0, (a, b) => a + b)
        : values.fold<double>(0, math.max);
    final w = size.width / values.length;
    final floor = size.height - 3;
    final pen = Paint()..color = scaleAlpha(color, .32);
    canvas.drawLine(Offset(0, floor), Offset(size.width, floor), pen);
    if (max <= 0 || !max.isFinite) return;
    final path = Path()..moveTo(0, floor);
    double total = 0;
    var previousY = floor;
    for (final (i, v) in values.indexed) {
      final x = (i + .5) * w;
      total += v;
      final y = floor - (floor - 4) * (cumulative ? total : v) / max;
      pen
        ..color = color
        ..style = PaintingStyle.fill;
      switch (plot) {
        case MileagePlot.steps:
          path
            ..lineTo(x, previousY)
            ..lineTo(x, y);
          previousY = y;
          if (v > 0) canvas.drawCircle(Offset(x, y), 3, pen);
        case MileagePlot.bars:
          final bar = math.min(w * .65, 24.0);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(
                x - bar / 2,
                v > 0 ? y : floor - 3,
                x + bar / 2,
                floor,
              ),
              Radius.circular(bar / 3),
            ),
            pen..color = scaleAlpha(color, v > 0 ? 1 : .2),
          );
        case MileagePlot.stems:
          if (v > 0) {
            canvas.drawLine(
              Offset(x, floor),
              Offset(x, y),
              pen..strokeWidth = 1.4,
            );
            canvas.drawCircle(Offset(x, y), math.min(3.7, w * .38), pen);
          } else {
            canvas.drawCircle(
              Offset(x, floor),
              1.5,
              pen..color = scaleAlpha(color, .5),
            );
          }
        case MileagePlot.splits:
          final lean = math.min(w * .21, 6.0);
          final top = v > 0 ? y : floor - 3;
          canvas.drawPath(
            Path()
              ..moveTo(x - w * .35, floor)
              ..lineTo(x - w * .35 + lean, top)
              ..lineTo(x + w * .35, top)
              ..lineTo(x + w * .35 - lean, floor)
              ..close(),
            pen..color = scaleAlpha(color, v > 0 ? 1 : .18),
          );
      }
    }
    if (cumulative) {
      path.lineTo(size.width, 4);
      canvas.drawPath(
        path,
        pen
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.drawPath(
        path
          ..lineTo(size.width, floor)
          ..close(),
        pen
          ..style = PaintingStyle.fill
          ..color = scaleAlpha(color, .10),
      );
    }
  }

  @override
  bool shouldRepaint(_MileagePainter old) =>
      old.plot != plot || old.color != color || !listEquals(old.values, values);
}
