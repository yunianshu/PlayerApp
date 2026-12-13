import 'dart:async';

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/theme_controller.dart';
import 'run_instruments.dart';
import '../services/app_data.dart';
import '../services/live_pacing_coach.dart';
import '../services/marathon_training_service.dart';
import '../services/tracking_policies.dart';
import 'common.dart';
import 'pacing_forecast.dart';

/// 统计页的跑前工具。配置目标与单次配速试算保持独立入口。
class PacingGoalCard extends StatefulWidget {
  const PacingGoalCard({
    super.key,
    required this.openTraining,
    required this.addRecord,
  });
  final VoidCallback openTraining;
  final VoidCallback addRecord;

  @override
  State<PacingGoalCard> createState() => _PacingGoalCardState();
}

class _PacingGoalCardState extends State<PacingGoalCard> {
  RunPacingGoal _resolved = const RunPacingGoal.free();
  TrainingTask? _todayTask;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    PacingGoalStore.instance.addListener(_reload);
    AppData.instance.addListener(_reload);
    unawaited(_reload());
  }

  @override
  void dispose() {
    PacingGoalStore.instance.removeListener(_reload);
    AppData.instance.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final seq = ++_loadSeq;
    final results = await Future.wait([
      PacingGoalStore.instance.resolveActiveGoal(),
      PacingGoalStore.todayTask(),
    ]);
    if (!mounted || seq != _loadSeq) return;
    setState(() {
      _resolved = results[0]! as RunPacingGoal;
      _todayTask = results[1] as TrainingTask?;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = _resolved.isActive;
    final badgeText = switch (_resolved.mode) {
      PacingGoalMode.free => '自由跑'.tr,
      PacingGoalMode.dailyPlan => _resolved.planRestDay ? '今日休息'.tr : '今日课表'.tr,
      PacingGoalMode.custom => '智能领跑'.tr,
    };

    final String summary;
    String? detail;
    if (_resolved.mode == PacingGoalMode.free) {
      final task = _todayTask;
      summary = task != null && task.isRun
          ? '今天计划跑 {0} km，可开启配速指导'.trArgs([_formatKm(task.km)])
          : '不设完赛目标 · 按自由节奏记录'.tr;
    } else if (_resolved.mode == PacingGoalMode.dailyPlan &&
        _resolved.planRestDay) {
      summary = '今日课表为休息日 · 本次按自由跑记录'.tr;
    } else {
      final distance = _formatKm(_resolved.targetKm);
      if (_resolved.strategy == PacingStrategy.zone) {
        final phase = _resolved.phaseTargetAtKm(0);
        summary = '{0} km · 区间 {1}–{2}/公里'.trArgs([
          distance,
          formatPaceInput(phase.minSec),
          formatPaceInput(phase.maxSec),
        ]);
      } else {
        summary = '{0} km · 目标 {1}（均速 {2}/公里）'.trArgs([
          distance,
          LivePacingCoach.formatClock(_resolved.targetDurationSec),
          formatPaceInput(_resolved.basePaceSecPerKm),
        ]);
      }
      detail = '{0} · 每公里复盘，偏离配速时提醒'.trArgs([
        _strategyName(_resolved.strategy),
      ]);
    }

    final goal = Semantics(
      button: true,
      child: InkWell(
        key: const ValueKey('home-pacing-goal-card'),
        onTap: () => showPacingGoalSheet(context),
        borderRadius: BorderRadius.circular(c.radius),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        Text('本次目标'.tr, style: sectionStyle(c, size: 16)),
                        Text(
                          badgeText,
                          style: appTextStyle(
                            c,
                            fontSize: 13,
                            color: c.actionForeground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.tune_rounded, color: c.actionForeground, size: 21),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                summary,
                style: appTextStyle(
                  c,
                  fontSize: active ? 15 : 13,
                  color: active ? c.textPrimary : c.textSecondary,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              if (detail != null) ...[
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: appTextStyle(c, fontSize: 12, color: c.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    final tools = [
      _Tool(
        'home-pacing-forecast',
        '跑前配速计算器'.tr,
        Icons.calculate_outlined,
        () => showPacingForecast(context),
      ),
      _Tool(
        'home-training',
        '训练计划'.tr,
        Icons.calendar_month_outlined,
        widget.openTraining,
      ),
      _Tool(
        'home-manual',
        '手动补录'.tr,
        Icons.edit_note_rounded,
        widget.addRecord,
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final room =
            box.maxWidth >= MediaQuery.textScalerOf(context).scale(310);
        final compact = room && !LocaleController.instance.isEnglish;
        final paper = switch (c.style) {
          AppThemeStyle.journal ||
          AppThemeStyle.press ||
          AppThemeStyle.plum ||
          AppThemeStyle.editorial => true,
          _ => false,
        };
        final first =
            c.style == AppThemeStyle.blueprint ||
            c.style == AppThemeStyle.readout ||
            c.style == AppThemeStyle.metro;
        Widget entry(_Tool tool, {bool vertical = false}) {
          final icon = Icon(tool.icon, color: c.actionForeground, size: 21);
          final text = Text(
            tool.label,
            textAlign: vertical ? TextAlign.center : TextAlign.start,
            style: appTextStyle(
              c,
              fontSize: vertical ? 13 : 14,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          );
          return Semantics(
            button: true,
            child: InkWell(
              key: ValueKey(tool.key),
              onTap: tool.open,
              child: Container(
                constraints: const BoxConstraints(
                  minHeight: AppLayout.touchTarget,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: vertical ? 3 : 14,
                  vertical: vertical ? 14 : 10,
                ),
                child: vertical
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [icon, const SizedBox(height: 7), text],
                      )
                    : Row(
                        children: [
                          icon,
                          const SizedBox(width: 9),
                          Expanded(child: text),
                          const SizedBox(width: 5),
                          Icon(
                            paper
                                ? Icons.north_east
                                : Icons.chevron_right_rounded,
                            color: c.textSecondary,
                            size: 17,
                          ),
                        ],
                      ),
              ),
            ),
          );
        }

        final line = Divider(height: 1, color: c.divider);
        final Widget actions;
        if (c.style == AppThemeStyle.metro) {
          actions = Padding(
            padding: const EdgeInsets.only(left: 18, right: 4),
            child: StationLine(
              ink: c.actionForeground,
              stops: [for (final t in tools) entry(t)],
            ),
          );
        } else if (compact && !paper) {
          actions = Row(
            children: [
              for (final (i, t) in tools.indexed) ...[
                if (i > 0)
                  SizedBox(
                    height: 36,
                    child: VerticalDivider(width: 1, color: c.divider),
                  ),
                Expanded(flex: i == 0 ? 4 : 3, child: entry(t, vertical: true)),
              ],
            ],
          );
        } else {
          actions = Column(
            children: [
              for (final (i, t) in tools.indexed) ...[
                if (i > 0) line,
                entry(t),
              ],
            ],
          );
        }
        final body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first ? actions : goal, line, first ? goal : actions],
        );
        return paper
            ? DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: c.textPrimary),
                    bottom: BorderSide(color: c.stroke),
                  ),
                ),
                child: body,
              )
            : AppCard(padding: EdgeInsets.zero, child: body);
      },
    );
  }
}

class _Tool {
  const _Tool(this.key, this.label, this.icon, this.open);
  final String key, label;
  final IconData icon;
  final VoidCallback open;
}

String _formatKm(double km) => (km - km.roundToDouble()).abs() < 0.05
    ? km.round().toString()
    : km.toStringAsFixed(1);

String _strategyName(PacingStrategy strategy) => switch (strategy) {
  PacingStrategy.negativeSplit => '先慢后快'.tr,
  PacingStrategy.even => '全程匀速'.tr,
  PacingStrategy.zone => '有氧区间'.tr,
};

/// 底部配置弹层：选择自由跑 / 今日课表 / 自定义距离+完赛时长+策略。
Future<void> showPacingGoalSheet(BuildContext context) async {
  final saved = await PacingGoalStore.instance.load();
  final todayTask = await PacingGoalStore.todayTask();
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.readColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
    ),
    builder: (_) => _PacingGoalSheet(saved: saved, todayTask: todayTask),
  );
}

