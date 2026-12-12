import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/calendar.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/theme_controller.dart';
import '../../models/run_record.dart';
import '../../widgets/common.dart';
import 'theme_layout_data.dart';

part 'record_layouts_charts.dart';
part 'record_layouts_detail.dart';

/// Weekly reading surfaces for the five record-first themes.
class RecordLayouts extends StatefulWidget {
  const RecordLayouts({
    super.key,
    required this.style,
    required this.data,
    required this.actions,
  });

  final AppThemeStyle style;
  final ThemeLayoutData data;
  final ThemeLayoutActions actions;

  @override
  State<RecordLayouts> createState() => _RecordLayoutsState();
}

class _RecordLayoutsState extends State<RecordLayouts> {
  late final ValueNotifier<_Week> _latest = ValueNotifier(_Week(widget.data));

  @override
  void didUpdateWidget(RecordLayouts oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data == widget.data) return;
    // The pushed route can also be visible while the home tree is rebuilding.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _latest.value.data != widget.data) {
        _latest.value = _Week(widget.data);
      }
    });
  }

  @override
  void dispose() {
    _latest.dispose();
    super.dispose();
  }

  void _open({int? day, int period = 0, RunRecord? record}) {
    final style = widget.style;
    final actions = widget.actions;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _RecordLayoutDetail(
          style: style,
          latest: _latest,
          actions: actions,
          initialDay: day,
          initialPeriod: period,
          initialRunKey: record?.sessionKey,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = _latest.value.data == widget.data
        ? _latest.value
        : _Week(widget.data);
    final first = switch (widget.style) {
      AppThemeStyle.press => _press(context, w),
      AppThemeStyle.alpine => _alpine(context, w),
      AppThemeStyle.blueprint => _blueprint(context, w),
      AppThemeStyle.dusk => _dusk(context, w),
      AppThemeStyle.citrus => _citrus(context, w),
      _ => throw ArgumentError.value(widget.style, 'style'),
    };
    return KeyedSubtree(
      key: ValueKey('record-layout-${widget.style.name}'),
      child: first,
    );
  }

  Key get _openKey => ValueKey('record-layout-open-${widget.style.name}');

  Widget _press(BuildContext context, _Week w) {
    final ink = context.colors.textPrimary;
    final longest = w.longest;
    return _stack([
      _Masthead(period: w.period, detail: false),
      _label('本周累计里程'.tr),
      _AdaptivePair(
        first: _metric(context, '${_km(w.data.weekKm)} km', 55),
        second: _stack([
          _label(_minutes(w.data.weekSeconds)),
          _label(_count(w.runs.length)),
        ], gap: 3),
      ),
      Divider(color: ink, thickness: 2),
      _AdaptivePair(
        first: _stack([
          _section(context, '目标进度'.tr),
          Text(w.goalLabel),
          Text(w.progressLabel),
        ], gap: 4),
        second: longest == null
            ? _empty(context, widget.actions)
            : _TapRow(
                label: '本周最长'.tr,
                detail: '${_date(longest.start)}　${_km(longest.distanceKm)} km',
                onTap: () => _open(record: longest),
              ),
      ),
      Divider(color: ink),
      _section(context, '一周里程'.tr),
      _WeekChart(week: w, steps: false),
      _TapRow(key: _openKey, label: '阅读本周跑记'.tr, onTap: () => _open()),
    ]);
  }

  Widget _alpine(BuildContext context, _Week w) {
    final colors = context.colors;
    return _stack([
      _label('${'里程测绘'.tr}　${w.period}'),
      _section(context, '本周里程'.tr, large: true),
      _metric(context, '${_km(w.data.weekKm)} km', 45),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.actionForeground),
        ),
        child: _stack([
          _section(context, '累计里程阶梯'.tr),
          Text(w.goalLabel),
          _WeekChart(week: w, steps: true),
        ]),
      ),
      _weekFacts(w),
      _TapRow(key: _openKey, label: '里程节点'.tr, onTap: () => _open()),
      if (w.runs.isEmpty)
        _empty(context, widget.actions)
      else
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final d in w.activeDays)
              OutlinedButton(
                onPressed: () => _open(day: d),
                child: Text(
                  '${_date(w.date(d))}　${_cumulative(w.cumulative[d])}',
                ),
              ),
          ],
        ),
    ]);
  }

  Widget _blueprint(BuildContext context, _Week w) => _stack([
    _label('${'周数据量表'.tr}　${w.period}'),
    _section(context, '训练参数'.tr, large: true),
    _metric(context, '${_km(w.data.weekKm)} km', 48),
    _RuleCaption(text: '${w.goalLabel}　${w.progressLabel}'),
    if (w.runs.isNotEmpty) ...[
      _label('最近 {0} 次'.trArgs([math.min(3, w.runs.length)])),
      _Measurements(
        runs: w.runs.skip(math.max(0, w.runs.length - 3)).toList(),
        onTap: widget.actions.openRecord,
      ),
    ] else
      _empty(context, widget.actions),
    _weekFacts(w),
    _TapRow(key: _openKey, label: '展开逐次数据比较'.tr, onTap: () => _open()),
  ]);

  Widget _dusk(BuildContext context, _Week w) {
    final c = context.colors;
    Widget bin(int index) {
      final group = w.bins[index];
      final bg = index == 0 ? c.accent : c.heroA;
      final fg = index == 0 ? c.onAccentSolid : c.heroInk;
      return Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(index == 0 ? 34 : 6),
            topRight: Radius.circular(index == 0 ? 6 : 28),
            bottomLeft: const Radius.circular(5),
            bottomRight: const Radius.circular(5),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: _RecordButton(
          key: index == 0 ? _openKey : const ValueKey('record-layout-dusk-pm'),
          label: '${_bin(index)}\n${_km(group.km)} km\n${_count(group.count)}',
          onTap: () => _open(period: index),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 19, 13, 12),
            child: _stack([
              Text(
                _bin(index),
                style: TextStyle(color: fg, fontWeight: FontWeight.bold),
              ),
              Text(
                '${_km(group.km)} km',
                style: numberStyle(c, size: 27, color: fg),
              ),
              Text('${_count(group.count)}　›', style: TextStyle(color: fg)),
            ], gap: 6),
          ),
        ),
      );
    }

    return _stack([
      _label('${'周里程分布'.tr}　${w.period}'),
      _section(context, '早跑与晚跑'.tr, large: true),
      _AdaptivePair(
        first: bin(0),
        second: bin(1),
        gap: 4,
        firstFlex: w.data.weekKm <= 0
            ? 5
            : (2 + 6 * w.bins[0].km / w.data.weekKm).round().clamp(2, 8),
        secondFlex: w.data.weekKm <= 0
            ? 5
            : (2 + 6 * w.bins[1].km / w.data.weekKm).round().clamp(2, 8),
      ),
      Text('${_km(w.data.weekKm)} km　/　${w.goalLabel}'),
      _weekFacts(w),
      if (w.runs.isEmpty)
        _empty(context, widget.actions)
      else ...[
        _section(context, '出发时刻'.tr),
        _TimeChart(runs: w.runs),
      ],
    ]);
  }

  Widget _citrus(BuildContext context, _Week w) => _stack([
    _label('${'周目标'.tr}　${w.period}'),
    _section(context, '点亮周目标'.tr, large: true),
    Center(child: _GoalCells(week: w)),
    Center(
      child: _metric(context, '${_km(w.data.weekKm)} / ${_km(w.goal)} km', 35),
    ),
    Center(child: Text(w.cellLegend)),
    _weekFacts(w),
    if (w.runs.isEmpty) _empty(context, widget.actions),
    _TapRow(
      key: _openKey,
      label: '查看每次贡献'.tr,
      detail: w.remaining,
      onTap: () => _open(),
    ),
    _TapRow(label: '调整周目标'.tr, onTap: widget.actions.editGoal),
  ]);
}

