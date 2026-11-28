import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Weekly distance bars with persistent values. The enclosing card supplies
/// the km legend; each accessible bar also includes its own unit.
class WeeklyMileageChart extends StatelessWidget {
  const WeeklyMileageChart({
    super.key,
    required this.weeks,
    required this.palette,
  });

  final List<(String, double)> weeks;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    if (weeks.isEmpty) return const SizedBox.shrink();

    final c = palette;
    final distances = [
      for (final (_, km) in weeks) km.isFinite && km > 0 ? km : 0.0,
    ];
    final values = [for (final km in distances) km.toStringAsFixed(1)];
    final maxKm = distances.fold(0.01, math.max);
    final defaultStyle = DefaultTextStyle.of(context).style;
    final valueStyle = defaultStyle.merge(
      numberStyle(c, size: 11, weight: FontWeight.w600),
    );
    final dateStyle = defaultStyle.merge(
      TextStyle(fontSize: 9, color: c.textSecondary),
    );
    final textScaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);

    Size measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      final size = painter.size;
      painter.dispose();
      return size;
    }

    // Keep labels at the user's chosen text size. If eight columns no longer
    // fit, scrolling preserves every value instead of shrinking or clipping it.
    var columnWidth = 28.0;
    var valueHeight = 0.0;
    var dateHeight = 0.0;
    for (var i = 0; i < weeks.length; i++) {
      final valueSize = measure(values[i], valueStyle);
      final dateSize = measure(weeks[i].$1, dateStyle);
      columnWidth = math.max(
        columnWidth,
        math.max(valueSize.width, dateSize.width) + 8,
      );
      valueHeight = math.max(valueHeight, valueSize.height);
      dateHeight = math.max(dateHeight, dateSize.height);
    }
    const maxBarHeight = 78.0;
    final chartHeight = maxBarHeight + valueHeight + dateHeight + 10;

    return LayoutBuilder(
      builder: (context, constraints) {
        final minimumWidth = columnWidth * weeks.length;
        final chartWidth = constraints.hasBoundedWidth
            ? math.max(constraints.maxWidth, minimumWidth)
            : minimumWidth;
        return SingleChildScrollView(
          key: const ValueKey('weekly-mileage-scroll'),
          scrollDirection: Axis.horizontal,
          primary: false,
          child: SizedBox(
            width: chartWidth,
            height: chartHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < weeks.length; i++)
                  SizedBox(
                    width: chartWidth / weeks.length,
                    child: Semantics(
                      key: ValueKey('weekly-mileage-semantics-$i'),
                      label: '${weeks[i].$1}, ${values[i]} km',
                      excludeSemantics: true,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            values[i],
                            key: ValueKey('weekly-mileage-value-$i'),
                            style: valueStyle,
                            maxLines: 1,
                            softWrap: false,
                          ),
                          const SizedBox(height: 4),
                          TweenAnimationBuilder<double>(
                            tween: Tween(
                              begin: 0,
                              end: distances[i] <= 0
                                  ? 4.0
                                  : (distances[i] / maxKm * maxBarHeight)
                                        .clamp(8.0, maxBarHeight)
                                        .toDouble(),
                            ),
                            duration: const Duration(milliseconds: 450),
                            curve: Curves.easeOutCubic,
                            builder: (_, height, child) => Container(
                              key: ValueKey('weekly-mileage-bar-$i'),
                              width: 16,
                              height: height,
                              decoration: BoxDecoration(
                                // 当前周用「今天 / 当前」的强调色，其余柱子淡一档。
                                color: distances[i] <= 0
                                    ? c.tileFill
                                    : i == weeks.length - 1
                                    ? c.highlight
                                    : scaleAlpha(c.barColor, c.barMuted),
                                borderRadius: BorderRadius.circular(
                                  c.barRadius,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            weeks[i].$1,
                            style: dateStyle.copyWith(
                              color: i == weeks.length - 1
                                  ? c.actionForeground
                                  : c.textSecondary,
                            ),
                            maxLines: 1,
                            softWrap: false,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