class _PacingGoalSheet extends StatefulWidget {
  final RunPacingGoal saved;
  final TrainingTask? todayTask;

  const _PacingGoalSheet({required this.saved, required this.todayTask});

  @override
  State<_PacingGoalSheet> createState() => _PacingGoalSheetState();
}

class _PacingGoalSheetState extends State<_PacingGoalSheet> {
  static const _presets = <(String, double)>[
    ('5 km', 5.0),
    ('10 km', 10.0),
    ('15 km', 15.0),
    ('半马 21.1', 21.1),
    ('30 km', 30.0),
    ('全马 42.2', 42.2),
  ];

  late PacingGoalMode _mode = widget.saved.mode;
  late PacingStrategy _strategy = widget.saved.strategy;
  late final TextEditingController _kmCtrl = TextEditingController(
    text: _formatKm(widget.saved.targetKm),
  );
  late final TextEditingController _timeCtrl = TextEditingController(
    text: LivePacingCoach.formatClock(widget.saved.targetDurationSec),
  );
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _kmCtrl.dispose();
    _timeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final en = LocaleController.instance.isEnglish;
    final parsedKm = double.tryParse(_kmCtrl.text.trim());
    final parsedSec = parseDurationInput(_timeCtrl.text.trim());
    final previewValid =
        parsedKm != null &&
        parsedSec != null &&
        RunPacingGoal.validDistance(parsedKm) &&
        RunPacingGoal.validDuration(parsedSec) &&
        PrefsPaceGuard.valid(parsedSec / parsedKm);
    final previewGoal = previewValid
        ? RunPacingGoal(
            mode: PacingGoalMode.custom,
            targetKm: parsedKm,
            targetDurationSec: parsedSec,
            strategy: _strategy,
          )
        : null;

