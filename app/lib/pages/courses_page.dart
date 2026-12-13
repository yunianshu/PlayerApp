import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/theme_controller.dart';
import '../services/courses.dart';
import '../widgets/exercise_video.dart';
import '../widgets/common.dart';
import 'course_page.dart';

/// 跑前或跑后选课时，先比较动作数和所需时间。
class CoursesPage extends StatelessWidget {
  const CoursesPage({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<LocaleController>();
    return Scaffold(
      body: Backdrop(
        child: SafeArea(
          top: false,
          bottom: false,
          child: ListView(
            physics: dampedPhysics,
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.of(context).padding.top + 8,
              20,
              tabScrollBottomPadding(context),
            ),
            children: [
              PageHeading(title: '跑步课程'.tr),
              const SizedBox(height: 16),
              _CourseCard(
                course: warmupCourse,
                finishedTitle: '热身完成！',
                cover: 'assets/exercises/warmup_course_cover.jpg',
                intro: '从原地慢跑开始，逐步活动全身'.tr,
              ),
              const SizedBox(height: 12),
              _CourseCard(
                course: stretchCourse,
                finishedTitle: '拉伸完成！',
                cover: 'assets/exercises/bend_left_hamstring_stretch.png',
                intro: '静态拉伸主要肌群，配合深呼吸帮助身体恢复'.tr,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.course,
    required this.finishedTitle,
    required this.cover,
    required this.intro,
  });

  final AssistCourse course;
  final String finishedTitle;
  final String cover;
  final String intro;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: EdgeInsets.zero,
      child: MergeSemantics(
        child: Semantics(
          button: true,
          hint: '开始课程'.tr,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: ValueKey(course.title),
              borderRadius: BorderRadius.circular(c.radius),
              onTap: () =>
                  Navigator.of(context)
                      .push(CoursePage.route(course, finishedTitle)),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: LayoutBuilder(builder: _layout),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _layout(BuildContext context, BoxConstraints constraints) {
    final c = context.colors;
    final summary = '{0} 个动作 · {1}'.trArgs([
      course.steps.length,
      formatDuration(course.total),
    ]);
    final compact =
        constraints.maxWidth < MediaQuery.textScalerOf(context).scale(240);
    final description = Text(
      intro,
      style: TextStyle(fontSize: 13, color: c.textSecondary),
    );
    if (c.usesCourseAtlas) {
      return _AtlasCourseLayout(course: course, intro: intro, summary: summary);
    }
    final before = course == warmupCourse;
    final name = Text(
      course.title.tr,
      style: titleStyle(c, size: c.isEditorial ? 28 : 22),
    );
    final timing = Text(
      summary,
      style: appTextStyle(
        c,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: c.actionForeground,
      ),
    );
    final play = Icon(
      Icons.play_arrow_rounded,
      size: 24,
      color: c.actionForeground,
    );
    const space = SizedBox(height: 10);
    Widget image(double width, {double? height}) => ClipRRect(
      borderRadius: BorderRadius.circular(c.chipRadius),
      child: SizedBox(
        width: width,
        height: height ?? width * 1.14,
        child: Image.asset(
          cover,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, error, stack) => ColoredBox(
            color: c.surface2,
            child: Icon(Icons.directions_run, color: c.actionForeground),
          ),
        ),
      ),
    );
    Widget column(List<Widget> parts) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: parts);
    Widget next(Widget child) => Row(
      children: [
        Expanded(child: child),
        const SizedBox(width: 6),
        play,
      ],
    );
    Widget rule() => Divider(height: 1, color: c.stroke);
    Widget media(Widget body, {bool reverse = false, double width = 110}) {
      final photo = image(compact ? 78 : width);
      if (compact) {
        return column([
          Row(
            children: [
              photo,
              const SizedBox(width: 14),
              Expanded(child: name),
            ],
          ),
          space,
          body,
        ]);
      }
      return Row(
        children: [
          if (!reverse) ...[photo, const SizedBox(width: 16)],
          Expanded(child: body),
          if (reverse) ...[const SizedBox(width: 16), photo],
        ],
      );
    }

    Widget action({bool vivid = false}) => Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: vivid ? c.accent : c.accentSoft,
        borderRadius: BorderRadius.circular(c.chipRadius),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.play_arrow_rounded,
            size: 21,
            color: vivid ? c.onAccentSolid : c.actionForeground,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '开始课程'.tr,
              style: appTextStyle(
                c,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: vivid ? c.onAccentSolid : c.actionForeground,
              ),
            ),
          ),
        ],
      ),
    );
    final maxSeconds = course.steps.fold<int>(
      1,
      (max, step) => max > step.seconds ? max : step.seconds,
    );
    final layout = switch (c.style) {
      AppThemeStyle.light => media(
        column([
          if (!compact) ...[name, const SizedBox(height: 4)],
          timing,
          space,
          description,
          const SizedBox(height: 14),
          action(),
        ]),
        width: 120,
      ),
      AppThemeStyle.dark => column([
        media(
          column([
            if (!compact) ...[name, space],
            timing,
            space,
            description,
          ]),
          reverse: true,
          width: 122,
        ),
        const SizedBox(height: 14),
        action(vivid: true),
      ]),
      AppThemeStyle.editorial => column([
        Container(height: 3, color: c.textPrimary),
        space,
        media(
          column([
            if (!compact) ...[name, space],
            description,
            space,
            DecoratedBox(
              decoration: BoxDecoration(color: c.accent),
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: next(timing),
              ),
            ),
          ]),
          reverse: !before,
          width: 130,
        ),
      ]),
      AppThemeStyle.readout => column([
        if (!compact) next(name),
        if (!compact) space,
        media(
          column([
            timing,
            space,
            _CourseSegments(course),
            space,
            description,
            if (compact) ...[space, action()],
          ]),
          width: 94,
        ),
      ]),
      AppThemeStyle.rhythm => column([
        if (!compact) ...[next(name), space],
        media(
          column([
            timing,
            space,
            SizedBox(
              height: 40,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final step in course.steps)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: FractionallySizedBox(
                          heightFactor: step.seconds / maxSeconds,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: c.actionForeground,
                              borderRadius: BorderRadius.circular(c.barRadius),
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            space,
            description,
            if (compact) ...[space, action()],
          ]),
          width: 106,
        ),
      ]),
      AppThemeStyle.journal => column([
        if (!compact) ...[
          Row(
            children: [
              Expanded(child: name),
              timing,
            ],
          ),
          space,
          rule(),
          space,
        ],
        media(
          column([
            if (compact) ...[timing, space],
            description,
            space,
            rule(),
            space,
            next(
              Text(
                '开始课程'.tr,
                style: titleStyle(c, size: 17, color: c.actionForeground),
              ),
            ),
          ]),
          reverse: true,
          width: 97,
        ),
      ]),
      _ => throw StateError('Missing course layout for ${c.style.name}'),
    };
    return KeyedSubtree(
      key: ValueKey('course-composition-${c.style.name}-${course.title}'),
      child: layout,
    );
  }
}

