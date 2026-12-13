import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/theme_controller.dart';
import '../models/run_record.dart';
import 'common.dart';
import 'route_painter.dart';
import 'run_instruments.dart';

/// 跑中、完赛和记录详情共享相同的数字层级，跑中指当前配速，回顾指平均配速。
class RunReadout extends StatelessWidget {
  const RunReadout.live({
    super.key,
    required this.km,
    required this.elapsed,
    required this.pace,
    required this.calories,
    this.goalKm,
  }) : record = null;

  RunReadout.review(RunRecord run, {super.key})
    : record = run,
      km = run.distanceKm,
      elapsed = Duration(seconds: run.durationS),
      pace = run.avgPaceSecPerKm,
      calories = run.calories,
      goalKm = null;

  final double km;
  final Duration elapsed;
  final double? pace;
  final int calories;
  final double? goalKm;
  final RunRecord? record;

  /// 横屏锁定时给三项即时读数各留一栏，避免在很矮的屏幕上缩小整列数字。
  Widget horizontal(BuildContext context) {
    final sheet = _ReadoutLayout(this, context.colors, false);
    return Row(
      children: [
        Expanded(flex: 5, child: sheet.distance(size: 70)),
        const SizedBox(width: 20),
        Expanded(flex: 4, child: sheet.reading(sheet.time, size: 36)),
        const SizedBox(width: 16),
        Expanded(flex: 4, child: sheet.reading(sheet.pace, size: 36)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final c = context.colors;
      final narrow =
          box.maxWidth < 290 || MediaQuery.textScalerOf(context).scale(16) > 22;
      final sheet = _ReadoutLayout(this, c, narrow);
      final run = record;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sheet.compose(),
          if (run != null) ...[
            const SizedBox(height: 12),
            sheet.rule(),
            const SizedBox(height: 12),
            sheet.pair(
              sheet.inline((
                '平均速度'.tr,
                formatSpeedKmh(run.avgSpeedKmh),
              ), size: 16),
              sheet.inline(('累计爬升'.tr, '${run.climbM.round()} m'), size: 16),
              gap: 24,
            ),
          ],
        ],
      );
    },
  );
}

typedef _Metric = (String, String);

class _ReadoutLayout {
  _ReadoutLayout(this.data, this.c, this.narrow);
  final RunReadout data;
  final AppPalette c;
  final bool narrow;
  bool get live => data.record == null;
  _Metric get time => ('时长'.tr, formatDuration(data.elapsed));
  _Metric get pace => (live ? '当前配速'.tr : '平均配速'.tr, formatPace(data.pace));
  _Metric get energy => ('卡路里'.tr, '${data.calories}');
  List<_Metric> get metrics => [time, pace, energy];