    void applyPresetKm(double nextKm) {
      // 保持当前基准配速（默认 6:00/km）按比例换算完赛时长。
      final currentPace = previewGoal != null
          ? previewGoal.basePaceSecPerKm
          : 360.0;
      final nextSec = (nextKm * currentPace).round().clamp(120, 86400);
      setState(() {
        _kmCtrl.text = _formatKm(nextKm);
        _timeCtrl.text = LivePacingCoach.formatClock(nextSec);
        _error = null;
      });
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '本次跑步目标与智能领跑'.tr,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '取消'.tr,
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: Icon(Icons.close, color: c.textSecondary),
                  ),
                ],
              ),
              Text(
                '开启后每 1 公里语音分析配速变化、完赛预测并给出调整建议，段间严重偏离即时提醒。'.tr,
                style: TextStyle(fontSize: 12, color: c.textSecondary),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    key: const ValueKey('pacing-mode-free'),
                    label: Text('自由跑'.tr),
                    selected: _mode == PacingGoalMode.free,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() {
                            _mode = PacingGoalMode.free;
                            _error = null;
                          }),
                  ),
                  ChoiceChip(
                    key: const ValueKey('pacing-mode-plan'),
                    label: Text('今日课表'.tr),
                    selected: _mode == PacingGoalMode.dailyPlan,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() {
                            _mode = PacingGoalMode.dailyPlan;
                            _error = null;
                          }),
                  ),
                  ChoiceChip(
                    key: const ValueKey('pacing-mode-custom'),
                    label: Text('自定义目标'.tr),
                    selected: _mode == PacingGoalMode.custom,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() {
                            _mode = PacingGoalMode.custom;
                            _error = null;
                          }),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_mode == PacingGoalMode.free)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.surface2,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Text(
                    '自由跑不设完赛时间要求，保留基础里程与配速播报。'.tr,
                    style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                  ),
                )
              else if (_mode == PacingGoalMode.dailyPlan)
                _dailyPlanPreview(c, widget.todayTask, en)
              else ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (label, km) in _presets)
                      ActionChip(
                        label: Text(
                          label.tr,
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: _saving ? null : () => applyPresetKm(km),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('pacing-input-km'),
                        controller: _kmCtrl,
                        enabled: !_saving,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() => _error = null),
                        decoration: InputDecoration(
                          labelText: '目标距离'.tr,
                          suffixText: 'km',
                          hintText: '15',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('pacing-input-duration'),
                        controller: _timeCtrl,
                        enabled: !_saving,
                        keyboardType: TextInputType.datetime,
                        onChanged: (_) => setState(() => _error = null),
                        decoration: InputDecoration(
                          labelText: '预期完赛时长'.tr,
                          hintText: '1:30:00',
                          helperText: '支持 时:分:秒 或 分钟数'.tr,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '配速策略'.tr,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      key: const ValueKey('pacing-strategy-negative'),
                      label: Text('先慢后快（长跑推荐）'.tr),
                      selected: _strategy == PacingStrategy.negativeSplit,
                      onSelected: _saving
                          ? null
                          : (_) => setState(
                              () => _strategy = PacingStrategy.negativeSplit,
                            ),
                    ),
                    ChoiceChip(
                      key: const ValueKey('pacing-strategy-even'),
                      label: Text('全程匀速'.tr),
                      selected: _strategy == PacingStrategy.even,
                      onSelected: _saving
                          ? null
                          : (_) =>
                                setState(() => _strategy = PacingStrategy.even),
                    ),
                    ChoiceChip(
                      key: const ValueKey('pacing-strategy-zone'),
                      label: Text('有氧区间'.tr),
                      selected: _strategy == PacingStrategy.zone,
                      onSelected: _saving
                          ? null
                          : (_) =>
                                setState(() => _strategy = PacingStrategy.zone),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (previewGoal != null)
                  _customStrategyBreakdown(c, previewGoal, en),
              ],
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => showPacingForecast(context),
                  icon: const Icon(Icons.calculate_outlined, size: 18),
                  label: Text('跑前配速计算器'.tr),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(fontSize: 12, color: c.danger)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('pacing-goal-save'),
                onPressed: _saving
                    ? null
                    : () async {
                        RunPacingGoal next;
                        if (_mode == PacingGoalMode.free) {
                          next = widget.saved.copyWith(
                            mode: PacingGoalMode.free,
                          );
                        } else if (_mode == PacingGoalMode.dailyPlan) {
                          next = widget.saved.copyWith(
                            mode: PacingGoalMode.dailyPlan,
                          );
                        } else {
                          if (parsedKm == null ||
                              !RunPacingGoal.validDistance(parsedKm)) {
                            setState(() => _error = '请输入 1–100 公里之间的目标距离'.tr);
                            return;
                          }
                          if (parsedSec == null ||
                              !RunPacingGoal.validDuration(parsedSec)) {
                            setState(
                              () => _error = '请输入有效完赛时长，如 1:30:00 或 55:00'.tr,
                            );
                            return;
                          }
                          final basePace = parsedSec / parsedKm;
                          if (!PrefsPaceGuard.valid(basePace)) {
                            setState(
                              () => _error = '换算平均配速需在 1:30–30:00 /公里 之间'.tr,
                            );
                            return;
                          }
                          next = RunPacingGoal(
                            mode: PacingGoalMode.custom,
                            targetKm: parsedKm,
                            targetDurationSec: parsedSec,
                            strategy: _strategy,
                          );
                        }
                        setState(() {
                          _saving = true;
                          _error = null;
                        });
                        try {
                          await PacingGoalStore.instance.save(next);
                          if (context.mounted) Navigator.pop(context);
                        } catch (_) {
                          if (mounted) {
                            setState(() {
                              _saving = false;
                              _error = '保存失败，请重试'.tr;
                            });
                          }
                        }
                      },
                child: Text((_saving ? '保存中…' : '保存目标').tr),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _dailyPlanPreview(AppPalette c, TrainingTask? task, bool en) {
  if (task == null || !task.isRun) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Text(
        '今日无跑步训练安排（休息日）。保存后有跑步课表的日期将自动启用领跑指导。'.tr,
        style: TextStyle(fontSize: 12.5, color: c.textSecondary),
      ),
    );
  }
  final resolved = PacingGoalStore.goalFromTask(task);
  final phase = resolved.phaseTargetAtKm(0);
  final paceDesc = resolved.strategy == PacingStrategy.zone
      ? '${formatPaceInput(phase.minSec)}–${formatPaceInput(phase.maxSec)}/km'
      : '${formatPaceInput(resolved.basePaceSecPerKm)}/km';
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: c.surface2,
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: c.stroke),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${task.title} · ${_formatKm(task.km)} km',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: c.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          en
              ? 'Target pace $paceDesc · Est. ${LivePacingCoach.formatClock(resolved.targetDurationSec)}'
              : '建议配速 $paceDesc · 预计用时 ${LivePacingCoach.formatClock(resolved.targetDurationSec)}',
          style: TextStyle(fontSize: 12, color: c.textSecondary),
        ),
      ],
    ),
  );
}

