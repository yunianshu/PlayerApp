import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/theme_controller.dart';
import '../models/run_record.dart';
import 'common.dart';

/// 最近记录和月历史保持相同的读法。有自定义标题时仍保留开跑时间。
class RunListEntry extends StatelessWidget {
  const RunListEntry({
    super.key,
    required this.run,
    required this.when,
    required this.onTap,
  });
  final RunRecord run;
  final String when;
  final VoidCallback onTap;

  IconData _timeIcon() {
    if (run.isManual) return Icons.edit_note_rounded;
    final h = run.start.hour;
    if (h >= 5 && h < 8) return Icons.wb_twilight;
    if (h >= 8 && h < 17) return Icons.wb_sunny_outlined;
    if (h >= 17 && h < 20) return Icons.nights_stay_outlined;
    return Icons.dark_mode_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final title = run.displayTitle;
    final duration = formatDuration(Duration(seconds: run.durationS));
    final pace = '${formatPace(run.avgPaceSecPerKm)}/km';
    final distance = '${run.distanceKm.toStringAsFixed(2)} km';
    final human = title.isEmpty ? when : title;
    final heading = Text(
      human,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: titleStyle(c, size: 15),
    );
    final meta = appTextStyle(c, fontSize: 12, color: c.textSecondary);
    final instrument = c.style == AppThemeStyle.readout;
    final watch = c.style == AppThemeStyle.stopwatch;
    final grid = c.style == AppThemeStyle.blueprint;
    final bold = c.isDark || c.isEditorial || c.style == AppThemeStyle.press;
    final notebook =
        c.style == AppThemeStyle.plum || c.style == AppThemeStyle.journal;
    final highlight = Text(
      distance,
      style: bold
          ? displayNumberStyle(c, size: 24, color: c.actionForeground)
          : numberStyle(c, size: 17, color: c.actionForeground),
    );
    final elapsed = Text(
      duration,
      style: watch
          ? displayNumberStyle(c, size: 28, color: c.actionForeground)
          : meta,
    );
    final split = Text(pace, style: meta);
    final description = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading,
        if (title.isNotEmpty) Text(when, style: meta),
      ],
    );
    Widget info(List<Widget> details, {bool spread = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        description,
        const SizedBox(height: 5),
        Wrap(
          spacing: 12,
          runSpacing: 5,
          alignment: spread ? WrapAlignment.spaceBetween : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: details,
        ),
      ],
    );
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: LayoutBuilder(
              builder: (context, box) {
                final narrow =
                    box.maxWidth < MediaQuery.textScalerOf(context).scale(264);
                if (narrow || instrument) {
                  return info([
                    if (watch) elapsed,
                    highlight,
                    if (!watch) elapsed,
                    split,
                  ], spread: instrument);
                }
                if (grid) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      description,
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final (i, cell) in [
                            highlight,
                            elapsed,
                            split,
                          ].indexed) ...[
                            if (i > 0)
                              SizedBox(
                                height: 24,
                                child: VerticalDivider(
                                  color: c.stroke,
                                  width: 20,
                                ),
                              ),
                            Expanded(
                              child: FittedBox(
                                alignment: i == 0
                                    ? Alignment.centerLeft
                                    : i == 1
                                    ? Alignment.center
                                    : Alignment.centerRight,
                                fit: BoxFit.scaleDown,
                                child: cell,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  );
                }
                final value = ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .39),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: watch ? elapsed : highlight,
                  ),
                );
                if (bold || watch) {
                  return Row(
                    children: [
                      value,
                      const SizedBox(width: 18),
                      Expanded(
                        child: info([
                          if (watch) Text(distance, style: meta) else elapsed,
                          split,
                        ]),
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    if (notebook)
                      Container(height: 36, width: 3, color: c.actionForeground)
                    else if (c.style == AppThemeStyle.metro)
                      Icon(
                        Icons.radio_button_checked,
                        size: 18,
                        color: c.actionForeground,
                      )
                    else
                      ListLeading(
                        icon: _timeIcon(),
                        date: run.start,
                        today: DateUtils.isSameDay(run.start, DateTime.now()),
                      ),
                    const SizedBox(width: 10),
                    Expanded(child: info([elapsed, split])),
                    const SizedBox(width: 6),
                    value,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
