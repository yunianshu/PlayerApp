import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../core/theme_controller.dart';
import 'common.dart';
import 'mileage_trace.dart';
import 'run_instruments.dart';

/// 累计成绩与当前自然年的目标分开呈现，年度图表只使用今年的十二个月。
class RunnerProgress extends StatelessWidget {
  const RunnerProgress({
    super.key,
    required this.totals,
    required this.months,
    required this.yearGoal,
    required this.editGoal,
  }) : assert(months.length == 12);

  final (double, int, int)? totals;
  final List<double> months;
  final double yearGoal;
  final VoidCallback editGoal;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final distance = months.fold<double>(0, (sum, km) => sum + km);
    final progress = yearGoal > 0 ? (distance / yearGoal).clamp(0.0, 1.0) : 0.0;
    final goalFirst = switch (c.style) {
      AppThemeStyle.clay ||
      AppThemeStyle.citrus ||
      AppThemeStyle.rhythm ||
      AppThemeStyle.dusk ||
      AppThemeStyle.alpine ||
      AppThemeStyle.stopwatch => true,
      _ => false,
    };
    final record = _Lifetime(totals);
    final goal = Semantics(
      button: true,
      child: InkWell(
        key: const ValueKey('annual-goal-summary'),
        borderRadius: BorderRadius.circular(c.radius),
        onTap: editGoal,
        child: _goal(c, distance, progress),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        goalFirst ? goal : record,
        const SizedBox(height: 12),
        goalFirst ? record : goal,
      ],
    );
  }

  Widget _goal(AppPalette c, double km, double progress) {
    final plot = switch (c.style) {
      AppThemeStyle.alpine => MileagePlot.steps,
      AppThemeStyle.dusk => MileagePlot.stems,
      AppThemeStyle.dark => MileagePlot.splits,
      AppThemeStyle.rhythm => MileagePlot.bars,
      _ => null,
    };
    final onHero =
        plot != null || c.isEditorial || c.style == AppThemeStyle.citrus;
    final fg = onHero ? c.heroInk : c.textPrimary;
    final accent = onHero ? c.heroAccent : c.actionForeground;
    final muted = onHero ? c.heroMuted : c.textSecondary;
    final track = onHero
        ? HeroTone(c).track
        : scaleAlpha(c.actionForeground, .16);
    final percent = Text(
      goalPercentage(progress),
      style: numberStyle(c, size: 22, color: accent),
    );
    final difference = yearGoal - km;
    final gap = difference.abs() < .05
        ? '${(difference.abs() * 1000).ceil()} m'
        : '${difference.abs().toStringAsFixed(1)} km';
    final remaining = difference == 0
        ? '年度目标已达成'.tr
        : (difference > 0 ? '还差 {0}' : '超出目标 {0}').trArgs([gap]);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${km.toStringAsFixed(1)} / ${Prefs.formatGoal(yearGoal)} km',
          style: numberStyle(c, size: 17, color: fg),
        ),
        const SizedBox(height: 4),
        Text(remaining, style: appTextStyle(c, fontSize: 12, color: muted)),
      ],
    );
    final circular =
        c.style == AppThemeStyle.light || c.style == AppThemeStyle.stopwatch;
    final lanes = c.style == AppThemeStyle.clay;
    final title = Row(
      children: [
        Expanded(
          child: Text(
            '年度目标'.tr,
            style: sectionStyle(c, size: 16).copyWith(color: fg),
          ),
        ),
        if (!circular) ...[const SizedBox(width: 8), percent],
        const SizedBox(width: 10),
        Icon(Icons.edit_outlined, size: 17, color: muted),
      ],
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        const SizedBox(height: 12),
        if (circular)
          Row(
            children: [
              SizedBox.square(
                dimension: 80,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: CircularProgressIndicator(
                            value: progress,
                            color: accent,
                            strokeWidth: 6,
                            backgroundColor: track,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(13),
                      child: FittedBox(fit: BoxFit.scaleDown, child: percent),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(child: details),
            ],
          )
        else if (lanes)
          TrackFrame(ink: accent, progress: progress, child: details)
        else ...[
          details,
          const SizedBox(height: 12),
          if (c.style == AppThemeStyle.readout)
            ScaleRuler(value: km, max: yearGoal)
          else if (c.style == AppThemeStyle.citrus)
            GoalSegments(progress: progress, ink: accent, track: track)
          else
            GradientProgress(
              value: progress,
              trackColor: track,
              fillColor: accent,
            ),
          if (plot != null) ...[
            const SizedBox(height: 18),
            MileageTrace(km: months, plot: plot, tone: HeroTone(c), height: 40),
          ],
        ],
      ],
    );
    return onHero
        ? HeroCard(
            ornament: false,
            padding: const EdgeInsets.all(16),
            child: content,
          )
        : AppCard(child: content);
  }
}

