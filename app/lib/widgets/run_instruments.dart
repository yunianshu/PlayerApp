import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// 未过终点前不能因四舍五入提前显示已达成。
String goalPercentage(double fraction) {
  if (fraction >= 1) return '100%';
  return '${(fraction * 100).round().clamp(0, 99)}%';
}

/// 秒针反映中央读数在当前分钟的位置，支持正计时和倒计时。
class ElapsedDial extends StatelessWidget {
  const ElapsedDial({
    super.key,
    required this.elapsedSeconds,
    required this.ink,
    required this.child,
    this.size = 148,
  });

  final int elapsedSeconds;
  final Color ink;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _SecondsPainter(elapsedSeconds % 60, ink),
      child: Padding(
        padding: EdgeInsets.all(size * .13),
        child: Center(
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        ),
      ),
    ),
  );
}

class _SecondsPainter extends CustomPainter {
  const _SecondsPainter(this.second, this.color);
  final int second;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide * .49;
    final pen = Paint()..strokeCap = StrokeCap.round;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.drawCircle(
      Offset.zero,
      r * .81,
      pen..color = scaleAlpha(color, .065),
    );
    for (var i = 0; i < 60; i++) {
      final major = i % 5 == 0;
      pen
        ..strokeWidth = major ? 2 : 1
        ..color = scaleAlpha(
          color,
          i <= second
              ? 1
              : major
              ? .6
              : .25,
        );
      canvas.drawLine(Offset(0, -r), Offset(0, -r * (major ? .88 : .94)), pen);
      if (i == second) {
        canvas.drawCircle(Offset(0, -r * .94), math.max(3, r * .045), pen);
      }
      canvas.rotate(math.pi / 30);
    }
  }

  @override
  bool shouldRepaint(_SecondsPainter old) =>
      old.second != second || old.color != color;
}

/// 跑道的中线按已完成的目标长度着色。无里程目标时仅画两条边线。
class TrackFrame extends StatelessWidget {
  const TrackFrame({
    super.key,
    required this.ink,
    required this.child,
    this.progress,
  });
  final Color ink;
  final Widget child;
  final double? progress;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _LanePainter(ink, progress),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 19, horizontal: 32),
      child: Center(child: child),
    ),
  );
}

class _LanePainter extends CustomPainter {
  const _LanePainter(this.color, this.progress);
  final Color color;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..color = scaleAlpha(color, .52);
    final radius = Radius.circular(size.shortestSide / 2);
    RRect lane(double inset) =>
        RRect.fromRectAndRadius(Offset.zero & size, radius).deflate(inset);
    for (final inset in [1.0, 9.0]) {
      canvas.drawRRect(lane(inset), pen);
    }
    if (progress == null || progress! <= 0) return;
    final path = Path()..addRRect(lane(5));
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress!.clamp(0.0, 1.0)),
      pen
        ..color = color
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_LanePainter old) =>
      old.progress != progress || old.color != color;
}

/// 每站与其实际读数处在同一行，字体增大后站距跟随内容变化。
class StationLine extends StatelessWidget {
  const StationLine({super.key, required this.ink, required this.stops});
  final Color ink;
  final List<Widget> stops;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, stop) in stops.indexed)
        CustomPaint(
          painter: _StationPainter(ink, i == 0, i == stops.length - 1),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 6, 0, 6),
            child: stop,
          ),
        ),
    ],
  );
}

class _StationPainter extends CustomPainter {
  const _StationPainter(this.ink, this.first, this.last);
  final Color ink;
  final bool first, last;
  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final pen = Paint()
      ..color = ink
      ..strokeWidth = 3;
    canvas.drawLine(
      Offset(7, first ? y + 6 : 0),
      Offset(7, last ? y - 6 : size.height),
      pen,
    );
    canvas.drawCircle(Offset(7, y), 5.5, pen..style = PaintingStyle.stroke);
    if (first) {
      canvas.drawCircle(Offset(7, y), 2, pen..style = PaintingStyle.fill);
    }
  }

  @override
  bool shouldRepaint(_StationPainter old) =>
      old.first != first || old.last != last || old.ink != ink;
}

/// 固定二十分格，每格代表目标的 5%，部分完成的格子只填充实际比例。
class GoalSegments extends StatelessWidget {
  const GoalSegments({
    super.key,
    required this.progress,
    required this.ink,
    required this.track,
  });
  final double progress;
  final Color ink, track;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < 20; i++)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1.4),
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                bottomRight: Radius.circular(12),
              ),
              child: ColoredBox(
                color: track,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: (20 * progress - i).clamp(0.0, 1.0),
                  child: Container(height: 21, color: ink),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
