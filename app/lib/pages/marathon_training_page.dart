import '../services/body_weight_service.dart';
import 'ai_plan_adjustment_request_page.dart';

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../widgets/theme_picker.dart';
import '../services/marathon_training_service.dart';
import '../services/training_reminder_service.dart';
import '../data/database.dart';
import '../services/app_data.dart';
import '../services/training_run_results.dart';
import '../services/training_feedback_service.dart';
import '../services/adaptive_training_service.dart';
import '../services/ai_coach_settings.dart';
import '../services/ai_training_coach.dart';
import '../widgets/app_toast.dart';
import '../widgets/marathon_training_dashboard.dart';
import '../widgets/training_plan_nav_bar.dart';
import 'ai_coach_settings_page.dart';
import 'training_plan_share_page.dart';
import 'training_schedule_page.dart';
import '../services/training_plan_export.dart';
import 'ai_plan_creation_page.dart';
import 'ai_plan_adjustment_page.dart';
import '../widgets/ai_plan_design.dart';
import '../services/training_plan_catalog.dart';
import '../services/ai_plan_generator.dart';

import 'dart:convert';

class MarathonTrainingPage extends StatefulWidget {
  const MarathonTrainingPage({
    super.key,
    this.aiTransport = const HttpAiCoachTransport(),
    this.now,
  });
  final AiCoachTransport aiTransport;

  /// 「今天」的基准时间；缺省取系统时间。测试与截图用它固定对照日。
  final DateTime? now;
  @override
  State<MarathonTrainingPage> createState() => _MarathonTrainingPageState();
}

class _MarathonTrainingPageState extends State<MarathonTrainingPage> {
  late Future<List<TrainingTask>> _tasks;
  Set<String> _done = {};
  bool _reminderEnabled = false;
  bool _aiBusy = false;
  AiPlanAdjustmentRequest? _adjustmentRequest;
  String? _adjustmentPlanId;
  bool _planBusy = false;
  bool _shareBusy = false;
  bool _aiWaiting = false;
  int _aiRequest = 0;
  int _planLoad = 0;
  int _runsLoad = 0;
  bool _runsLoading = true;
  bool _runsError = false;
  String _planId = MarathonTrainingService.id;
  Map<String, dynamic>? _plan;
  bool _reminderBusy = false;
  int _hour = 6;
  int _minute = 0;
  Map<String, double> _runsByDate = {};
  Map<String, Map<String, int>> _feedback = {};
  @override
  void initState() {
    super.initState();
    _tasks = _loadPlan();
    _loadExtras();
    AppData.instance.addListener(_reloadRuns);
  }

  @override
  void dispose() {
    AppData.instance.removeListener(_reloadRuns);
    ++_runsLoad;
    super.dispose();
  }

  Future<void> _reloadRuns() async {
    final load = ++_runsLoad;
    if (mounted) {
      setState(() {
        _runsLoading = true;
        _runsError = false;
      });
    }
    try {
      final km = await _readActualKm();
      if (mounted && load == _runsLoad) {
        setState(() {
          _runsByDate = km;
          _runsLoading = false;
        });
      }
    } catch (error) {
      if (mounted && load == _runsLoad) {
        setState(() {
          _runsLoading = false;
          _runsError = true;
        });
        showAppToast(context, '跑步成果刷新失败：{0}'.trArgs([error]));
      }
    }
  }

  Future<List<TrainingTask>> _loadPlan() async {
    final load = ++_planLoad;
    final id = await TrainingPlanCatalog.activeId();
    final plan = await TrainingPlanCatalog.plan(id);
    final done = await MarathonTrainingService.completed(planId: id);
    final feedback = await TrainingFeedbackService.all(planId: id);
    final tasks = await AdaptiveTrainingService.effectiveTasks(planId: id);
    if (mounted && load == _planLoad) {
      setState(() {
        _planId = id;
        _plan = plan;
        _done = done;
        _feedback = feedback;
      });
    }
    return tasks;
  }

