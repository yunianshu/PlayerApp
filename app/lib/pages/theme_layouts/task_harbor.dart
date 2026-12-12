part of 'task_layouts.dart';

class _Harbor extends StatefulWidget {
  const _Harbor({required this.data, required this.actions});
  final ThemeLayoutData data;
  final ThemeLayoutActions actions;

  @override
  State<_Harbor> createState() => _HarborState();
}

class _HarborState extends State<_Harbor> {
  bool _after = false;

  Widget _mode(BuildContext context, bool after) {
    final c = context.colors;
    final selected = _after == after;
    return Semantics(
      selected: selected,
      child: TextButton(
        key: ValueKey(after ? 'harbor-after' : 'harbor-before'),
        onPressed: () => setState(() => _after = after),
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 54),
          foregroundColor: selected ? c.heroA : c.heroInk,
          backgroundColor: selected ? c.heroAccent : c.heroA,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
          shape: const RoundedRectangleBorder(),
        ),
        child: Text((after ? '跑后' : '跑前').tr, textAlign: TextAlign.center),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data, act = widget.actions, c = context.colors;
    final course = _after ? stretchCourse : warmupCourse;
    final selected = Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('跑步课程'.tr, style: TextStyle(color: c.heroMuted, fontSize: 13)),
          Text(
            course.title.tr,
            style: titleStyle(c, color: c.heroInk, size: 27),
          ),
          const SizedBox(height: 4),
          Text(
            _summary(course),
            style: numberStyle(c, size: 15, color: c.heroAccent),
          ),
          const SizedBox(height: 12),
          CoursePoseStrip(course: course),
          const SizedBox(height: 12),
          _CourseStart(course, act),
        ],
      ),
    );
    final recent = d.runs.isEmpty ? null : d.runs.last;
    return Column(
      key: const ValueKey('harbor-home'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TaskHeading('出门前'.tr, d.today),
        ClipRRect(
          borderRadius: BorderRadius.circular(c.radius),
          child: ColoredBox(
            color: c.heroA,
            child: LayoutBuilder(
              builder: (context, box) {
                final scale = MediaQuery.textScalerOf(context);
                if (box.maxWidth < scale.scale(218)) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: _mode(context, false)),
                          Expanded(child: _mode(context, true)),
                        ],
                      ),
                      selected,
                    ],
                  );
                }
                final railWidth = scale.scale(61);
                return Stack(
                  children: [
                    Padding(
                      padding: EdgeInsetsDirectional.only(end: railWidth),
                      child: selected,
                    ),
                    PositionedDirectional(
                      end: 0,
                      top: 0,
                      bottom: 0,
                      width: railWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _mode(context, false)),
                          Expanded(child: _mode(context, true)),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.symmetric(horizontal: BorderSide(color: c.stroke)),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final plan = _HarborReadout(
                '今日课表'.tr,
                _taskName(d),
                d.todayTask?.isRun == true
                    ? '${_km(d.todayTask!.km)} km'
                    : null,
                act.openTraining,
              );
              final week = _HarborReadout(
                '本周里程'.tr,
                '周目标 {0} km'.trArgs([_km(d.goalKm)]),
                '${d.weekKm.toStringAsFixed(1)} km',
                act.openStats,
              );
              if (box.maxWidth < MediaQuery.textScalerOf(context).scale(215)) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    plan,
                    Divider(height: 1, color: c.stroke),
                    week,
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: plan),
                    VerticalDivider(width: 1, thickness: 1, color: c.stroke),
                    Expanded(child: week),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        _TaskAction(
          '比较两门课程'.tr,
          () => _openTask(context, _HarborCourses(actions: act, first: course)),
          subtitle: "${'跑前热身'.tr} · ${'跑后拉伸'.tr}",
          icon: Icons.view_column_outlined,
        ),
        _TaskAction(
          '本周最近记录'.tr,
          recent == null ? act.openHistory : () => act.openRecord(recent),
          subtitle: recent == null
              ? '暂无记录'.tr
              : '${_shortDate(context, recent.start)} · ${recent.distanceKm.toStringAsFixed(1)} km',
        ),
      ],
    );
  }
}

class _HarborReadout extends StatelessWidget {
  const _HarborReadout(this.label, this.caption, this.value, this.onTap);
  final String label, caption;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 13, color: c.textSecondary)),
            if (value != null) Text(value!, style: numberStyle(c, size: 27)),
            Text(caption, style: TextStyle(color: c.textPrimary)),
          ],
        ),
      ),
    );
  }
}

class _HarborCourses extends StatelessWidget {
  const _HarborCourses({required this.actions, required this.first});
  final ThemeLayoutActions actions;
  final AssistCourse first;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final other = first == warmupCourse ? stretchCourse : warmupCourse;
    return _TaskPage(
      '比较两门课程'.tr,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final course in [first, other])
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.surface,
                  border: Border(left: BorderSide(color: c.accent, width: 4)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(course.title.tr, style: titleStyle(c, size: 22)),
                      Text(
                        _summary(course),
                        style: numberStyle(c, color: c.actionForeground),
                      ),
                      const SizedBox(height: 8),
                      CoursePoseStrip(course: course),
                      const SizedBox(height: 9),
                      Text(
                        (course == warmupCourse
                                ? '从原地慢跑开始，逐步活动全身'
                                : '静态拉伸主要肌群，配合深呼吸帮助身体恢复')
                            .tr,
                      ),
                      const SizedBox(height: 10),
                      _CourseStart(course, actions),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