  Widget column(List<Widget> children, {double gap = 12}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, item) in children.indexed) ...[
        if (i > 0) SizedBox(height: gap),
        item,
      ],
    ],
  );

  Widget pair(
    Widget a,
    Widget b, {
    int left = 1,
    int right = 1,
    double gap = 14,
  }) => narrow
      ? column([a, b], gap: gap)
      : Row(
          children: [
            Expanded(flex: left, child: a),
            SizedBox(width: gap),
            Expanded(flex: right, child: b),
          ],
        );

  Widget rule({Color? ink, double weight = 1}) =>
      Container(height: weight, color: ink ?? c.stroke);

  Widget distance({
    double size = 74,
    Color? ink,
    bool center = false,
    bool vertical = false,
  }) {
    final color = ink ?? c.actionForeground;
    final number = Text(
      data.km.toStringAsFixed(2),
      style: displayNumberStyle(c, size: live ? size : size * .8, color: color),
    );
    final unit = Text(
      '公里'.tr,
      style: appTextStyle(
        c,
        fontSize: live ? 17 : 14,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: center ? Alignment.center : Alignment.centerLeft,
      child: vertical
          ? Column(mainAxisSize: MainAxisSize.min, children: [number, unit])
          : Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [number, const SizedBox(width: 9), unit],
            ),
    );
  }

  Widget reading(
    _Metric r, {
    double size = 25,
    Color? ink,
    Color? labelInk,
    bool center = false,
    bool valueFirst = false,
  }) {
    final label = Text(
      r.$1,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: appTextStyle(
        c,
        fontSize: 13,
        color: labelInk ?? c.textSecondary,
        fontWeight: FontWeight.w500,
      ),
    );
    final value = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: center ? Alignment.center : Alignment.centerLeft,
      child: Text(
        r.$2,
        style: numberStyle(c, size: size, color: ink ?? c.textPrimary),
      ),
    );
    return column(valueFirst ? [value, label] : [label, value], gap: 5);
  }

  Widget inline(_Metric r, {double size = 18, Color? ink, Color? labelInk}) =>
      OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        overflowAlignment: OverflowBarAlignment.start,
        spacing: 8,
        overflowSpacing: 2,
        children: [
          Text(
            r.$1,
            style: appTextStyle(
              c,
              fontSize: 13,
              color: labelInk ?? c.textSecondary,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              r.$2,
              style: numberStyle(c, size: size, color: ink ?? c.textPrimary),
            ),
          ),
        ],
      );

  Widget strip({
    Color? ink,
    Color? labelInk,
    bool first = false,
    bool left = false,
  }) => narrow
      ? column([
          for (final m in metrics)
            inline(m, size: 22, ink: ink, labelInk: labelInk),
        ], gap: 9)
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, m) in metrics.indexed) ...[
              if (i != 0) const SizedBox(width: 10),
              Expanded(
                child: reading(
                  m,
                  center: !left,
                  size: live ? 24 : 20,
                  ink: ink,
                  labelInk: labelInk,
                  valueFirst: first,
                ),
              ),
            ],
          ],
        );

  Widget field(
    Widget child, {
    Color? fill,
    EdgeInsetsGeometry? padding,
    BorderRadius? radius,
  }) => Container(
    padding: padding ?? const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: fill ?? c.surface,
      borderRadius: radius ?? BorderRadius.circular(c.radius),
    ),
    child: child,
  );

  Widget compose() {
    final goal = data.goalKm;
    final ratio = goal != null && goal.isFinite && goal > 0
        ? (data.km / goal).clamp(0.0, 1.0)
        : null;
    switch (c.style) {
      case AppThemeStyle.light:
        return column([
          distance(size: 84, center: true, vertical: live),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
            child: strip(first: true),
          ),
        ], gap: live ? 25 : 13);

      case AppThemeStyle.dark:
        return column([
          distance(size: 102),
          rule(ink: c.accent, weight: 3),
          pair(
            reading(time, size: 42),
            reading(pace, size: 42, ink: c.actionForeground),
          ),
          inline(energy, size: 20),
        ], gap: 15);

      case AppThemeStyle.editorial:
        return column([
          field(distance(size: 83, ink: c.onAccentSolid), fill: c.accent),
          pair(
            reading(pace, size: 37, valueFirst: true),
            column([inline(time), rule(), inline(energy)], gap: 7),
            left: 4,
            right: 5,
          ),
        ], gap: 16);

      case AppThemeStyle.readout:
        return AppCard(
          child: column([
            distance(size: 92, center: true),
            ScaleRuler(
              value: data.km,
              max: goal ?? ((data.km / 5).floor() + 1) * 5.0,
            ),
            pair(
              reading(time, center: true, size: 34),
              reading(pace, center: true, size: 34),
            ),
            rule(),
            inline(energy),
          ]),
        );

      case AppThemeStyle.rhythm:
        return column([
          field(
            pair(
              reading(time, size: 36, ink: c.heroInk, labelInk: c.heroMuted),
              reading(pace, size: 36, ink: c.heroInk, labelInk: c.heroMuted),
            ),
            fill: c.heroA,
          ),
          pair(
            distance(size: 68),
            reading(energy, size: 23),
            left: 5,
            right: 2,
          ),
        ], gap: 18);

      case AppThemeStyle.journal:
        return column([
          distance(size: 65),
          rule(ink: c.actionForeground, weight: 2),
          for (final m in metrics) ...[inline(m, size: live ? 28 : 23), rule()],
        ], gap: 10);

      case AppThemeStyle.alpine:
        return column([
          Row(
            children: [
              Icon(
                Icons.landscape_outlined,
                size: 34,
                color: c.actionForeground,
              ),
              const SizedBox(width: 10),
              Expanded(child: distance(size: 75)),
            ],
          ),
          pair(reading(time, size: 29), reading(pace, size: 29)),
          rule(),
          inline(energy),
        ]);

      case AppThemeStyle.harbor:
        return field(
          column([
            pair(
              distance(
                ink: c.heroAccent,
                size: 76,
                vertical: true,
                center: true,
              ),
              column([
                for (final m in metrics)
                  reading(
                    m,
                    size: live ? 25 : 20,
                    ink: c.heroInk,
                    labelInk: c.heroMuted,
                  ),
              ], gap: 10),
            ),
          ]),
          fill: c.heroA,
        );

      case AppThemeStyle.clay:
        return column([
          TrackFrame(
            ink: c.actionForeground,
            progress: ratio,
            child: distance(size: 82, center: true),
          ),
          strip(first: true),
        ], gap: 18);

      case AppThemeStyle.blueprint:
        return Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder.all(color: c.accentStroke),
          columnWidths: const {0: FlexColumnWidth(4), 1: FlexColumnWidth(6)},
          children: [
            TableRow(
              decoration: BoxDecoration(color: c.accentSoft),
              children: [
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text('距离'.tr, style: sectionStyle(c, size: 16)),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: distance(size: 64),
                ),
              ],
            ),
            for (final r in metrics)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      r.$1,
                      style: appTextStyle(
                        c,
                        fontSize: 14,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        r.$2,
                        style: numberStyle(c, size: live ? 30 : 23),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        );

      case AppThemeStyle.stopwatch:
        return pair(
          Center(
            child: ElapsedDial(
              elapsedSeconds: data.elapsed.inSeconds,
              ink: c.actionForeground,
              size: live ? 216 : 172,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    time.$1,
                    style: appTextStyle(
                      c,
                      fontSize: 14,
                      color: c.textSecondary,
                    ),
                  ),
                  Text(
                    time.$2,
                    style: numberStyle(c, size: 44, color: c.actionForeground),
                  ),
                ],
              ),
            ),
          ),
          column([
            distance(size: 56),
            rule(),
            reading(pace, size: 26),
            reading(energy, size: 21),
          ]),
          left: 6,
          right: 4,
        );

      case AppThemeStyle.dusk:
        return column([
          distance(size: 86, center: true),
          pair(
            field(
              reading(
                pace,
                size: 34,
                ink: c.onAccentSolid,
                labelInk: c.onAccentSolid,
                center: true,
              ),
              fill: c.accent,
            ),
            field(
              reading(
                time,
                size: 34,
                ink: c.heroAccent,
                labelInk: c.heroMuted,
                center: true,
              ),
              fill: c.heroA,
            ),
            gap: 8,
          ),
          inline(energy),
        ], gap: 18);

      case AppThemeStyle.press:
        return column([
          rule(ink: c.textPrimary, weight: 2),
          pair(
            distance(size: 73),
            column([for (final m in metrics) inline(m, size: 21)], gap: 8),
          ),
          rule(ink: c.textPrimary),
          rule(ink: c.textPrimary, weight: 2),
        ], gap: 8);

      case AppThemeStyle.citrus:
        return column([
          field(
            distance(size: 87, center: true, ink: c.heroAccent),
            fill: c.heroA,
            radius: const BorderRadius.only(
              topLeft: Radius.circular(64),
              bottomRight: Radius.circular(64),
            ),
            padding: const EdgeInsets.symmetric(vertical: 29, horizontal: 28),
          ),
          strip(first: true),
        ], gap: 18);

      case AppThemeStyle.metro:
        return field(
          StationLine(
            ink: c.heroInk,
            stops: [
              distance(ink: c.heroInk, size: 69),
              for (final r in metrics)
                inline(
                  r,
                  ink: c.heroInk,
                  labelInk: c.heroMuted,
                  size: live ? 25 : 21,
                ),
            ],
          ),
          fill: c.heroA,
        );

      case AppThemeStyle.plum:
        return column([
          Container(
            padding: const EdgeInsets.only(left: 16),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(width: 3, color: c.actionForeground),
              ),
            ),
            child: column([
              distance(size: 70),
              reading(time, size: 31, valueFirst: true),
            ]),
          ),
          rule(),
          pair(reading(pace, size: 23), reading(energy, size: 23)),
        ], gap: 16);
    }
  }
}

