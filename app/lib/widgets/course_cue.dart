import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/theme_controller.dart';
import '../services/courses.dart';
import 'run_instruments.dart';

/// 每格对应一个动作。地铁站点等距，其余分隔宽度取自各动作的实际秒数。
class CourseSequence extends StatelessWidget {
  const CourseSequence({
    super.key,
    required this.course,
    required this.index,
    required this.remaining,
  });

  final AssistCourse course;
  final int index;
  final int remaining;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final station = c.style == AppThemeStyle.metro;
    final clay = c.style == AppThemeStyle.clay;
    final leaf = c.style == AppThemeStyle.citrus;
    final ink = c.actionForeground;
    final pale = scaleAlpha(ink, .14);
    Widget piece(int i, int duration) {
      final fraction = i < index
          ? 1.0
          : i > index
          ? 0.0
          : (1 - remaining / duration).clamp(0.0, 1.0);
      if (station) {
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(height: 2, color: i < index ? ink : pale),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < index ? ink : c.surface,
                border: Border.all(
                  color: i <= index ? ink : c.stroke,
                  width: 2,
                ),
              ),
            ),
            if (i == index) Icon(Icons.circle, size: 4, color: ink),
          ],
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1.4),
        child: ClipRRect(
          borderRadius: leaf
              ? const BorderRadius.only(
                  topLeft: Radius.circular(10),
                  bottomRight: Radius.circular(10),
                )
              : BorderRadius.circular(clay ? 6 : 0),
          child: ColoredBox(
            color: i == index ? scaleAlpha(ink, .38) : pale,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: fraction,
              child: Container(
                height: leaf
                    ? 11
                    : clay
                    ? 8
                    : 5,
                color: ink,
              ),
            ),
          ),
        ),
      );
    }

    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(left: 10, right: 10, bottom: 10),
        child: Row(
          children: [
            for (final (i, step) in course.steps.indexed)
              Expanded(
                flex: station ? 1 : step.seconds,
                child: piece(i, step.seconds),
              ),
          ],
        ),
      ),
    );
  }
}

/// 示范画面之外的动作提示。当前动作、要点以及可选的下一个动作共用课程来源。
class CourseCue extends StatelessWidget {
  const CourseCue({
    super.key,
    required this.course,
    required this.index,
    this.countdown,
  });
  final AssistCourse course;
  final int index;
  final Widget? countdown;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final step = course.steps[index];
    final next = index + 1 < course.steps.length
        ? course.steps[index + 1]
        : null;
    final ring = countdown;
    Widget name({Color? ink, double size = 23}) => Text(
      step.name.tr,
      key: const Key('course-step-heading'),
      style: titleStyle(c, size: size, color: ink),
    );
    final tip = Text(
      step.tip.tr,
      style: appTextStyle(
        c,
        fontSize: 15,
        color: c.textSecondary,
      ).copyWith(height: 1.45),
    );
    final follow = next == null
        ? null
        : Text(
            '下一动作 · {0}'.trArgs([next.name.tr]),
            style: appTextStyle(
              c,
              fontSize: 13,
              color: c.actionForeground,
              fontWeight: FontWeight.w600,
            ),
          );
    Widget stack(List<Widget> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in items.indexed) ...[
          if (i > 0) const SizedBox(height: 7),
          item,
        ],
      ],
    );
    Widget band(Widget child, {Color? fill}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      color: fill ?? c.surface2,
      child: child,
    );
    Widget marked({bool left = false}) => Row(
      children: [
        if (left && ring != null) ...[ring, const SizedBox(width: 14)],
        Expanded(child: stack([name(), tip])),
        if (!left && ring != null) ...[const SizedBox(width: 14), ring],
      ],
    );
    Widget ruled() => Divider(height: 1, color: c.actionForeground);
    final upcoming = follow == null ? const <Widget>[] : [follow];
    final content = switch (c.style) {
      AppThemeStyle.light => marked(),
      AppThemeStyle.dark => stack([
        marked(left: true),
        if (follow != null) ...[ruled(), follow],
      ]),
      AppThemeStyle.editorial => stack([
        band(name(ink: c.onAccentSolid, size: 24), fill: c.accent),
        Row(
          children: [
            Expanded(child: tip),
            if (ring != null) ...[const SizedBox(width: 10), ring],
          ],
        ),
      ]),
      AppThemeStyle.readout => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(border: Border.all(color: c.stroke)),
        child: marked(left: true),
      ),
      AppThemeStyle.rhythm => stack([
        marked(),
        if (follow != null) band(follow, fill: c.accentSoft),
      ]),
      AppThemeStyle.journal => stack([ruled(), marked(), ruled()]),
      AppThemeStyle.alpine => stack([
        Row(
          children: [
            Icon(Icons.landscape_outlined, color: c.actionForeground),
            const SizedBox(width: 8),
            Expanded(child: name()),
          ],
        ),
        tip,
        ...upcoming,
      ]),
      AppThemeStyle.harbor => stack([
        band(name(ink: c.heroInk), fill: c.heroA),
        tip,
      ]),
      AppThemeStyle.clay => stack([ruled(), ruled(), name(size: 26), tip]),
      AppThemeStyle.blueprint => LayoutBuilder(
        builder: (context, box) {
          final horizontal =
              box.maxWidth >= MediaQuery.textScalerOf(context).scale(19) * 17;
          final heading = band(name(size: 19));
          final body = Padding(padding: const EdgeInsets.all(10), child: tip);
          return Table(
            border: TableBorder.all(color: c.stroke),
            columnWidths: horizontal
                ? const {0: FlexColumnWidth(2), 1: FlexColumnWidth(3)}
                : null,
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: horizontal
                ? [
                    TableRow(children: [heading, body]),
                  ]
                : [
                    TableRow(children: [heading]),
                    TableRow(children: [body]),
                  ],
          );
        },
      ),
      AppThemeStyle.stopwatch => stack([name(), tip, ...upcoming]),
      AppThemeStyle.dusk => stack([
        name(ink: c.actionForeground, size: 26),
        band(tip),
      ]),
      AppThemeStyle.press => stack([
        ruled(),
        name(size: 25),
        ruled(),
        tip,
        ...upcoming,
      ]),
      AppThemeStyle.citrus => stack([
        name(),
        tip,
        if (follow != null) band(follow, fill: c.accentSoft),
      ]),
      AppThemeStyle.metro => StationLine(
        ink: c.actionForeground,
        stops: [
          stack([name(), tip]),
          ...upcoming,
        ],
      ),
      AppThemeStyle.plum => Container(
        padding: const EdgeInsets.only(left: 16),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: c.actionForeground, width: 2)),
        ),
        child: stack([name(size: 25), tip, ...upcoming]),
      ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      child: content,
    );
  }
}