String _km(double value) {
  if (!value.isFinite || value <= 0) return '0';
  return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

String _date(DateTime date) =>
    '${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
String _clock(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
String _minutes(int seconds) => '{0} 分钟'.trArgs([_km(seconds / 60)]);
String _count(int count) => '{0} 次跑步'.trArgs([count]);
String _cumulative(double km) => '累计 {0} km'.trArgs([_km(km)]);
String _bin(int index) => (index == 0 ? '早跑' : '午后与晚跑').tr;
const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

class _DayTotals {
  double km = 0;
  int count = 0;
  int seconds = 0;
  void add(RunRecord record) {
    if (record.distanceKm.isFinite) km += math.max(0, record.distanceKm);
    seconds += math.max(0, record.durationS);
    count++;
  }
}

class _Week {
  _Week(this.data) {
    for (final run in data.runs) {
      final day = Calendar.daysBetween(run.start, data.weekStart);
      if (day < 0 || day >= 7) continue;
      days[day].add(run);
      bins[run.start.hour < 12 ? 0 : 1].add(run);
      if (longest == null || run.distanceM > longest!.distanceM) longest = run;
    }
    double total = 0;
    for (final day in days) {
      total += day.km;
      cumulative.add(total);
    }
  }
  final ThemeLayoutData data;
  final days = List.generate(7, (_) => _DayTotals());
  final bins = List.generate(2, (_) => _DayTotals());
  final cumulative = <double>[];
  RunRecord? longest;
  List<RunRecord> get runs => data.runs;
  DateTime date(int d) => Calendar.addDays(data.weekStart, d);
  String get period => '${_date(date(0))} – ${_date(date(6))}';
  Iterable<int> get activeDays =>
      List.generate(7, (d) => d).where((d) => days[d].count != 0);
  double get goal => data.goalKm.isFinite ? math.max(0, data.goalKm) : 0;
  String get goalLabel =>
      goal > 0 ? '周目标 {0} km'.trArgs([_km(goal)]) : '设定周目标'.tr;
  String get progressLabel =>
      goal <= 0 ? '—' : '完成 {0}%'.trArgs([(100 * data.weekKm / goal).round()]);
  String get remaining {
    if (goal <= 0) return goalLabel;
    final diff = goal - data.weekKm;
    if (diff.abs() < 0.005) return '本周已达标'.tr;
    return (diff > 0 ? '还差 {0} km' : '超出目标 {0} km').trArgs([_km(diff.abs())]);
  }

  String get cellLegend =>
      goal <= 0 ? goalLabel : '每格 {0} km'.trArgs([_km(goal / 20)]);
}

Widget _stack(List<Widget> items, {double gap = 9}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: [
    for (int i = 0; i < items.length; i++) ...[
      if (i != 0) SizedBox(height: gap),
      items[i],
    ],
  ],
);

Widget _label(String text) => Text(
  text,
  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
);
Widget _section(BuildContext context, String text, {bool large = false}) =>
    Text(text, style: titleStyle(context.colors, size: large ? 30 : 19));
Widget _metric(BuildContext context, String text, double size) =>
    Text(text, style: displayNumberStyle(context.colors, size: size));
Widget _weekFacts(_Week w) => Wrap(
  spacing: 15,
  runSpacing: 5,
  children: [
    _label(_minutes(w.data.weekSeconds)),
    _label(_count(w.runs.length)),
  ],
);
Widget _empty(BuildContext context, ThemeLayoutActions actions) => _stack([
  _label('本周尚无跑步记录'.tr),
  Text('记录一次跑步后，这里将显示本周数据。'.tr),
  Align(
    alignment: Alignment.centerLeft,
    child: TextButton(onPressed: actions.openManual, child: Text('手动补录'.tr)),
  ),
], gap: 3);

class _AdaptivePair extends StatelessWidget {
  const _AdaptivePair({
    required this.first,
    required this.second,
    this.gap = 12,
    this.firstFlex = 1,
    this.secondFlex = 1,
  });
  final Widget first, second;
  final double gap;
  final int firstFlex, secondFlex;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      if (size.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 250) {
        return _stack([first, second], gap: gap);
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: firstFlex, child: first),
          SizedBox(width: gap),
          Expanded(flex: secondFlex, child: second),
        ],
      );
    },
  );
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.expanded,
  });
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool? expanded;
  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    expanded: expanded,
    excludeSemantics: true,
    label: label,
    onTap: onTap,
    child: InkWell(onTap: onTap, excludeFromSemantics: true, child: child),
  );
}