Widget _customStrategyBreakdown(AppPalette c, RunPacingGoal goal, bool en) {
  final avg = formatPaceInput(goal.basePaceSecPerKm);
  final String detail;
  if (goal.strategy == PacingStrategy.negativeSplit && goal.targetKm >= 3) {
    final p1 = formatPaceInput(goal.phaseTargetAtKm(0).idealSec);
    final p2 = formatPaceInput(
      goal.phaseTargetAtKm(goal.targetKm * 0.5).idealSec,
    );
    final p3 = formatPaceInput(
      goal.phaseTargetAtKm(goal.targetKm * 0.85).idealSec,
    );
    detail = en
        ? 'Avg $avg/km · Opener $p1 → Cruise $p2 → Kick $p3'
        : '全程均速 $avg/km · 前段蓄力 $p1 → 中段巡航 $p2 → 后段提速 $p3';
  } else if (goal.strategy == PacingStrategy.zone) {
    final z = goal.phaseTargetAtKm(0);
    detail = en
        ? 'Aerobic zone ${formatPaceInput(z.minSec)}–${formatPaceInput(z.maxSec)}/km (prevents over-pacing)'
        : '有氧区间 ${formatPaceInput(z.minSec)}–${formatPaceInput(z.maxSec)}/km（重点防超速掉体力）';
  } else {
    detail = en
        ? 'Even target $avg/km (±12s tolerance)'
        : '全程匀速 $avg/km（允许 ±12 秒平滑波动）';
  }
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: c.surface2,
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: c.stroke),
    ),
    child: Text(
      detail,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: c.textPrimary,
      ),
    ),
  );
}
