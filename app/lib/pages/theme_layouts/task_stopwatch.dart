part of 'task_layouts.dart';

class _StopwatchHome extends StatelessWidget {
  const _StopwatchHome({required this.data, required this.actions});
  final ThemeLayoutData data;
  final ThemeLayoutActions actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      key: const ValueKey('stopwatch-home'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TaskHeading('跑前准备'.tr, data.today),
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(c.radius),
            border: Border.all(color: c.stroke),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    warmupCourse.title.tr,
                    style: titleStyle(c, size: 23),
                  ),
                ),
                const SizedBox(height: 8),
                _CourseDial(warmupCourse),
                const SizedBox(height: 8),
                _CourseStart(warmupCourse, actions),
                TextButton(
                  onPressed: () =>
                      _openTask(context, _IntervalPage(warmupCourse, actions)),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: c.actionForeground,
                  ),
                  child: Text('查看分段用时'.tr),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final before = _ClockKey(
              label: '今日课表'.tr,
              value: _taskName(data),
              onTap: actions.openTraining,
              icon: Icons.flag_outlined,
            );
            final after = _ClockKey(
              label: stretchCourse.title.tr,
              value: formatDuration(stretchCourse.total),
              onTap: () =>
                  _openTask(context, _IntervalPage(stretchCourse, actions)),
              icon: Icons.timer_outlined,
            );
            if (box.maxWidth < MediaQuery.textScalerOf(context).scale(220)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [before, const SizedBox(height: 6), after],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: before),
                  const SizedBox(width: 8),
                  Expanded(child: after),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 17),
        Text('本周活动'.tr, style: titleStyle(c, size: 19)),
        _TaskAction(
          '本周里程'.tr,
          actions.openStats,
          subtitle: _weekDistance(data),
        ),
        Wrap(
          spacing: 16,
          runSpacing: 5,
          children: [
            Text(
              '记录用时 {0}'.trArgs([
                formatDuration(Duration(seconds: data.weekSeconds)),
              ]),
            ),
            Text('记录 {0} 次'.trArgs([data.runs.length])),
          ],
        ),
        _TaskAction(
          '跑步课程'.tr,
          actions.openCourses,
          icon: Icons.video_library_outlined,
        ),
      ],
    );
  }
}

class _ClockKey extends StatelessWidget {
  const _ClockKey({
    required this.label,
    required this.value,
    required this.onTap,
    required this.icon,
  });
  final String label, value;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.surface2,
      borderRadius: BorderRadius.circular(c.chipRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(c.chipRadius),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: c.actionForeground, size: 19),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(color: c.textSecondary, fontSize: 13),
              ),
              Text(value, style: titleStyle(c, size: 17)),
            ],
          ),
        ),
      ),
    );
  }
}

class _CourseDial extends StatelessWidget {
  const _CourseDial(this.course);
  final AssistCourse course;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LayoutBuilder(
      builder: (context, box) {
        // The dial expands around its labels; at large text sizes the labels
        // move outside and the readout retains the requested text scale.
        final large = MediaQuery.textScalerOf(context).scale(16) > 23;
        final diameter = math.min(box.maxWidth, large ? 244.0 : 210.0);
        final label = '课程时长'.tr;
        final count = '{0} 个动作'.trArgs([course.steps.length]);
        return Semantics(
          label: '$label · ${formatDuration(course.total)} · $count',
          child: ExcludeSemantics(
            child: Column(
              children: [
                if (large)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(label),
                  ),
                SizedBox.square(
                  dimension: diameter,
                  child: CustomPaint(
                    painter: _DialTicks(c.actionForeground, c.stroke),
                    child: Padding(
                      padding: EdgeInsets.all(diameter * .135),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.heroA,
                          shape: BoxShape.circle,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (!large)
                              Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: c.heroMuted,
                                ),
                              ),
                            Text(
                              formatDuration(course.total),
                              style: numberStyle(
                                c,
                                size: large ? 34 : 47,
                                color: c.heroAccent,
                              ),
                            ),
                            if (!large)
                              Text(
                                count,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: c.heroMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (large)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(count),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DialTicks extends CustomPainter {
  const _DialTicks(this.ink, this.track);
  final Color ink, track;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), outer = size.shortestSide / 2 - 3;
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 60; i++) {
      final major = i % 5 == 0;
      final angle = math.pi * (i / 30 - .5);
      final direction = Offset(math.cos(angle), math.sin(angle));
      paint.color = major ? ink : track;
      paint.strokeWidth = major ? 2 : 1;
      canvas.drawLine(
        center + direction * (outer - (major ? 11 : 5)),
        center + direction * outer,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DialTicks oldDelegate) =>
      ink != oldDelegate.ink || track != oldDelegate.track;
}

class _IntervalPage extends StatelessWidget {
  const _IntervalPage(this.course, this.actions);
  final AssistCourse course;
  final ThemeLayoutActions actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    var elapsed = Duration.zero;
    final intervals = <Widget>[];
    for (final step in course.steps) {
      final start = elapsed;
      elapsed += Duration(seconds: step.seconds);
      intervals.add(
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.divider)),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(step.name.tr, style: titleStyle(c, size: 16)),
              Text(
                '${formatDuration(start)} – ${formatDuration(elapsed)}',
                style: numberStyle(c, size: 16, color: c.actionForeground),
              ),
            ],
          ),
        ),
      );
    }
    return _TaskPage(
      '分段用时'.tr,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(course.title.tr, style: titleStyle(c, size: 23)),
          const SizedBox(height: 5),
          Text(
            _summary(course),
            style: numberStyle(c, color: c.actionForeground),
          ),
          const SizedBox(height: 14),
          _CourseStart(course, actions),
          const SizedBox(height: 14),
          ...intervals,
        ],
      ),
    );
  }
}