class _TapRow extends StatelessWidget {
  const _TapRow({
    super.key,
    required this.label,
    required this.onTap,
    this.detail,
  });
  final String label;
  final String? detail;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => _RecordButton(
    label: detail == null ? label : '$label\n$detail',
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: _stack([
                _label(label),
                if (detail != null) Text(detail!),
              ], gap: 3),
            ),
            Icon(
              Icons.arrow_forward_rounded,
              size: 20,
              color: context.colors.actionForeground,
            ),
          ],
        ),
      ),
    ),
  );
}

class _RuleCaption extends StatelessWidget {
  const _RuleCaption({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border.symmetric(
        horizontal: BorderSide(color: context.colors.actionForeground),
      ),
    ),
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Text(text, textAlign: TextAlign.center),
  );
}

class _Masthead extends StatelessWidget {
  const _Masthead({required this.period, required this.detail});
  final String period;
  final bool detail;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 6, thickness: 4, color: c.textPrimary),
        const SizedBox(height: 6),
        const Text(
          'RUNTRAIL WEEKLY',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Playfair Display',
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        Text(
          (detail ? '训练纪事' : '跑迹周报').tr,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: LocaleController.instance.isEnglish
                ? 'Playfair Display'
                : 'Training Journal Kai',
            fontFamilyFallback: const ['Noto Sans SC'],
            fontSize: 39,
            height: 1.25,
            color: c.textPrimary,
          ),
        ),
        Divider(height: 10, thickness: 2, color: c.textPrimary),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 10,
          children: [Text(period), Text((detail ? '记录版' : '数据版').tr)],
        ),
        Divider(height: 9, color: c.textPrimary),
      ],
    );
  }
}