  Future<void> _sharePlan() async {
    if (_shareBusy || _planBusy || _aiBusy) return;
    setState(() => _shareBusy = true);
    try {
      final load = _tasks;
      final tasks = await load;
      if (!mounted || load != _tasks || _plan == null) return;
      if (tasks.isEmpty) {
        showAppToast(context, '这份计划还没有训练安排'.tr);
        return;
      }
      final actual = await _readActualKm();
      if (!mounted || load != _tasks || _plan == null) return;
      final data = TrainingPlanExportData(
        name: _plan!['name'] as String? ?? '马拉松训练计划'.tr,
        raceDate: _plan!['raceDate'] as String? ?? '',
        goal: _plan!['goalMinutes'] is num
            ? '目标：{0} 分钟（需结合训练评估）'.trArgs([_plan!['goalMinutes']])
            : '目标：{0}'.trArgs([_plan!['goal'] ?? '健康完赛，按恢复情况调整'.tr]),
        createdAt: DateTime.now(),
        tasks: tasks,
        completed: _done,
        results: {
          for (final task in tasks)
            task.date: TrainingRunResults.forTask(
              task,
              actualKm: actual[task.date],
              manuallyCompleted: _done.contains(task.date),
            ),
        },
      );
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TrainingPlanSharePage(
            data: data,
            palette: PlanDesign.of(context, listen: false).palette,
          ),
        ),
      );
    } catch (_) {
      if (mounted) showAppToast(context, '训练计划读取失败，请重试'.tr);
    } finally {
      if (mounted) setState(() => _shareBusy = false);
    }
  }

  Future<void> _openSchedule({bool weekly = false}) async {
    final pending = _tasks;
    try {
      final tasks = await pending;
      if (!mounted ||
          pending != _tasks ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TrainingSchedulePage(
            planName: _plan?['name'] as String? ?? '训练计划'.tr,
            tasks: tasks,
            today: widget.now ?? DateTime.now(),
            initialWeekly: weekly,
          ),
        ),
      );
    } catch (_) {
      if (mounted) showAppToast(context, '训练安排读取失败，请重试'.tr);
    }
  }

  Future<void> _managePlans() async {
    if (_planBusy || _aiBusy || _reminderBusy) return;
    setState(() => _planBusy = true);
    try {
      final plans = await TrainingPlanCatalog.plans();
      final hasBundledUpdate =
          _planId == TrainingPlanCatalog.builtInId &&
          await TrainingPlanCatalog.hasBundledUpdate();
      if (!mounted) return;
      final choice = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        backgroundColor: PlanDesign.of(context, listen: false).palette.surface,
        builder: (ctx) => Theme(
          data: PlanDesign.theme(context),
          child: SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * .65,
              child: ListView(
                children: [
                  ListTile(
                    title: Text('我的训练计划'.tr),
                    subtitle: Text('同一时间只启用一份计划的提醒，切换不会删除记录。'.tr),
                  ),
                  if (hasBundledUpdate)
                    ListTile(
                      leading: const Icon(Icons.update),
                      title: Text('应用新版厦门计划'.tr),
                      subtitle: Text('更新 11 月 23 日起的未完成安排，原计划存入历史记录。'.tr),
                      onTap: () => Navigator.pop(ctx, '__bundled_update__'),
                    ),
                  ListTile(
                    leading: const Icon(Icons.add),
                    title: Text('添加赛事 · AI 生成计划'.tr),
                    onTap: () => Navigator.pop(ctx, '__create__'),
                  ),
                  ...plans.map(
                    (plan) => ListTile(
                      leading: Icon(
                        plan['id'] == _planId
                            ? Icons.check_circle
                            : Icons.event_note,
                      ),
                      title: Text(plan['name'] as String),
                      subtitle: Text('${plan['raceDate'] ?? ''}'),
                      onTap: () => Navigator.pop(ctx, plan['id'] as String),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      if (!mounted || choice == null) return;
      if (choice == '__create__') {
        final saved = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (_) => const AiPlanCreationPage()),
        );
        if (mounted && saved == true) {
          showAppToast(context, '已保存的计划可在“我的训练计划”中选择启用'.tr);
        }
      } else if (choice == '__bundled_update__') {
        await TrainingPlanCatalog.applyBundledUpdate();
        _adjustmentRequest = null;
        _adjustmentPlanId = null;
        await _reloadSavedPlan('已应用新版厦门计划'.tr);
      } else if (choice != _planId) {
        // Cancel old alarms before switching so two plans never remain scheduled.
        final wasEnabled = await TrainingReminderService.enabled();
        final time = await TrainingReminderService.time();
        if (wasEnabled) await TrainingReminderService.configure(enabled: false);
        await TrainingPlanCatalog.activate(choice);
        if (mounted) {
          setState(() {
            _tasks = _loadPlan();
            _reminderEnabled = false;
          });
          await _tasks;
        }
        if (wasEnabled) {
          try {
            await TrainingReminderService.configure(
              enabled: true,
              hour: time.$1,
              minute: time.$2,
            );
            if (mounted) setState(() => _reminderEnabled = true);
          } catch (error) {
            if (mounted) showAppToast(context, '计划已切换，提醒尚未启用：{0}'.trArgs([error]));
          }
        }
      }
    } catch (error) {
      final enabled = await TrainingReminderService.enabled();
      if (mounted) {
        setState(() => _reminderEnabled = enabled);
        showAppToast(context, '计划操作失败：{0}'.trArgs([error]));
      }
    } finally {
      if (mounted) setState(() => _planBusy = false);
    }
  }

  Future<void> _reloadSavedPlan([String? successMessage]) async {
    if (mounted) {
      final reloaded = _loadPlan();
      setState(() {
        _tasks = reloaded;
      });
      await reloaded;
    }
    if (await TrainingReminderService.enabled()) {
      final time = await TrainingReminderService.time();
      try {
        await TrainingReminderService.configure(
          enabled: true,
          hour: time.$1,
          minute: time.$2,
        );
      } catch (error) {
        if (mounted) showAppToast(context, '计划已保存，但提醒同步失败，请重新设置：{0}'.trArgs([error]));
        return;
      }
    }
    if (mounted && successMessage != null) {
      showAppToast(context, successMessage);
    }
  }

  Future<void> _loadExtras() async {
    await _reloadRuns();
    try {
      final enabled = await TrainingReminderService.enabled();
      final time = await TrainingReminderService.time();
      if (mounted) {
        setState(() {
          _reminderEnabled = enabled;
          _hour = time.$1;
          _minute = time.$2;
        });
      }
    } catch (error) {
      if (mounted) showAppToast(context, '训练记录或提醒读取失败：{0}'.trArgs([error]));
    }
    // Notification delivery must not block loading the user's records/settings.
    try {
      await TrainingReminderService.notifyTodayIfNeeded();
    } catch (error) {
      if (mounted) showAppToast(context, '今日提醒发送失败：{0}'.trArgs([error]));
    }
  }

  Future<void> _settings() async {
    if (_reminderBusy || _planBusy || _aiBusy) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
      builder: (_, child) =>
          Theme(data: PlanDesign.theme(context), child: child!),
    );
    if (picked == null || !mounted) return;
    await _changeReminder(true, picked.hour, picked.minute);
  }

  Future<void> _changeReminder(bool value, int hour, int minute) async {
    if (_reminderBusy || _planBusy || _aiBusy) return;
    setState(() => _reminderBusy = true);
    try {
      await TrainingReminderService.configure(
        enabled: value,
        hour: hour,
        minute: minute,
      );
      if (mounted) {
        setState(() {
          _reminderEnabled = value;
          _hour = hour;
          _minute = minute;
        });
      }
    } catch (error) {
      if (mounted) {
        showAppToast(context, '提醒设置失败：{0}'.trArgs([error]));
      }
    } finally {
      if (mounted) setState(() => _reminderBusy = false);
    }
  }

  Future<T?> _showPlanDialog<T>({required WidgetBuilder builder}) =>
      showDialog<T>(
        context: context,
        builder: (_) => Theme(
          data: PlanDesign.theme(context),
          child: Builder(builder: builder),
        ),
      );

  Future<void> _openAiSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const AiCoachSettingsPage()),
    );
  }

  Future<void> _aiReview() async {
    if (_aiBusy || _planBusy || _reminderBusy) return;
    final request = ++_aiRequest;
    setState(() => _aiBusy = true);
    var retry = false;
    try {
      var settings = await AiCoachSettingsStore.instance.load();
      if (!mounted) return;
      if (!settings.ready) {
        await _openAiSettings();
        if (!mounted) return;
        settings = await AiCoachSettingsStore.instance.load();
        if (!settings.ready || !mounted) return;
      }
      final planId = _planId;
      final plan = await TrainingPlanCatalog.plan(planId);
      final revision = await TrainingPlanCatalog.revision(planId);
      final completed = await MarathonTrainingService.completed(planId: planId);
      final sourceTasks = await AdaptiveTrainingService.effectiveTasks(
        planId: planId,
      );
      final feedback = await TrainingFeedbackService.all(planId: planId);
      final now = DateTime.now();
      final since = DateTime.utc(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(days: 27)).toIso8601String().substring(0, 10);
      final runsSnapshot = await RunDatabase.instance.listRuns();
      final runSummary = TrainingRunSummary(runsSnapshot, now);
      final actualSnapshot = TrainingRunResults.aggregate(runsSnapshot);
      final actual = Map<String, double>.fromEntries(
        actualSnapshot.entries.where((e) => e.key.compareTo(since) >= 0),
      );
      final recentFeedback = Map<String, Map<String, int>>.fromEntries(
        feedback.entries.where((e) => e.key.compareTo(since) >= 0),
      );
      final source = <String, dynamic>{
        ...plan,
        'tasks': [
          for (final raw in plan['tasks'] as List)
            {
              ...Map<String, dynamic>.from(raw as Map),
              'km': sourceTasks.firstWhere((t) => t.date == raw['date']).km,
            },
        ],
      };
      final sourceFingerprint = jsonEncode(sourceTasks.map(_taskJson).toList());
      final config = settings.config!;
      BodyWeightSnapshot? weightSnapshot;
      try {
        weightSnapshot = await BodyWeightService.instance.snapshot();
      } catch (_) {
        /* Optional data never blocks generation. */
      }
      final weightSummary = weightSnapshot?.summary(now);
      if (!mounted) return;
      final adjustmentRequest = await Navigator.of(context)
          .push<AiPlanAdjustmentRequest>(
            MaterialPageRoute(
              builder: (_) => AiPlanAdjustmentRequestPage(
                plan: source,
                runSummary: runSummary,
                config: config,
                now: now,
                completed: completed,
                weightSummary: weightSummary,
                weightUnavailable: weightSnapshot == null,
                initialRequest: _adjustmentPlanId == planId
                    ? _adjustmentRequest
                    : null,
              ),
            ),
          );
      if (adjustmentRequest == null || !mounted) return;
      _adjustmentRequest = adjustmentRequest;
      _adjustmentPlanId = planId;
      setState(() => _aiWaiting = true);
      final includeWeight = adjustmentRequest.includeWeight;
      if (includeWeight &&
          !await BodyWeightService.instance.unchanged(weightSnapshot!)) {
        throw StateError('体重记录已变化，请重新确认生成'.tr);
      }
      if (BodyWeightRecord.dateKey(DateTime.now()) !=
              BodyWeightRecord.dateKey(now) ||
          await TrainingPlanCatalog.revision(planId) != revision ||
          !await _completionUnchanged(planId, completed) ||
          jsonEncode(await TrainingFeedbackService.all(planId: planId)) !=
              jsonEncode(feedback) ||
          TrainingRunSummary(
                await RunDatabase.instance.listRuns(),
                now,
              ).fingerprint !=
              runSummary.fingerprint) {
        throw StateError('训练或恢复数据已变化，请重新确认发送'.tr);
      }
      if (!mounted || request != _aiRequest) return;
      final confirmedSettings = await AiCoachSettingsStore.instance.load();
      if (confirmedSettings.config?.endpoint != config.endpoint ||
          confirmedSettings.config?.model != config.model ||
          confirmedSettings.apiKey != settings.apiKey) {
        throw StateError('AI 服务设置已变化，请重新确认发送'.tr);
      }
      if (!mounted || request != _aiRequest) return;
      final draft = await AiPlanGenerator.generateAdjustment(
        existingPlan: source,
        userRequest: adjustmentRequest.userRequest,
        trainingWeekdays: adjustmentRequest.trainingWeekdays,
        now: now,
        completed: completed,
        actualKm: actual,
        feedback: recentFeedback,
        weightSummary: includeWeight ? weightSummary : null,
        runSummary: runSummary,
        config: config,
        apiKey: settings.apiKey!,
        transport: widget.aiTransport,
      );
      if (!mounted || request != _aiRequest) return;
      if (includeWeight &&
          !await BodyWeightService.instance.unchanged(weightSnapshot!)) {
        throw StateError('体重记录已变化，请重新生成调整'.tr);
      }
      if (BodyWeightRecord.dateKey(DateTime.now()) !=
              BodyWeightRecord.dateKey(now) ||
          _planId != planId ||
          await TrainingPlanCatalog.revision(planId) != revision ||
          !await _completionUnchanged(planId, completed) ||
          jsonEncode(await TrainingFeedbackService.all(planId: planId)) !=
              jsonEncode(feedback) ||
          TrainingRunSummary(
                await RunDatabase.instance.listRuns(),
                now,
              ).fingerprint !=
              runSummary.fingerprint) {
        throw StateError('训练或恢复数据已变化，请重新生成调整方案'.tr);
      }
      final currentSettings = await AiCoachSettingsStore.instance.load();
      if (currentSettings.config?.endpoint != config.endpoint ||
          currentSettings.config?.model != config.model ||
          currentSettings.apiKey != settings.apiKey) {
        throw StateError('AI 服务设置已变化，请重新生成'.tr);
      }
      if (!mounted || request != _aiRequest) return;
      setState(() => _aiWaiting = false);
      final before = {for (final t in sourceTasks) t.date: _taskJson(t)};
      final changes = (draft.plan['tasks'] as List)
          .cast<Map<String, dynamic>>()
          .where(
            (t) =>
                jsonEncode(before[t['date']]) !=
                jsonEncode(_taskJson(TrainingTask.fromJson(t))),
          )
          .toList();
      final originalWeekdays = AiPlanGenerator.allowedAdjustmentWeekdays(
        source,
        now: now,
        completed: completed,
      );
      final weekdaysChanged =
          draft.trainingWeekdays != null &&
          (draft.trainingWeekdays!.length != originalWeekdays.length ||
              !draft.trainingWeekdays!.containsAll(originalWeekdays));
      if (changes.isEmpty &&
          !weekdaysChanged &&
          draft.adaptationEvidence.isEmpty &&
          draft.userRequest == null) {
        showAppToast(context, 'AI 建议维持当前安排，没有需要保存的调整'.tr);
        return;
      }
      final approved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => AiPlanAdjustmentPage(
            draft: draft,
            beforeWeekdays: originalWeekdays,
            before: sourceTasks.map(_taskJson).toList(),
          ),
        ),
      );
      if (approved != true || !mounted) return;
      final fresh = await AdaptiveTrainingService.effectiveTasks(
        planId: planId,
      );
      if (BodyWeightRecord.dateKey(DateTime.now()) !=
              BodyWeightRecord.dateKey(now) ||
          (includeWeight &&
              !await BodyWeightService.instance.unchanged(weightSnapshot!)) ||
          _planId != planId ||
          jsonEncode(fresh.map(_taskJson).toList()) != sourceFingerprint ||
          jsonEncode(await TrainingFeedbackService.all(planId: planId)) !=
              jsonEncode(feedback) ||
          jsonEncode(await _readActualKm()) != jsonEncode(actualSnapshot) ||
          TrainingRunSummary(
                await RunDatabase.instance.listRuns(),
                now,
              ).fingerprint !=
              runSummary.fingerprint) {
        throw StateError('训练数据已变化，请重新生成调整方案'.tr);
      }
      await TrainingPlanCatalog.applyFutureRevision(
        planId: planId,
        expectedRevision: revision,
        tasks: (draft.plan['tasks'] as List).cast<Map<String, dynamic>>(),
        now: DateTime.now(),
        completedSnapshot: completed,
        expectedFeedbackSnapshot: feedback,
        reason: draft.summary,
        trainingWeekdays: draft.trainingWeekdays,
      );
      _adjustmentRequest = null;
      _adjustmentPlanId = null;
      await _reloadSavedPlan('已保存 AI 调整方案'.tr);
    } catch (error) {
      if (mounted && request == _aiRequest) {
        setState(() => _aiWaiting = false);
        retry =
            await _showPlanDialog<bool>(
              builder: (ctx) => AlertDialog(
                title: Text('AI 调整未完成'.tr),
                content: SingleChildScrollView(child: Text('$error')),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text('返回训练计划'.tr),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text('重新确认请求'.tr),
                  ),
                ],
              ),
            ) ==
            true;
      }
    } finally {
      if (mounted && request == _aiRequest) {
        setState(() {
          _aiBusy = false;
          _aiWaiting = false;
        });
      }
    }
    if (retry && mounted && request == _aiRequest) await _aiReview();
  }

  static Future<bool> _completionUnchanged(
    String planId,
    Set<String> snapshot,
  ) async {
    final current = await MarathonTrainingService.completed(planId: planId);
    return current.length == snapshot.length && current.containsAll(snapshot);
  }

  static Future<Map<String, double>> _readActualKm() async {
    final runs = await RunDatabase.instance.listRuns();
    return TrainingRunResults.aggregate(runs);
  }

  static Map<String, dynamic> _taskJson(TrainingTask t) => {
    'date': t.date,
    'type': t.type,
    'title': t.title,
    'km': t.km,
    'notes': t.notes,
    if (t.easyPace != null) 'easyPace': t.easyPace,
    if (t.slowPace != null) 'slowPace': t.slowPace,
  };

  Future<void> _suggestAdjustments() async {
    if (_aiBusy || _planBusy || _reminderBusy) return;
    setState(() => _aiBusy = true);
    try {
      final actualSnapshot = await _readActualKm();
      final proposal = await AdaptiveTrainingService.suggest(
        now: DateTime.now(),
        actualKm: actualSnapshot,
      );
      if (!mounted) return;
      if (proposal == null) {
        showAppToast(context, '暂无有充分依据的下调建议；缺少跑步记录不等于漏练'.tr);
        return;
      }
      final changes = (proposal['changes'] as List)
          .cast<Map<String, dynamic>>();
      final approved = await _showPlanDialog<bool>(
        builder: (ctx) => AlertDialog(
          title: Text('训练调整建议（需确认）'.tr),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(proposal['reason'] as String),
                const SizedBox(height: 12),
                ...changes.map(
                  (c) => Text('${c['date']}：${c['from']} → ${c['to']} km'),
                ),
                const SizedBox(height: 12),
                Text('未完成的公里数不补跑；原始计划保留。'.tr),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('取消'.tr),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('确认调整'.tr),
            ),
          ],
        ),
      );
      if (approved != true) return;
      try {
        if (jsonEncode(await _readActualKm()) != jsonEncode(actualSnapshot)) {
          throw StateError('跑步记录已变化，请重新生成建议'.tr);
        }
        await AdaptiveTrainingService.apply(proposal);
        await _reloadSavedPlan();
      } catch (e) {
        if (mounted) {
          showAppToast(context, '调整失败：{0}'.trArgs([e]));
        }
      }
    } catch (error) {
      if (mounted) showAppToast(context, '本地评估失败：{0}'.trArgs([error]));
    } finally {
      if (mounted) setState(() => _aiBusy = false);
    }
  }

  Future<void> _recordFeedback(TrainingTask task) async {
    if (_planBusy || _aiBusy) return;
    final owner = _planId;
    final old = _feedback[task.date];
    var pain = old?['pain'] ?? 0;
    var fatigue = old?['fatigue'] ?? 3;
    final submitted = await _showPlanDialog<bool>(
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          scrollable: true,
          title: Text('{0} 训练反馈'.trArgs([task.date])),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('疼痛程度 {0} / 10'.trArgs([pain])),
              Slider(
                value: pain.toDouble(),
                min: 0,
                max: 10,
                divisions: 10,
                onChanged: (v) => refresh(() => pain = v.round()),
              ),
              Text('疲劳程度 {0} / 10'.trArgs([fatigue])),
              Slider(
                value: fatigue.toDouble(),
                min: 0,
                max: 10,
                divisions: 10,
                onChanged: (v) => refresh(() => fatigue = v.round()),
              ),
              Text(TrainingFeedbackService.advisory(pain, fatigue)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('取消'.tr),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('保存'.tr),
            ),
          ],
        ),
      ),
    );
    if (submitted != true) return;
    try {
      await TrainingFeedbackService.save(
        task.date,
        pain: pain,
        fatigue: fatigue,
        planId: owner,
      );
      if (mounted && owner == _planId) {
        setState(
          () => _feedback[task.date] = {'pain': pain, 'fatigue': fatigue},
        );
      }
    } catch (error) {
      if (mounted) {
        showAppToast(context, '反馈保存失败：{0}'.trArgs([error]));
      }
    }
  }

  Future<void> _setComplete(TrainingTask task, bool value) async {
    if (_planBusy || _aiBusy) return;
    final owner = _planId;
    try {
      await MarathonTrainingService.setComplete(
        task.date,
        value,
        planId: owner,
      );
      if (mounted && owner == _planId) {
        setState(() {
          if (value) {
            _done.add(task.date);
          } else {
            _done.remove(task.date);
          }
        });
      }
    } catch (error) {
      if (mounted) showAppToast(context, '保存失败：{0}'.trArgs([error]));
    }
  }

  @override
  Widget build(BuildContext context) => _buildPlan(context);

  Widget _buildPlan(BuildContext context) {
    // 训练页的外观就是应用主题：起跑读数与训练手账保留各自的版式，
    // 其余四套共用主卡版式。
    final ink = context.colors;
    final style = ink.trainingLayout;
    final compact =
        MediaQuery.sizeOf(context).width < 540 ||
        MediaQuery.textScalerOf(context).scale(16) >= 24;
    final reminderUnavailable = _reminderBusy || _planBusy || _aiBusy;
    final isBuiltIn = _planId == MarathonTrainingService.id;
    final planName = _plan?['name'] as String? ?? '训练计划'.tr;
    final shortName = isBuiltIn ? '厦门马拉松'.tr : planName;
    final isReadout = style == TrainingLayout.readout;
    final isJournal = style == TrainingLayout.journal;
    final isCard = style == TrainingLayout.card;
    final raceDate = (_plan?['raceDate'] as String?)?.replaceAll('-', '.');
    return Scaffold(
      backgroundColor: ink.bg,
      appBar: _aiWaiting
          ? AppBar(
              title: Text('正在生成调整预览…'.tr),
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    setState(() {
                      ++_aiRequest;
                      _aiBusy = false;
                      _aiWaiting = false;
                    });
                    showAppToast(context, '已取消等待，迟到结果不会保存；已发出的服务请求可能仍计费'.tr);
                  },
                  child: Text('取消等待'.tr),
                ),
              ],
            )
          : AppBar(
              toolbarHeight: 48,
              centerTitle: false,
              leadingWidth: 40,
              titleSpacing: 0,
              backgroundColor: ink.bg,
              foregroundColor: ink.textPrimary,
              surfaceTintColor: Colors.transparent,
              shape: Border(
                bottom: BorderSide(
                  color: isJournal ? ink.textPrimary : ink.stroke,
                ),
              ),
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(width: 4),
                  if (!isJournal) ...[
                    Icon(
                      isReadout
                          ? Icons.double_arrow
                          : Icons.bar_chart_rounded,
                      size: 17,
                      color: ink.accent,
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (isCard) ...[
                    Text(
                      '跑迹'.tr,
                      style: TextStyle(
                        color: ink.accent,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 14,
                      color: ink.stroke,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ],
                  Flexible(
                    child: Text(
                      isJournal
                          ? '训练计划'.tr
                          : isReadout && isBuiltIn
                          ? '厦门马拉松训练计划'.tr
                          : planName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: ink.textPrimary,
                        fontSize: isJournal ? 15 : 13,
                        fontWeight: isCard || isReadout
                            ? FontWeight.bold
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                if (isJournal || (isReadout && raceDate != null))
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .29,
                    ),
                    child: Text(
                      isJournal ? shortName : raceDate!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isJournal ? ink.textSecondary : ink.textPrimary,
                        fontSize: 12,
                        fontFamily: isReadout ? 'Barlow Condensed' : null,
                        fontWeight: isReadout ? FontWeight.bold : null,
                      ),
                    ),
                  ),
                if (compact)
                  PopupMenuButton<String>(
                    tooltip: '更多训练设置'.tr,
                    enabled: !_aiBusy,
                    onSelected: (choice) {
                      if (choice == 'theme') {
                        showThemePicker(context);
                      } else if (choice == 'plans') {
                        _managePlans();
                      } else if (choice == 'share') {
                        _sharePlan();
                      } else if (choice == 'ai') {
                        _openAiSettings();
                      } else {
                        _settings();
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'theme',
                        child: Text('外观主题'.tr),
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'plans',
                        enabled: !reminderUnavailable,
                        child: Text('我的训练计划 · 添加赛事'.tr),
                      ),
                      PopupMenuItem(
                        value: 'share',
                        enabled: !_planBusy && !_shareBusy,
                        child: Text('分享完整训练计划'.tr),
                      ),
                      PopupMenuItem(value: 'ai', child: Text('AI 服务设置'.tr)),
                      PopupMenuItem(
                        value: 'reminder',
                        enabled: !reminderUnavailable,
                        child: Text('设置每日提醒时间'.tr),
                      ),
                    ],
                  )
                else ...[
                  IconButton(
                    tooltip: '分享完整训练计划'.tr,
                    icon: const Icon(Icons.ios_share),
                    onPressed: _shareBusy || _planBusy || _aiBusy
                        ? null
                        : _sharePlan,
                  ),
                  IconButton(
                    tooltip: '我的训练计划 · 添加赛事'.tr,
                    icon: const Icon(Icons.playlist_add),
                    onPressed: reminderUnavailable ? null : _managePlans,
                  ),
                  IconButton(
                    tooltip: 'AI 服务设置'.tr,
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: _aiBusy ? null : _openAiSettings,
                  ),
                  IconButton(
                    tooltip: '切换外观主题'.tr,
                    icon: const Icon(Icons.palette_outlined),
                    onPressed: () => showThemePicker(context),
                  ),
                  IconButton(
                    tooltip: '设置每日提醒时间'.tr,
                    icon: const Icon(Icons.notifications_outlined),
                    onPressed: reminderUnavailable ? null : _settings,
                  ),
                ],
              ],
            ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth:
                  MediaQuery.orientationOf(context) == Orientation.landscape
                  ? 1600
                  : 680,
            ),
            child: FutureBuilder<List<TrainingTask>>(
              future: _tasks,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.event_busy_outlined, size: 40),
                          const SizedBox(height: 16),
                          Text('训练计划读取失败，请重试。'.tr),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () => setState(() {
                              _tasks = _loadPlan();
                            }),
                            child: Text('重新加载'.tr),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return MarathonTrainingDashboard(
                  key: ValueKey(_planId),
                  planName: _plan?['name'] as String? ?? '厦门马拉松'.tr,
                  goalSummary: _plan?['goalMinutes'] is num
                      ? '目标：{0} 分钟（需结合训练评估）'.trArgs([_plan!['goalMinutes']])
                      : (_plan?['goal'] == null
                            ? '目标：健康完赛，按恢复情况调整'.tr
                            : '目标：{0}'.trArgs([_plan!['goal']])),
                  tasks: snapshot.data!,
                  now: widget.now,
                  completed: _done,
                  runsByDate: _runsByDate,
                  runsLoading: _runsLoading,
                  runsError: _runsError,
                  onRetryRuns: _reloadRuns,
                  feedback: _feedback,
                  reminderEnabled: _reminderEnabled,
                  reminderHour: _hour,
                  reminderMinute: _minute,
                  reminderBusy: _reminderBusy,
                  usesDailySummary: TrainingReminderService.usesDailySummary,
                  aiBusy: _aiBusy,
                  onComplete: _setComplete,
                  onFeedback: _recordFeedback,
                  onAiReview: _aiReview,
                  onAiSettings: _openAiSettings,
                  onSuggestAdjustments: _suggestAdjustments,
                  onReminderChanged: (value) =>
                      _changeReminder(value, _hour, _minute),
                  onReminderTime: _settings,
                );
              },
            ),
          ),
        ),
      ),
      bottomNavigationBar: _aiWaiting
          ? null
          : TrainingPlanNavBar(
              index: 0,
              onSelected: (index) {
                if (index != 0 && !_planBusy && !_aiBusy) {
                  _openSchedule(weekly: index == 2);
                }
              },
            ),
    );
  }
}