typedef _PersonalStat = (String, String);

class _Lifetime extends StatelessWidget {
  const _Lifetime(this.totals);
  final (double, int, int)? totals;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final data = totals;
    final time = Duration(seconds: data?.$2 ?? 0);
    final stats = <_PersonalStat>[
      ('累计里程'.tr, data?.$1.toStringAsFixed(1) ?? '—'),
      ('总时长'.tr, data == null ? '—' : formatDuration(time)),
      ('累计次数'.tr, data?.$3.toString() ?? '—'),
    ];
    Widget amount(
      _PersonalStat item, {
      double size = 20,
      bool center = false,
      Color? color,
    }) {
      final primary = item == stats.first;
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: center ? Alignment.center : Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              item.$2,
              style: primary && size > 28
                  ? displayNumberStyle(
                      c,
                      size: size,
                      color: color ?? c.actionForeground,
                    )
                  : numberStyle(c, size: size, color: color),
            ),
            if (primary)
              Text(
                ' km',
                style: numberStyle(
                  c,
                  size: 13,
                  color: color ?? c.textSecondary,
                ),
              ),
          ],
        ),
      );
    }

    Widget label(_PersonalStat item, {Color? color, bool center = false}) =>
        Text(
          item.$1,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: appTextStyle(c, fontSize: 12, color: color ?? c.textSecondary),
        );
    Widget row(_PersonalStat r, {Color? ink}) => OverflowBar(
      spacing: 12,
      overflowSpacing: 2,
      alignment: MainAxisAlignment.spaceBetween,
      children: [
        label(r, color: ink),
        amount(r, color: ink),
      ],
    );
    final distance = stats.first;
    final ledger = Column(
      children: [
        for (final (i, r) in stats.indexed) ...[
          if (i > 0) Divider(height: 18, color: c.divider),
          row(r),
        ],
      ],
    );
    final narrow =
        MediaQuery.textScalerOf(context).scale(14) > 19 ||
        MediaQuery.sizeOf(context).width < 345;
    switch (c.style) {
      case AppThemeStyle.metro:
        return HeroCard(
          ornament: false,
          child: StationLine(
            ink: c.heroInk,
            stops: [for (final r in stats) row(r, ink: c.heroInk)],
          ),
        );
      case AppThemeStyle.blueprint:
        return Table(
          border: TableBorder.all(color: c.stroke),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            for (final r in stats)
              TableRow(
                children: [
                  Padding(padding: const EdgeInsets.all(10), child: label(r)),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: amount(r, color: c.actionForeground),
                  ),
                ],
              ),
          ],
        );
      case AppThemeStyle.press:
      case AppThemeStyle.editorial:
      case AppThemeStyle.dark:
      case AppThemeStyle.harbor:
        final headline = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label(distance),
            const SizedBox(height: 4),
            amount(distance, size: c.isDark ? 62 : 48),
          ],
        );
        final remaining = Column(
          children: [row(stats[1]), const SizedBox(height: 9), row(stats[2])],
        );
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [headline, const SizedBox(height: 8), remaining],
          );
        }
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: c.textPrimary, width: c.isDark ? 0 : 2),
              bottom: BorderSide(color: c.textPrimary),
            ),
          ),
          child: Row(
            children: [
              Expanded(child: headline),
              const SizedBox(width: 16),
              Expanded(child: remaining),
            ],
          ),
        );
      case AppThemeStyle.journal:
      case AppThemeStyle.plum:
        return Container(
          padding: c.style == AppThemeStyle.plum
              ? const EdgeInsets.only(left: 14)
              : EdgeInsets.zero,
          decoration: c.style == AppThemeStyle.plum
              ? BoxDecoration(
                  border: Border(
                    left: BorderSide(color: c.actionForeground, width: 2),
                  ),
                )
              : null,
          child: ledger,
        );
      default:
        if (narrow) return ledger;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, item) in stats.indexed) ...[
                if (i != 0)
                  SizedBox(
                    height: 42,
                    child: VerticalDivider(color: c.stroke, width: 14),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      amount(item, center: true, size: 22),
                      const SizedBox(height: 5),
                      label(item, center: true),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
    }
  }
}