/// The three authentic poses represent the same steps on the home and course tabs.
class CoursePoseStrip extends StatelessWidget {
  const CoursePoseStrip({super.key, required this.course});
  final AssistCourse course;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final warmup = course == warmupCourse;
    final indices = warmup ? const [0, 2, 3] : const [0, 2, 4];
    return LayoutBuilder(
      builder: (context, box) {
        final height = ((box.maxWidth - 6) / 3).clamp(1.0, 144.0).toDouble();
        return ClipRRect(
          borderRadius: BorderRadius.circular(c.chipRadius),
          child: SizedBox(
            key: ValueKey('course-atlas-${course.title}'),
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final i in indices) ...[
                  if (i != indices.first) const SizedBox(width: 3),
                  Expanded(
                    child: ColoredBox(
                      color: c.surface2,
                      child: Image.asset(
                        warmup
                            ? course.steps[i].anim!.warmupPhoto
                            : course.steps[i].anim!.assetName,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                        errorBuilder: (_, error, stack) => Icon(
                          Icons.directions_run,
                          color: c.actionForeground,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AtlasCourseLayout extends StatelessWidget {
  const _AtlasCourseLayout({
    required this.course,
    required this.intro,
    required this.summary,
  });
  final AssistCourse course;
  final String intro, summary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final before = course == warmupCourse;
    final title = Text(course.title.tr, style: titleStyle(c, size: 21));
    final amount = Text(
      summary,
      style: numberStyle(c, size: 15, color: c.actionForeground),
    );
    final picture = CoursePoseStrip(course: course);
    final description = Text(
      intro,
      style: TextStyle(fontSize: 13, color: c.textSecondary),
    );
    const gap = SizedBox(height: 9);
    Widget column(List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    Widget heading() => Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 3,
      children: [title, amount],
    );
    Widget arrowNote() => Row(
      children: [
        Expanded(child: description),
        const SizedBox(width: 8),
        Icon(Icons.arrow_forward, size: 20, color: c.actionForeground),
      ],
    );
    final phase = (before ? '跑前' : '跑后').tr;
    Widget flag(String phrase) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      color: c.heroA,
      child: Text(phrase, style: titleStyle(c, size: 15, color: c.heroInk)),
    );
    Widget line(double weight) =>
        Divider(height: weight, thickness: weight, color: c.actionForeground);
    Widget rail(Widget child) => Container(
      padding: const EdgeInsetsDirectional.only(start: 11),
      decoration: BoxDecoration(
        border: BorderDirectional(start: BorderSide(color: c.accent, width: 3)),
      ),
      child: child,
    );
    Widget headerPanel(Widget child) => Container(
      color: c.surface2,
      padding: const EdgeInsets.all(9),
      child: child,
    );

    final Widget layout;
    switch (c.style) {
      case AppThemeStyle.alpine:
        // The course title sits above a surveyed margin of reference photos.
        layout = column([
          heading(),
          gap,
          rail(column([picture, gap, arrowNote()])),
        ]);
      case AppThemeStyle.harbor:
        layout = column([
          heading(),
          gap,
          LayoutBuilder(
            builder: (context, box) {
              final compact =
                  box.maxWidth < MediaQuery.textScalerOf(context).scale(218);
              if (compact) {
                return column([
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: flag(phase),
                  ),
                  picture,
                ]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: picture),
                  const SizedBox(width: 7),
                  flag(phase),
                ],
              );
            },
          ),
          gap,
          arrowNote(),
        ]);
      case AppThemeStyle.clay:
        layout = column([
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                before ? Icons.play_arrow : Icons.flag_outlined,
                color: c.actionForeground,
              ),
              const SizedBox(width: 8),
              Expanded(child: heading()),
            ],
          ),
          gap,
          line(3),
          const SizedBox(height: 3),
          line(1),
          gap,
          picture,
          gap,
          arrowNote(),
        ]);
      case AppThemeStyle.blueprint:
        layout = column([
          DecoratedBox(
            decoration: BoxDecoration(border: Border.all(color: c.stroke)),
            child: column([
              Padding(padding: const EdgeInsets.all(8), child: title),
              Divider(height: 1, color: c.stroke),
              headerPanel(
                Wrap(
                  spacing: 12,
                  runSpacing: 3,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text('课程时长'.tr, style: TextStyle(color: c.textSecondary)),
                    amount,
                  ],
                ),
              ),
              Padding(padding: const EdgeInsets.all(4), child: picture),
            ]),
          ),
          gap,
          arrowNote(),
        ]);
      case AppThemeStyle.stopwatch:
        final elapsed = formatDuration(course.total);
        final timeOffset = summary.indexOf(elapsed);
        final clockReading = Text.rich(
          TextSpan(
            children: [
              TextSpan(text: summary.substring(0, timeOffset)),
              TextSpan(
                text: elapsed,
                style: numberStyle(c, size: 29, color: c.actionForeground),
              ),
              TextSpan(text: summary.substring(timeOffset + elapsed.length)),
            ],
          ),
          style: numberStyle(c, size: 15, color: c.actionForeground),
        );
        layout = column([
          Row(
            children: [
              Icon(Icons.timer_outlined, size: 32, color: c.actionForeground),
              const SizedBox(width: 9),
              Expanded(child: column([title, clockReading])),
            ],
          ),
          gap,
          _CourseSegments(course),
          gap,
          picture,
          gap,
          arrowNote(),
        ]);
      case AppThemeStyle.dusk:
        layout = column([
          picture,
          headerPanel(column([heading(), gap, arrowNote()])),
        ]);
      case AppThemeStyle.press:
        layout = column([
          line(2),
          const SizedBox(height: 3),
          line(1),
          gap,
          heading(),
          gap,
          LayoutBuilder(
            builder: (context, box) {
              if (box.maxWidth < MediaQuery.textScalerOf(context).scale(260)) {
                return column([description, gap, picture]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: picture),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      decoration: BoxDecoration(
                        border: BorderDirectional(
                          start: BorderSide(color: c.stroke),
                        ),
                      ),
                      child: description,
                    ),
                  ),
                ],
              );
            },
          ),
        ]);
      case AppThemeStyle.citrus:
        layout = column([
          Wrap(
            spacing: 9,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(c.radius),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: amount,
                ),
              ),
              title,
            ],
          ),
          gap,
          picture,
          gap,
          arrowNote(),
        ]);
      case AppThemeStyle.metro:
        layout = column([
          Container(
            color: c.heroA,
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Icon(Icons.arrow_forward, color: c.heroAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    course.title.tr,
                    style: titleStyle(c, size: 21, color: c.heroInk),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: amount,
          ),
          picture,
          gap,
          line(2),
          gap,
          description,
        ]);
      case AppThemeStyle.plum:
        layout = rail(
          column([
            heading(),
            gap,
            description,
            gap,
            picture,
            const SizedBox(height: 6),
            Divider(height: 1, color: c.stroke),
          ]),
        );
      default:
        layout = column([heading(), gap, picture, gap, arrowNote()]);
    }
    return KeyedSubtree(
      key: ValueKey('course-composition-${c.style.name}-${course.title}'),
      child: layout,
    );
  }
}

/// Segment widths are proportional to the step durations in the live course.
class _CourseSegments extends StatelessWidget {
  const _CourseSegments(this.course);
  final AssistCourse course;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 6,
      child: Row(
        children: [
          for (var i = 0; i < course.steps.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              flex: course.steps[i].seconds,
              child: ColoredBox(
                color: i.isEven
                    ? context.colors.accent
                    : context.colors.accent2,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