/// 轨迹获得独立的绘制区域，路线、终点都不会被文字或按钮挡住。
class RunOverview extends StatelessWidget {
  const RunOverview({
    super.key,
    required this.readout,
    required this.points,
    this.loading = false,
    this.compact = false,
  });

  final RunReadout readout;
  final List<RunPoint> points;
  final bool loading, compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final live = readout.record == null;
    if (readout.record?.isManual == true || (live && points.length < 2)) {
      return readout;
    }
    final mapFirst = switch (c.style) {
      AppThemeStyle.alpine ||
      AppThemeStyle.harbor ||
      AppThemeStyle.light ||
      AppThemeStyle.dusk ||
      AppThemeStyle.journal => !compact,
      _ => false,
    };
    final route = loading
        ? Center(
            child: SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: c.actionForeground,
              ),
            ),
          )
        : points.length < 2
        ? AppCard(
            child: Center(
              child: Text(
                '暂无可显示的轨迹'.tr,
                style: TextStyle(color: c.textSecondary),
              ),
            ),
          )
        : Semantics(
            image: true,
            label: '跑步轨迹'.tr,
            child: RepaintBoundary(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(c.radius),
                child: Container(
                  height: compact
                      ? 132
                      : mapFirst
                      ? 211
                      : 162,
                  decoration: BoxDecoration(gradient: mapGradient(c)),
                  child: CustomPaint(
                    painter: RoutePainter(points, strokeWidth: 3.5, palette: c),
                  ),
                ),
              ),
            ),
          );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 630 &&
            MediaQuery.textScalerOf(context).scale(16) <= 21) {
          return Row(
            children: [
              Expanded(child: mapFirst ? route : readout),
              const SizedBox(width: 24),
              Expanded(child: mapFirst ? readout : route),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            mapFirst ? route : readout,
            SizedBox(height: compact ? 12 : 18),
            mapFirst ? readout : route,
          ],
        );
      },
    );
  }
}
