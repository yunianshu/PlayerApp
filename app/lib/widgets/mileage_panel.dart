import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../core/theme_controller.dart';
import 'common.dart';
import 'mileage_trace.dart';
import 'run_instruments.dart';

/// 首页、统计、历史共用同一组汇总语义。只在有明确里程目标时展示完成度。
class MileagePanel extends StatelessWidget {
  const MileagePanel({
    super.key,
    required this.title,
    required this.km,
    required this.seconds,
    required this.count,
    required this.buckets,
    this.calories,
    this.pace,
    this.goal,
  });

  final String title;
  final double km;
  final int seconds, count;
  final List<double> buckets;
  final int? calories;
  final double? pace, goal;

  bool get compact => calories == null && pace == null;
  double? get progress {
    final target = goal;
    if (target == null || target <= 0 || !target.isFinite || !km.isFinite) {
      return null;
    }
    return (km / target).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final inset = compact
        ? 14.0
        : c.isLight
        ? 20.0
        : 17.0;
    return HeroCard(
      ornament: false,
      padding: EdgeInsets.all(inset),
      child: LayoutBuilder(
        builder: (context, box) {
          final narrow =
              box.maxWidth < 252 ||
              MediaQuery.textScalerOf(context).scale(14) > 19;
          return _PanelLayout(this, HeroTone(c), narrow).compose();
        },
      ),
    );
  }
}

typedef _Reading = (String, String);

/// 侧栏、栏线、坐标轴和字号随布局变化。所有布局使用相同的日期和数值口径。
class _PanelLayout {
  _PanelLayout(this.data, this.tone, this.narrow);
  final MileagePanel data;
  final HeroTone tone;
  final bool narrow;
  AppPalette get c => tone.c;
  Color get line => scaleAlpha(tone.ink, .26);
  String get clock => formatDuration(Duration(seconds: data.seconds));
  List<_Reading> get readings => [
    ('时长'.tr, clock),
    ('次数'.tr, '${data.count}'),
    if (data.calories != null) ('消耗'.tr, '${data.calories} kcal'),
    if (data.pace != null) ('平均配速'.tr, formatPace(data.pace!)),
  ];
  bool get hasGoal => data.progress != null;
  String get percent => goalPercentage(data.progress ?? 0);

