import 'dart:async';

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../services/app_data.dart';
import '../services/live_pacing_coach.dart';
import '../services/marathon_training_service.dart';
import '../services/tracking_policies.dart';
import 'common.dart';
import 'pacing_forecast.dart';

/// 首页常驻「本次目标卡片」：展示当前开跑目标与策略，点击打开配置弹层。
class PacingGoalCard extends StatefulWidget {
  const PacingGoalCard({super.key});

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
    final en = LocaleController.instance.isEnglish;
    final active = _resolved.isActive;
    final badgeText = switch (_resolved.mode) {
      PacingGoalMode.free => '自由跑'.tr,
      PacingGoalMode.dailyPlan => _resolved.planRestDay ? '今日休息'.tr : '今日课表'.tr,
      PacingGoalMode.custom => '智能领跑'.tr,
    };

    final String summary;
    final String detail;
    if (_resolved.mode == PacingGoalMode.free) {
      final hasRunTask = _todayTask != null && _todayTask!.isRun;
      summary = '不设完赛目标 · 按自由节奏记录'.tr;
      detail = hasRunTask
          ? (en
                ? 'Today\'s plan (${_formatKm(_todayTask!.km)} km) is ready — tap to enable'
                : '今日有 ${_formatKm(_todayTask!.km)} km 课表，点击可一键开启实时配速指导')
          : '点击设定长跑距离、预期时间与每公里语音调整建议'.tr;
    } else if (_resolved.mode == PacingGoalMode.dailyPlan &&
        _resolved.planRestDay) {
      summary = '今日课表为休息日 · 本次按自由跑记录'.tr;
      detail = '如需长距离目标领跑，点击切换为自定义目标'.tr;
    } else {
      final kmText = _formatKm(_resolved.targetKm);
      final clock = LivePacingCoach.formatClock(_resolved.targetDurationSec);
      final stratLabel = _strategyName(_resolved.strategy);
      if (_resolved.strategy == PacingStrategy.zone) {
        final phase = _resolved.phaseTargetAtKm(0);
        final range =
            '${formatPaceInput(phase.minSec)}–${formatPaceInput(phase.maxSec)}';
        summary = en ? '$kmText km · $range/km' : '$kmText km · 区间 $range/公里';
      } else {
        final avg = formatPaceInput(_resolved.basePaceSecPerKm);
        summary = en
            ? '$kmText km in $clock ($avg/km)'
            : '$kmText km · 目标 $clock（均速 $avg/公里）';
      }
      detail = en
          ? '$stratLabel · 1 km trend analysis & live voice adjustments'
          : '$stratLabel · 每 1 公里趋势复盘 + 偏离实时语音纠偏';
    }

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey('home-pacing-goal-card'),
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => showPacingGoalSheet(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      active ? Icons.speed_rounded : Icons.flag_outlined,
                      size: 19,
                      color: c.actionForeground,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '本次目标'.tr,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: c.textPrimary,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: c.surface2,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.sm,
                                ),
                                border: Border.all(color: c.stroke),
                              ),
                              child: Text(
                                badgeText,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? c.actionForeground
                                      : c.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          summary,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: active
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.tune_rounded, size: 18, color: c.textMuted),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('home-pacing-forecast'),
                onPressed: () => showPacingForecast(context),
                icon: const Icon(Icons.calculate_outlined, size: 18),
                label: Text('配速预测完赛表'.tr),
              ),
            ),
          ),
        ],
      ),
    );
  }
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
                  label: Text('配速预测完赛表'.tr),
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