  Widget _stack(List<Widget> children, {double gap = 10}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, child) in children.indexed) ...[
        if (i > 0) SizedBox(height: gap),
        child,
      ],
    ],
  );

  Widget _split(
    Widget left,
    Widget right, {
    int first = 5,
    int second = 4,
    bool rule = false,
  }) {
    if (narrow) return _stack([left, right]);
    return Row(
      children: [
        Expanded(flex: first, child: left),
        const SizedBox(width: 14),
        Expanded(
          flex: second,
          child: rule
              ? Container(
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: line)),
                  ),
                  padding: const EdgeInsets.only(left: 14),
                  child: right,
                )
              : right,
        ),
      ],
    );
  }

  Widget _line({double width = 1}) => SizedBox(
    height: width,
    child: ColoredBox(color: line),
  );

  Widget _heading({bool center = false}) => Text(
    data.title,
    textAlign: center ? TextAlign.center : TextAlign.start,
    style: tone.labelText(size: 13).copyWith(color: tone.ink),
  );

  Widget _km(
    double size, {
    Alignment alignment = Alignment.centerLeft,
    bool unitBelow = false,
  }) {
    final distance = Text(
      data.km.toStringAsFixed(1),
      style: tone.numberText(size: data.compact ? size * .78 : size),
    );
    final unit = Text(
      '公里'.tr,
      style: tone.valueText(size: 15, weight: FontWeight.w600),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: unitBelow
          ? Column(mainAxisSize: MainAxisSize.min, children: [distance, unit])
          : Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [distance, const SizedBox(width: 7), unit],
            ),
    );
  }

  Widget _primary(double size, {bool center = false, bool unitBelow = false}) =>
      _stack([
        _heading(center: center),
        _km(
          size,
          alignment: center ? Alignment.center : Alignment.centerLeft,
          unitBelow: unitBelow,
        ),
      ], gap: 4);

  Widget _reading(
    _Reading r, {
    bool center = false,
    bool valueFirst = false,
    double size = 17,
  }) {
    final label = Text(
      r.$1,
      style: tone.mutedText(),
      textAlign: center ? TextAlign.center : TextAlign.left,
    );
    final value = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: center ? Alignment.center : Alignment.centerLeft,
      child: Text(r.$2, style: tone.valueText(size: size)),
    );
    return _stack(valueFirst ? [value, label] : [label, value], gap: 3);
  }

  Widget _row(_Reading r, {bool leader = false}) {
    final label = Text(r.$1, style: tone.mutedText(size: 13));
    final value = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text(r.$2, style: tone.valueText(size: 17)),
    );
    if (narrow || !leader) {
      return OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        overflowAlignment: OverflowBarAlignment.start,
        spacing: 10,
        overflowSpacing: 2,
        children: [label, value],
      );
    }
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * .4),
            child: label,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              child: _line(),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * .48),
            child: value,
          ),
        ],
      ),
    );
  }

  Widget _strip({
    List<_Reading>? items,
    bool center = false,
    bool valueFirst = false,
    bool ruled = false,
  }) {
    final stats = items ?? readings;
    if (narrow) {
      return _stack([for (final r in stats) _row(r, leader: true)], gap: 7);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, r) in stats.indexed) ...[
          if (i != 0)
            SizedBox(
              width: 10,
              child: ruled
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Container(color: line, width: 1, height: 36),
                    )
                  : null,
            ),
          Expanded(
            child: _reading(r, center: center, valueFirst: valueFirst),
          ),
        ],
      ],
    );
  }

  Widget _goal({bool drawBar = true, bool cells = false}) {
    final label = '${'目标'.tr} ${Prefs.formatGoal(data.goal!)} km';
    return _stack([
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        children: [
          Text(label, style: tone.mutedText()),
          Text(percent, style: tone.valueText(size: 14, color: tone.number)),
        ],
      ),
      if (drawBar)
        ExcludeSemantics(
          child: cells
              ? GoalSegments(
                  progress: data.progress!,
                  ink: tone.number,
                  track: tone.track,
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(c.barRadius),
                  child: LinearProgressIndicator(
                    minHeight: 6,
                    backgroundColor: tone.track,
                    color: tone.number,
                    value: data.progress,
                  ),
                ),
        ),
    ], gap: 6);
  }

  Widget _trace(MileagePlot plot, {double height = 46, bool axis = true}) =>
      MileageTrace(
        km: data.buckets,
        plot: plot,
        tone: tone,
        height: height,
        axis: axis,
      );

  Widget compose() {
    final facts = readings;
    switch (c.style) {
      case AppThemeStyle.light:
        return _stack([
          _primary(62),
          if (hasGoal) _goal(),
          DecoratedBox(
            decoration: BoxDecoration(
              color: tone.chip,
              borderRadius: BorderRadius.circular(c.chipRadius),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: _strip(center: true, ruled: true),
            ),
          ),
        ], gap: 14);

      case AppThemeStyle.dark:
        return _stack([
          _split(
            _primary(76),
            _trace(MileagePlot.splits, height: 54, axis: false),
            first: 3,
            second: 2,
          ),
          if (hasGoal) _goal() else _line(width: 2),
          _strip(valueFirst: true),
        ], gap: 14);

      case AppThemeStyle.editorial:
        return _stack([
          _split(
            _primary(79),
            _stack([
              for (final r in facts) _reading(r, valueFirst: true, size: 20),
            ]),
            first: 3,
            second: 2,
            rule: true,
          ),
          if (hasGoal) _goal(),
        ], gap: 16);

      case AppThemeStyle.readout:
        return _stack([
          _heading(center: true),
          _km(80, alignment: Alignment.center),
          if (hasGoal) ...[
            _goal(drawBar: false),
            ScaleRuler(value: data.km, max: data.goal!),
          ] else
            _trace(MileagePlot.bars, height: 27, axis: false),
          _strip(ruled: true, center: true, valueFirst: true),
        ]);

      case AppThemeStyle.rhythm:
        return _stack([
          _split(
            _primary(50),
            _reading(facts.first, size: 22),
            first: 3,
            second: 2,
          ),
          _trace(MileagePlot.bars, height: data.compact ? 40 : 58),
          if (hasGoal) _goal(),
          if (facts.length > 1) _strip(items: facts.sublist(1)),
        ]);

      case AppThemeStyle.journal:
        return _stack([
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            children: [
              _heading(),
              _km(51, alignment: Alignment.centerRight),
            ],
          ),
          _line(width: 1.5),
          for (final r in facts) _row(r, leader: true),
          if (hasGoal) _goal(),
        ], gap: 9);

      case AppThemeStyle.alpine:
        return _stack([
          _split(
            _primary(52),
            _trace(MileagePlot.steps, height: 54),
            first: 4,
            second: 5,
          ),
          if (hasGoal) _goal() else _line(),
          _strip(ruled: true),
        ], gap: 14);

      case AppThemeStyle.harbor:
        return _stack([
          Row(
            children: [
              Icon(Icons.sailing_outlined, color: tone.number, size: 25),
              const SizedBox(width: 9),
              Expanded(child: _heading()),
            ],
          ),
          _split(
            _km(62, alignment: Alignment.center, unitBelow: true),
            _stack([for (final r in facts) _reading(r, size: 18)], gap: 8),
            rule: true,
          ),
          if (hasGoal) _goal(),
        ]);

      case AppThemeStyle.clay:
        return _stack([
          TrackFrame(
            ink: tone.ink,
            progress: data.progress,
            child: _primary(60, center: true),
          ),
          if (hasGoal) _goal(drawBar: false),
          _strip(center: true, ruled: true),
        ], gap: 14);

      case AppThemeStyle.blueprint:
        return Table(
          border: TableBorder.all(color: line),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: const {0: FlexColumnWidth(4), 1: FlexColumnWidth(6)},
          children: [
            TableRow(
              decoration: BoxDecoration(color: tone.chip),
              children: [
                Padding(padding: const EdgeInsets.all(10), child: _heading()),
                Padding(padding: const EdgeInsets.all(10), child: _km(46)),
              ],
            ),
            if (hasGoal)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text('目标'.tr, style: tone.mutedText()),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      '${Prefs.formatGoal(data.goal!)} km · $percent',
                      style: tone.valueText(),
                    ),
                  ),
                ],
              ),
            for (final r in facts)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    child: Text(r.$1, style: tone.mutedText()),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    child: FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Text(r.$2, style: tone.valueText(size: 17)),
                    ),
                  ),
                ],
              ),
          ],
        );

      case AppThemeStyle.stopwatch:
        return _stack([
          _split(
            Center(
              child: ElapsedDial(
                elapsedSeconds: data.seconds,
                ink: tone.number,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(facts.first.$1, style: tone.mutedText()),
                    Text(
                      clock,
                      style: tone.valueText(size: 28, color: tone.number),
                    ),
                  ],
                ),
              ),
            ),
            _stack([_primary(46), for (final r in facts.skip(1)) _reading(r)]),
          ),
          if (hasGoal) _goal(),
        ]);

      case AppThemeStyle.dusk:
        return _stack([
          _heading(),
          _split(
            _km(55),
            _trace(MileagePlot.stems, height: 58, axis: false),
            first: 4,
            second: 5,
          ),
          if (hasGoal) _goal(),
          _strip(valueFirst: true, center: true),
        ], gap: 14);

      case AppThemeStyle.press:
        return _stack([
          _line(width: 2),
          _heading(center: true),
          _line(),
          _split(
            _km(67),
            _stack([for (final r in facts) _row(r)], gap: 8),
            first: 1,
            second: 1,
            rule: true,
          ),
          _line(),
          if (hasGoal) _goal(),
        ], gap: 8);

      case AppThemeStyle.citrus:
        return _stack([
          _primary(56, center: true),
          if (hasGoal)
            _goal(cells: true)
          else
            _trace(MileagePlot.bars, height: 38),
          _strip(center: true, valueFirst: true),
        ], gap: 15);

      case AppThemeStyle.metro:
        return StationLine(
          ink: tone.ink,
          stops: [
            _primary(53),
            if (hasGoal) _goal(),
            for (final r in facts) _row(r),
          ],
        );

      case AppThemeStyle.plum:
        return _stack([
          Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(width: 3, color: tone.number)),
            ),
            padding: const EdgeInsets.only(left: 14),
            child: _split(
              _primary(57),
              _reading(facts.first, size: 19),
              first: 3,
              second: 2,
            ),
          ),
          if (hasGoal) _goal(),
          for (final r in facts.skip(1)) ...[_line(), _row(r)],
        ], gap: 12);
    }
  }
}
