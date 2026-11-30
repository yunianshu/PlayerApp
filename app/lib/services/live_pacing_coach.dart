import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'adaptive_training_service.dart';
import 'marathon_training_service.dart';
import 'tracking_policies.dart';

/// 本次跑步目标模式：自由跑 / 跟随今日训练课表 / 自定义长距离目标。
enum PacingGoalMode { free, dailyPlan, custom }

/// 配速分配策略。
enum PacingStrategy {
  /// 全程匀速巡航。
  even,

  /// 负配速（先慢后快）：前 25% 压慢蓄力、中段 50% 稳速、后 25% 提速收尾。
  negativeSplit,

  /// 有氧配速区间（重点控制上限不超速）。
  zone,
}

/// 单公里分段达成状态。
enum SplitPaceStatus { onTarget, tooFast, tooSlow }

/// 最近速度变化趋势诊断。
enum PaceTrendKind {
  /// 起跑前 2 公里明显冲太快。
  earlySurge,

  /// 连续两公里及以上持续掉速。
  continuousSlowdown,

  /// 连续渐进提速。
  progressiveSpeedup,

  /// 相邻公里忽快忽慢（波动过大）。
  erratic,

  /// 爬升路段导致的合理降速。
  uphillEffort,

  /// 单段偏快。
  fastDrift,

  /// 单段偏慢。
  slowDrift,

  /// 配速平稳且命中目标区间。
  steadyOnTarget,
}

/// 语音提醒触发源。
enum CoachVoiceKind {
  /// 起跑 350–850m 防冲太猛提醒。
  startSurge,

  /// 公里中间实时偏离纠偏短句。
  intraKmDrift,

  /// 每 1 公里完整趋势复盘 + 完赛预测 + 下段建议。
  kilometerReview,
}

/// 单次长跑配速目标模型（纯值对象，可序列化）。
class RunPacingGoal {
  final PacingGoalMode mode;
  final double targetKm;
  final int targetDurationSec;
  final PacingStrategy strategy;
  final int? zoneFastSecPerKm;
  final int? zoneSlowSecPerKm;
  final String? planTaskTitle;
  final String? planTaskDate;

  /// 今日课表模式但当天为休息日时，标记为无课表跑步任务（按自由跑执行）。
  final bool planRestDay;

  const RunPacingGoal({
    required this.mode,
    required this.targetKm,
    required this.targetDurationSec,
    this.strategy = PacingStrategy.negativeSplit,
    this.zoneFastSecPerKm,
    this.zoneSlowSecPerKm,
    this.planTaskTitle,
    this.planTaskDate,
    this.planRestDay = false,
  });

  const RunPacingGoal.free()
    : mode = PacingGoalMode.free,
      targetKm = 10,
      targetDurationSec = 3600,
      strategy = PacingStrategy.negativeSplit,
      zoneFastSecPerKm = null,
      zoneSlowSecPerKm = null,
      planTaskTitle = null,
      planTaskDate = null,
      planRestDay = false;

  /// 是否启用实时智能领跑教练。
  bool get isActive =>
      mode != PacingGoalMode.free &&
      !planRestDay &&
      validDistance(targetKm) &&
      validDuration(targetDurationSec) &&
      PrefsPaceGuard.valid(basePaceSecPerKm);

  /// 全程基准平均配速（秒/公里）。
  double get basePaceSecPerKm =>
      targetKm > 0 ? targetDurationSec / targetKm : 0;

  /// 负配速首尾偏移秒数：保证首 25% (+delta) 与末 25% (-delta) 严格对称，
  /// 全程积分恰好等于 targetDurationSec。
  double get _negDeltaSec =>
      targetKm >= 3 ? math.min(12.0, math.max(0.0, basePaceSecPerKm - 75)) : 0;

  /// 给定当前里程（公里，0 起算），返回当前阶段的目标区间 `(minSec, maxSec, idealSec)`。
  ({double minSec, double maxSec, double idealSec, String phaseKey})
  phaseTargetAtKm(double kmNow) {
    final base = basePaceSecPerKm;
    if (strategy == PacingStrategy.zone) {
      final a = (zoneFastSecPerKm?.toDouble() ?? math.max(60, base - 8));
      final b = (zoneSlowSecPerKm?.toDouble() ?? (base + 18));
      final minS = math.min(a, b);
      final maxS = math.max(a, b);
      return (
        minSec: minS,
        maxSec: maxS,
        idealSec: (minS + maxS) / 2,
        phaseKey: 'zone',
      );
    }
    if (strategy == PacingStrategy.negativeSplit && targetKm >= 3) {
      final ratio = (kmNow / targetKm).clamp(0.0, 1.0);
      final delta = _negDeltaSec;
      final double ideal;
      final String phaseKey;
      if (ratio < 0.25) {
        ideal = base + delta;
        phaseKey = 'warmup';
      } else if (ratio < 0.75) {
        ideal = base;
        phaseKey = 'cruise';
      } else {
        ideal = base - delta;
        phaseKey = 'kick';
      }
      return (
        minSec: math.max(60, ideal - 12),
        maxSec: ideal + 12,
        idealSec: ideal,
        phaseKey: phaseKey,
      );
    }
    return (
      minSec: math.max(60, base - 12),
      maxSec: base + 12,
      idealSec: base,
      phaseKey: 'even',
    );
  }

  /// 按当前策略计算跑到 [distanceM] 米时的计划累计耗时（秒）。
  double plannedSecondsAtMeters(double distanceM) {
    if (distanceM <= 0 || !distanceM.isFinite || targetKm <= 0) return 0;
    final km = distanceM / 1000;
    final base = basePaceSecPerKm;
    if (strategy != PacingStrategy.negativeSplit || targetKm < 3) {
      return km * base;
    }
    final delta = _negDeltaSec;
    final q1 = targetKm * 0.25;
    final q3 = targetKm * 0.75;
    var sec = 0.0;
    final s1 = math.min(km, q1);
    sec += s1 * (base + delta);
    if (km > q1) {
      final s2 = math.min(km, q3) - q1;
      sec += s2 * base;
    }
    if (km > q3) {
      final s3 = km - q3;
      sec += s3 * (base - delta);
    }
    return sec;
  }

  static bool validDistance(double km) =>
      km.isFinite && km >= 1.0 && km <= 100.0;

  static bool validDuration(int seconds) =>
      seconds >= 120 && seconds <= 24 * 3600;

  RunPacingGoal copyWith({
    PacingGoalMode? mode,
    double? targetKm,
    int? targetDurationSec,
    PacingStrategy? strategy,
    int? zoneFastSecPerKm,
    int? zoneSlowSecPerKm,
    String? planTaskTitle,
    String? planTaskDate,
    bool? planRestDay,
  }) {
    return RunPacingGoal(
      mode: mode ?? this.mode,
      targetKm: targetKm ?? this.targetKm,
      targetDurationSec: targetDurationSec ?? this.targetDurationSec,
      strategy: strategy ?? this.strategy,
      zoneFastSecPerKm: zoneFastSecPerKm ?? this.zoneFastSecPerKm,
      zoneSlowSecPerKm: zoneSlowSecPerKm ?? this.zoneSlowSecPerKm,
      planTaskTitle: planTaskTitle ?? this.planTaskTitle,
      planTaskDate: planTaskDate ?? this.planTaskDate,
      planRestDay: planRestDay ?? this.planRestDay,
    );
  }

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'targetKm': targetKm,
    'targetDurationSec': targetDurationSec,
    'strategy': strategy.name,
    'zoneFastSecPerKm': zoneFastSecPerKm,
    'zoneSlowSecPerKm': zoneSlowSecPerKm,
  };

  static RunPacingGoal fromJson(Map<String, Object?> map) {
    final modeName = map['mode'] as String?;
    final mode = PacingGoalMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => PacingGoalMode.free,
    );
    final stratName = map['strategy'] as String?;
    final strategy = PacingStrategy.values.firstWhere(
      (s) => s.name == stratName,
      orElse: () => PacingStrategy.negativeSplit,
    );
    final rawKm = (map['targetKm'] as num?)?.toDouble() ?? 10.0;
    final rawSec = (map['targetDurationSec'] as num?)?.toInt() ?? 3600;
    final km = validDistance(rawKm) ? rawKm : 10.0;
    final sec = validDuration(rawSec) ? rawSec : 3600;
    final fast = (map['zoneFastSecPerKm'] as num?)?.toInt();
    final slow = (map['zoneSlowSecPerKm'] as num?)?.toInt();
    return RunPacingGoal(
      mode: mode,
      targetKm: km,
      targetDurationSec: sec,
      strategy: strategy,
      zoneFastSecPerKm: fast != null && PrefsPaceGuard.valid(fast.toDouble())
          ? fast
          : null,
      zoneSlowSecPerKm: slow != null && PrefsPaceGuard.valid(slow.toDouble())
          ? slow
          : null,
    );
  }
}

class PrefsPaceGuard {
  static bool valid(double secPerKm) =>
      secPerKm.isFinite && secPerKm >= 90 && secPerKm <= 1800;
}

/// 已完成的单公里分段记录。
class KmSplitStat {
  final int kmIndex;
  final int splitSeconds;
  final double climbMeters;
  final int cumulativeSeconds;
  final double targetMinSec;
  final double targetMaxSec;
  final double targetIdealSec;
  final SplitPaceStatus status;

  const KmSplitStat({
    required this.kmIndex,
    required this.splitSeconds,
    required this.climbMeters,
    required this.cumulativeSeconds,
    required this.targetMinSec,
    required this.targetMaxSec,
    required this.targetIdealSec,
    required this.status,
  });
}

/// 教练语音播报事件。
class CoachVoiceEvent {
  final CoachVoiceKind kind;
  final int? kmIndex;
  final PaceTrendKind? trend;
  final PaceDeviation? realtimeDeviation;
  final String text;
  final String shortAdvice;

  const CoachVoiceEvent({
    required this.kind,
    required this.text,
    required this.shortAdvice,
    this.kmIndex,
    this.trend,
    this.realtimeDeviation,
  });
}

/// 供跑步页实时展示的教练分析快照。
enum PacingMilestoneStatus { planned, predicted, reached }

class PacingMilestone {
  final double distanceKm;
  final bool isFinish;
  final int? cumulativeSeconds;
  final PacingMilestoneStatus status;

  const PacingMilestone({
    required this.distanceKm,
    required this.isFinish,
    required this.cumulativeSeconds,
    required this.status,
  });
}

class LivePacingSnapshot {
  final RunPacingGoal goal;
  final double progress;
  final double phaseMinSec;
  final double phaseMaxSec;
  final double phaseIdealSec;
  final String phaseKey;

  /// 正数 = 比计划领先（秒），负数 = 比计划落后（秒）。
  final double? timeBankSec;

  /// 动态加权预计完赛总用时（秒）。
  final int? projectedFinishSec;
  final List<PacingMilestone> milestones;

  /// 剩余里程准时完赛所需配速（秒/公里）；已跑完目标距离时为 null。
  final double? requiredRemainingPaceSec;

  /// 落后过多触发安全熔断（不催促猛冲）。
  final bool safetyFuseActive;

  /// 当前短窗偏离方向（正常时为 null）。
  final PaceDeviation? liveDeviation;

  /// 最近一次速度趋势分类。
  final PaceTrendKind? latestTrend;

  /// 屏幕横幅单行教练建议。
  final String adviceText;

  /// 已完成的每公里分段（用于绘制配速变化微缩柱图）。
  final List<KmSplitStat> splits;

  const LivePacingSnapshot({
    required this.goal,
    required this.progress,
    required this.phaseMinSec,
    required this.phaseMaxSec,
    required this.phaseIdealSec,
    required this.phaseKey,
    required this.timeBankSec,
    required this.projectedFinishSec,
    this.milestones = const [],
    required this.requiredRemainingPaceSec,
    required this.safetyFuseActive,
    required this.liveDeviation,
    required this.latestTrend,
    required this.adviceText,
    required this.splits,
  });
}

/// 本次目标持久化与今日课表解析服务。
class PacingGoalStore extends ChangeNotifier {
  PacingGoalStore._();
  static final PacingGoalStore instance = PacingGoalStore._();

  static const _storageKey = 'pacing_goal_v1';

  RunPacingGoal _saved = const RunPacingGoal.free();
  RunPacingGoal get saved => _saved;

  Future<RunPacingGoal> load() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      _saved = const RunPacingGoal.free();
      return _saved;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _saved = RunPacingGoal.fromJson(Map<String, Object?>.from(decoded));
      } else {
        _saved = const RunPacingGoal.free();
      }
    } catch (_) {
      _saved = const RunPacingGoal.free();
    }
    return _saved;
  }

  Future<void> save(RunPacingGoal goal) async {
    final sp = await SharedPreferences.getInstance();
    if (!await sp.setString(_storageKey, jsonEncode(goal.toJson()))) {
      throw StateError('无法保存本次跑步目标');
    }
    _saved = goal;
    notifyListeners();
  }

  /// 查询指定日期（默认今天）的生效训练课表任务。
  static Future<TrainingTask?> todayTask({DateTime? now}) async {
    try {
      final d = now ?? DateTime.now();
      final key =
          '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
      final tasks = await AdaptiveTrainingService.effectiveTasks();
      for (final task in tasks) {
        if (task.date == key) return task;
      }
    } catch (_) {
      // 课表读取异常不阻断自由跑或自定义目标。
    }
    return null;
  }

  /// 由课表任务构造对应的配速目标。
  static RunPacingGoal goalFromTask(TrainingTask task) {
    if (!task.isRun || task.km < 1) {
      return RunPacingGoal(
        mode: PacingGoalMode.dailyPlan,
        targetKm: 5,
        targetDurationSec: 1800,
        strategy: PacingStrategy.even,
        planTaskTitle: task.title,
        planTaskDate: task.date,
        planRestDay: true,
      );
    }
    final fast = task.easyPace;
    final slow = task.slowPace;
    if (fast != null && slow != null && fast >= 90 && slow >= fast) {
      final hasRange = (slow - fast) >= 12;
      final midPace = (fast + slow) / 2.0;
      return RunPacingGoal(
        mode: PacingGoalMode.dailyPlan,
        targetKm: task.km,
        targetDurationSec: (task.km * midPace).round(),
        strategy: hasRange ? PacingStrategy.zone : PacingStrategy.even,
        zoneFastSecPerKm: fast,
        zoneSlowSecPerKm: slow,
        planTaskTitle: task.title,
        planTaskDate: task.date,
      );
    }
    // 无明确配速的课表默认按 6:00/km 负配速（长距离）或匀速处理。
    final defaultPace = task.km >= 10 ? 360 : 345;
    return RunPacingGoal(
      mode: PacingGoalMode.dailyPlan,
      targetKm: task.km,
      targetDurationSec: (task.km * defaultPace).round(),
      strategy: task.km >= 8
          ? PacingStrategy.negativeSplit
          : PacingStrategy.even,
      planTaskTitle: task.title,
      planTaskDate: task.date,
    );
  }

  /// 解析本次开跑实际生效的目标（含今日课表动态联动）。
  Future<RunPacingGoal> resolveActiveGoal({DateTime? now}) async {
    final base = await load();
    if (base.mode != PacingGoalMode.dailyPlan) return base;
    final task = await todayTask(now: now);
    if (task == null) {
      return base.copyWith(planRestDay: true, planTaskTitle: null);
    }
    return goalFromTask(task);
  }
}

/// 纯本地智能配速分析与多次语音调度引擎（无平台/网络依赖，可纯函数式测试）。
class LivePacingCoach {
  LivePacingCoach({
    required this.goal,
    this.intraConfirmSec = 18,
    this.startSurgeConfirmSec = 15,
    this.intraCooldownSec = 150,
    this.intraDeviationThresholdSec = 18,
  });

  final RunPacingGoal goal;
  final double intraConfirmSec;
  final double startSurgeConfirmSec;
  final double intraCooldownSec;
  final double intraDeviationThresholdSec;

  final List<KmSplitStat> _splits = [];
  List<KmSplitStat> get splits => List.unmodifiable(_splits);

  int _completedKm = 0;
  int _lastKmElapsedSec = 0;
  double _lastKmClimbM = 0;

  bool _startSurgeAnnounced = false;
  double _startSurgeForSec = 0;

  PaceDeviation? _liveDeviation;
  double _intraDeviatingForSec = 0;
  double _sinceAnyCoachVoiceSec = double.infinity;

  PaceTrendKind? _latestTrend;
  String? _latestAdviceZh;
  String? _latestAdviceEn;
  bool _halfwayAnnounced = false;
  bool _finalKickAnnounced = false;
  bool _goalReachedAnnounced = false;

  void reset() {
    _splits.clear();
    _completedKm = 0;
    _lastKmElapsedSec = 0;
    _lastKmClimbM = 0;
    _startSurgeAnnounced = false;
    _startSurgeForSec = 0;
    _liveDeviation = null;
    _intraDeviatingForSec = 0;
    _sinceAnyCoachVoiceSec = double.infinity;
    _latestTrend = null;
    _latestAdviceZh = null;
    _latestAdviceEn = null;
    _halfwayAnnounced = false;
    _finalKickAnnounced = false;
    _goalReachedAnnounced = false;
  }

  /// 每当定位推进时检查是否跨过整公里边界（支持每 1 公里完整趋势复盘）。
  /// 一次跨过多公里（如隧道恢复）时逐公里补齐分段，仅对最新公里发一次语音。
  CoachVoiceEvent? onDistanceUpdated({
    required double distanceM,
    required int elapsedSeconds,
    required double totalClimbM,
    required bool english,
  }) {
    if (!goal.isActive || distanceM < 1000) return null;
    final kmNow = distanceM ~/ 1000;
    if (kmNow <= _completedKm) return null;

    final deltaKm = kmNow - _completedKm;
    final avgSplitSec = ((elapsedSeconds - _lastKmElapsedSec) / deltaKm)
        .round()
        .clamp(1, 7200);
    final avgClimbM = math.max(0.0, (totalClimbM - _lastKmClimbM) / deltaKm);

    while (_completedKm < kmNow) {
      _completedKm++;
      final cumSec = _completedKm == kmNow
          ? elapsedSeconds
          : _lastKmElapsedSec + avgSplitSec;
      _lastKmElapsedSec = cumSec;
      final phase = goal.phaseTargetAtKm((_completedKm - 0.5).clamp(0, 999));
      final climbAllowance = avgClimbM >= 8
          ? (avgClimbM * 1.2).clamp(0.0, 35.0)
          : 0.0;
      final status = avgSplitSec < phase.minSec
          ? SplitPaceStatus.tooFast
          : avgSplitSec > phase.maxSec + climbAllowance
          ? SplitPaceStatus.tooSlow
          : SplitPaceStatus.onTarget;
      _splits.add(
        KmSplitStat(
          kmIndex: _completedKm,
          splitSeconds: avgSplitSec,
          climbMeters: avgClimbM,
          cumulativeSeconds: cumSec,
          targetMinSec: phase.minSec,
          targetMaxSec: phase.maxSec,
          targetIdealSec: phase.idealSec,
          status: status,
        ),
      );
    }
    _lastKmClimbM = totalClimbM;

    // 整公里复盘触发后重置段间偏离计时与冷却，防止刚播完整公里紧接着又播段间提醒。
    _sinceAnyCoachVoiceSec = 0;
    _intraDeviatingForSec = 0;
    _startSurgeForSec = 0;

    return _buildKilometerReview(
      latest: _splits.last,
      distanceM: distanceM,
      elapsedSeconds: elapsedSeconds,
      english: english,
    );
  }

  /// 每秒调用一次：检测起跑冲太猛（350–850m）与公里中间的持续偏离提醒。
  /// 距离下一个整公里不足 180m 时自动静默，合并至即将到来的整公里复盘。
  CoachVoiceEvent? feedRealtime({
    required double distanceM,
    required int elapsedSeconds,
    required double? currentPaceSecPerKm,
    required double totalClimbM,
    required double dtSeconds,
    required bool english,
  }) {
    if (!goal.isActive || !dtSeconds.isFinite || dtSeconds <= 0) return null;
    if (!_sinceAnyCoachVoiceSec.isInfinite) {
      _sinceAnyCoachVoiceSec += dtSeconds;
    }

    final kmNow = distanceM / 1000;
    final phase = goal.phaseTargetAtKm(kmNow);
    if (currentPaceSecPerKm == null ||
        !currentPaceSecPerKm.isFinite ||
        currentPaceSecPerKm <= 0) {
      _liveDeviation = null;
      _intraDeviatingForSec = 0;
      _startSurgeForSec = 0;
      return null;
    }

    // 1) 起跑防冲保护：首公里 350m–850m 内，比首段下限还快 18s/km 以上。
    if (!_startSurgeAnnounced && distanceM >= 350 && distanceM <= 850) {
      if (currentPaceSecPerKm < phase.minSec - intraDeviationThresholdSec) {
        _liveDeviation = PaceDeviation.tooFast;
        _startSurgeForSec += dtSeconds;
        if (_startSurgeForSec >= startSurgeConfirmSec) {
          _startSurgeAnnounced = true;
          _sinceAnyCoachVoiceSec = 0;
          _intraDeviatingForSec = 0;
          final cur = _spokenPace(currentPaceSecPerKm, english);
          final tgt = _spokenPace(phase.idealSec, english);
          final zh = '起步偏快，当前配速${_spokenPace(currentPaceSecPerKm, false)}，'
              '长距离注意压住呼吸，放慢到${_spokenPace(phase.idealSec, false)}左右';
          final en = 'Fast start at $cur. Settle your breathing and ease back '
              'toward $tgt per kilometer';
          _latestAdviceZh = '起步偏快，建议放慢至 ${formatPaceInput(phase.idealSec)}/km';
          _latestAdviceEn =
              'Fast start · ease back to ${formatPaceInput(phase.idealSec)}/km';
          return CoachVoiceEvent(
            kind: CoachVoiceKind.startSurge,
            realtimeDeviation: PaceDeviation.tooFast,
            text: english ? en : zh,
            shortAdvice: english ? _latestAdviceEn! : _latestAdviceZh!,
          );
        }
      } else {
        _startSurgeForSec = 0;
      }
    }

    // 计算当前滑窗偏离状态（供 UI 实时指示）。
    final recentClimb = math.max(0.0, totalClimbM - _lastKmClimbM);
    final climbAllowance = recentClimb >= 6
        ? (recentClimb * 1.5).clamp(0.0, 30.0)
        : 0.0;
    PaceDeviation? dev;
    if (currentPaceSecPerKm < phase.minSec - intraDeviationThresholdSec) {
      dev = PaceDeviation.tooFast;
    } else if (currentPaceSecPerKm >
        phase.maxSec + intraDeviationThresholdSec + climbAllowance) {
      dev = PaceDeviation.tooSlow;
    }
    if (dev == null) {
      _liveDeviation = null;
      _intraDeviatingForSec = 0;
      return null;
    }
    if (dev != _liveDeviation) {
      _liveDeviation = dev;
      _intraDeviatingForSec = 0;
      return null;
    }
    _intraDeviatingForSec += dtSeconds;

    // 2) 公里中间纠偏条件：已跑过 1.15km、不在整公里前后 180m 窗口、不在终点前 150m、冷却已满。
    final meterInKm = distanceM % 1000;
    final nearKmBoundary = meterInKm < 180 || meterInKm > 820;
    final nearGoalFinish =
        (goal.targetKm * 1000 - distanceM).abs() < 150 &&
        distanceM <= goal.targetKm * 1000 + 150;
    final cooledDown =
        _sinceAnyCoachVoiceSec.isInfinite ||
        _sinceAnyCoachVoiceSec >= intraCooldownSec;

    if (distanceM < 1150 ||
        nearKmBoundary ||
        nearGoalFinish ||
        !cooledDown ||
        _intraDeviatingForSec < intraConfirmSec) {
      return null;
    }

    _sinceAnyCoachVoiceSec = 0;
    _intraDeviatingForSec = 0;
    final fast = dev == PaceDeviation.tooFast;
    final zh = fast
        ? '当前配速${_spokenPace(currentPaceSecPerKm, false)}，速度偏快，'
              '收一点步幅稳在${_spokenPace(phase.idealSec, false)}'
        : '当前配速${_spokenPace(currentPaceSecPerKm, false)}，速度有所下滑，'
              '加快一点步频回到${_spokenPace(phase.idealSec, false)}';
    final en = fast
        ? 'Current pace ${_spokenPace(currentPaceSecPerKm, true)}, faster than planned. '
              'Shorten your stride toward ${_spokenPace(phase.idealSec, true)}'
        : 'Current pace ${_spokenPace(currentPaceSecPerKm, true)}, slowing down. '
              'Lift your cadence toward ${_spokenPace(phase.idealSec, true)}';
    _latestAdviceZh = fast
        ? '实时偏快 · 收小步幅回到 ${formatPaceInput(phase.idealSec)}/km'
        : '实时掉速 · 轻提步频回到 ${formatPaceInput(phase.idealSec)}/km';
    _latestAdviceEn = fast
        ? 'Running hot · ease to ${formatPaceInput(phase.idealSec)}/km'
        : 'Pace dipping · lift cadence to ${formatPaceInput(phase.idealSec)}/km';

    return CoachVoiceEvent(
      kind: CoachVoiceKind.intraKmDrift,
      realtimeDeviation: dev,
      text: english ? en : zh,
      shortAdvice: english ? _latestAdviceEn! : _latestAdviceZh!,
    );
  }

  /// 生成当前时刻的 UI 分析快照。
  LivePacingSnapshot snapshot({
    required double distanceM,
    required int elapsedSeconds,
    required bool english,
  }) {
    final kmNow = distanceM / 1000;
    final phase = goal.phaseTargetAtKm(kmNow);
    final progress = goal.targetKm > 0
        ? (kmNow / goal.targetKm).clamp(0.0, 1.0)
        : 0.0;
    double? timeBank;
    int? projectedSec;
    double? weightedRemPace;
    double? reqPace;
    var safetyFuse = false;

    if (distanceM >= 50 && elapsedSeconds >= 10) {
      final planned = goal.plannedSecondsAtMeters(distanceM);
      timeBank = planned - elapsedSeconds;
      final avgPace = elapsedSeconds / kmNow;
      final recentPace = _recentPaceEstimate(avgPace);
      final remKm = math.max(0.0, goal.targetKm - kmNow);
      if (remKm > 0) {
        weightedRemPace = 0.35 * avgPace + 0.65 * recentPace;
        projectedSec = (elapsedSeconds + remKm * weightedRemPace).round();
      } else {
        projectedSec = elapsedSeconds;
      }
      if (remKm > 0.05) {
        reqPace = (goal.targetDurationSec - elapsedSeconds) / remKm;
        if (goal.basePaceSecPerKm - reqPace > 22) {
          safetyFuse = true;
        }
      }
    }

    final defaultZh = switch (phase.phaseKey) {
      'warmup' =>
        '前程蓄力段 · 目标 ${formatPaceInput(phase.idealSec)}/km，压稳呼吸别抢跑',
      'cruise' => '中程巡航段 · 稳住 ${formatPaceInput(phase.idealSec)}/km 节奏',
      'kick' => '后程收尾段 · 体感轻松可提至 ${formatPaceInput(phase.idealSec)}/km',
      'zone' =>
        '有氧区间 ${formatPaceInput(phase.minSec)}–${formatPaceInput(phase.maxSec)}/km',
      _ => '匀速目标 ${formatPaceInput(phase.idealSec)}/km · 保持稳定步频',
    };
    final defaultEn = switch (phase.phaseKey) {
      'warmup' =>
        'Easy opener · target ${formatPaceInput(phase.idealSec)}/km, stay relaxed',
      'cruise' =>
        'Cruise phase · hold steady at ${formatPaceInput(phase.idealSec)}/km',
      'kick' =>
        'Final kick · push toward ${formatPaceInput(phase.idealSec)}/km if strong',
      'zone' =>
        'Target zone ${formatPaceInput(phase.minSec)}–${formatPaceInput(phase.maxSec)}/km',
      _ => 'Even target ${formatPaceInput(phase.idealSec)}/km · smooth cadence',
    };

    return LivePacingSnapshot(
      goal: goal,
      progress: progress,
      phaseMinSec: phase.minSec,
      phaseMaxSec: phase.maxSec,
      phaseIdealSec: phase.idealSec,
      phaseKey: phase.phaseKey,
      timeBankSec: timeBank,
      projectedFinishSec: projectedSec,
      milestones: _milestones(kmNow, elapsedSeconds, weightedRemPace),
      requiredRemainingPaceSec: reqPace,
      safetyFuseActive: safetyFuse,
      liveDeviation: _liveDeviation,
      latestTrend: _latestTrend,
      adviceText: english
          ? (_latestAdviceEn ?? defaultEn)
          : (_latestAdviceZh ?? defaultZh),
      splits: splits,
    );
  }

  List<PacingMilestone> _milestones(
    double kmNow,
    int elapsedSeconds,
    double? weightedRemPace,
  ) {
    if (!goal.isActive) return const [];
    final distances = [
      for (final km in [5.0, 10.0, 20.0, 30.0])
        if (km < goal.targetKm) km,
      goal.targetKm,
    ];
    return List.unmodifiable([
      for (final km in distances)
        _milestone(km, kmNow, elapsedSeconds, weightedRemPace),
    ]);
  }

  PacingMilestone _milestone(
    double km,
    double kmNow,
    int elapsedSeconds,
    double? weightedRemPace,
  ) {
    final isFinish = km == goal.targetKm;
    if (kmNow >= km) {
      // Whole-kilometre cumulative splits capture the crossing; the current
      // elapsed time may already include distance beyond this checkpoint.
      int? cumulative;
      if (km == km.roundToDouble()) {
        final index = km.toInt() - 1;
        if (index >= 0 &&
            index < _splits.length &&
            _splits[index].kmIndex == km.toInt()) {
          cumulative = _splits[index].cumulativeSeconds;
        }
      }
      return PacingMilestone(
        distanceKm: km,
        isFinish: isFinish,
        cumulativeSeconds: cumulative,
        status: PacingMilestoneStatus.reached,
      );
    }
    final pace = weightedRemPace;
    return PacingMilestone(
      distanceKm: km,
      isFinish: isFinish,
      cumulativeSeconds: pace == null
          ? goal.plannedSecondsAtMeters(km * 1000).round()
          : (elapsedSeconds + (km - kmNow) * pace).round(),
      status: pace == null
          ? PacingMilestoneStatus.planned
          : PacingMilestoneStatus.predicted,
    );
  }

  double _recentPaceEstimate(double fallbackAvgPace) {
    if (_splits.isEmpty) return fallbackAvgPace;
    if (_splits.length == 1) return _splits.last.splitSeconds.toDouble();
    final a = _splits[_splits.length - 1].splitSeconds;
    final b = _splits[_splits.length - 2].splitSeconds;
    return (a * 0.6 + b * 0.4);
  }

  PaceTrendKind _classifyTrend(KmSplitStat latest) {
    final n = _splits.length;
    final climbAllowance = latest.climbMeters >= 8
        ? (latest.climbMeters * 1.2).clamp(0.0, 35.0)
        : 0.0;
    if (latest.kmIndex <= 2 && latest.splitSeconds < latest.targetMinSec - 6) {
      return PaceTrendKind.earlySurge;
    }
    if (latest.climbMeters >= 10 &&
        latest.splitSeconds > latest.targetMaxSec &&
        latest.splitSeconds <= latest.targetMaxSec + climbAllowance + 8) {
      return PaceTrendKind.uphillEffort;
    }
    if (n >= 3) {
      final s1 = _splits[n - 3].splitSeconds;
      final s2 = _splits[n - 2].splitSeconds;
      final s3 = _splits[n - 1].splitSeconds;
      final d1 = s2 - s1;
      final d2 = s3 - s2;
      if (d1 >= 8 && d2 >= 8) {
        return PaceTrendKind.continuousSlowdown;
      }
      if (d1 <= -6 && d2 <= -6 && latest.status != SplitPaceStatus.tooFast) {
        return PaceTrendKind.progressiveSpeedup;
      }
      if (d1.abs() >= 20 && d2.abs() >= 20 && d1.sign != d2.sign) {
        return PaceTrendKind.erratic;
      }
    }
    if (latest.status == SplitPaceStatus.tooFast) {
      return PaceTrendKind.fastDrift;
    }
    if (latest.status == SplitPaceStatus.tooSlow) {
      return PaceTrendKind.slowDrift;
    }
    return PaceTrendKind.steadyOnTarget;
  }

  CoachVoiceEvent _buildKilometerReview({
    required KmSplitStat latest,
    required double distanceM,
    required int elapsedSeconds,
    required bool english,
  }) {
    final km = latest.kmIndex;
    final trend = _classifyTrend(latest);
    _latestTrend = trend;

    final prev = _splits.length >= 2 ? _splits[_splits.length - 2] : null;
    final deltaPrev = prev != null
        ? latest.splitSeconds - prev.splitSeconds
        : 0;

    // 1. 分段用时 + 速度变化过程描述
    final splitSpokenZh = _spokenPace(latest.splitSeconds.toDouble(), false);
    final splitSpokenEn = _spokenPace(latest.splitSeconds.toDouble(), true);

    String changeZh;
    String changeEn;
    if (prev == null) {
      if (trend == PaceTrendKind.earlySurge ||
          latest.status == SplitPaceStatus.tooFast) {
        final fastBy = (latest.targetIdealSec - latest.splitSeconds)
            .round()
            .abs();
        changeZh = '起步比计划快$fastBy秒';
        changeEn = '$fastBy seconds faster than planned opener';
      } else if (latest.status == SplitPaceStatus.tooSlow) {
        final slowBy = (latest.splitSeconds - latest.targetIdealSec)
            .round()
            .abs();
        changeZh = '比首段目标慢$slowBy秒';
        changeEn = '$slowBy seconds slower than target opener';
      } else {
        changeZh = '起步配速稳在目标区间';
        changeEn = 'right in your target opener zone';
      }
    } else if (trend == PaceTrendKind.continuousSlowdown) {
      final drop2 =
          latest.splitSeconds - _splits[_splits.length - 3].splitSeconds;
      changeZh = '连续两公里掉速共${drop2.abs()}秒';
      changeEn = 'slowed for two straight kilometers by ${drop2.abs()} seconds';
    } else if (trend == PaceTrendKind.erratic) {
      changeZh =
          '比上一公里${deltaPrev > 0 ? '慢' : '快'}了${deltaPrev.abs()}秒，最近配速波动偏大';
      changeEn =
          '${deltaPrev.abs()} seconds ${deltaPrev > 0 ? 'slower' : 'faster'} than last km, pace is swinging';
    } else if (deltaPrev <= -6) {
      changeZh = '比上一公里提速${-deltaPrev}秒';
      changeEn = '${-deltaPrev} seconds faster than last kilometer';
    } else if (deltaPrev >= 6) {
      changeZh = '比上一公里掉速$deltaPrev秒';
      changeEn = '$deltaPrev seconds slower than last kilometer';
    } else {
      changeZh = '与上一公里配速基本持平';
      changeEn = 'holding steady with last kilometer';
    }

    // 2. 是否已完成全部目标距离
    final remKm = goal.targetKm - (distanceM / 1000);
    if (!_goalReachedAnnounced && remKm <= 0.05) {
      _goalReachedAnnounced = true;
      final diffTotal = goal.targetDurationSec - elapsedSeconds;
      final finishZh = _spokenClock(elapsedSeconds, false);
      final finishEn = _spokenClock(elapsedSeconds, true);
      final outcomeZh = diffTotal >= 10
          ? '比预期目标快${_spokenShortDiff(diffTotal, false)}完赛，表现太棒了！'
          : diffTotal <= -10
          ? '比预期慢${_spokenShortDiff(-diffTotal, false)}，坚持完成目标同样出色！'
          : '精准命中预期时间完赛，配速控制满分！';
      final outcomeEn = diffTotal >= 10
          ? '${_spokenShortDiff(diffTotal, true)} ahead of your goal, awesome job!'
          : diffTotal <= -10
          ? '${_spokenShortDiff(-diffTotal, true)} behind target, strong finish!'
          : 'right on your target time, textbook pacing!';
      final targetShown = _formatKm(goal.targetKm);
      _latestAdviceZh = '已达成 $targetShown km 目标 · 总用时 ${formatClock(elapsedSeconds)}';
      _latestAdviceEn =
          'Goal $targetShown km complete · ${formatClock(elapsedSeconds)}';
      return CoachVoiceEvent(
        kind: CoachVoiceKind.kilometerReview,
        kmIndex: km,
        trend: trend,
        text: english
            ? 'Kilometer $km, last km $splitSpokenEn. Goal distance $targetShown km complete in $finishEn, $outcomeEn'
            : '第$km公里，用时$splitSpokenZh。已完成目标$targetShown公里，总用时$finishZh，$outcomeZh',
        shortAdvice: english ? _latestAdviceEn! : _latestAdviceZh!,
      );
    }

    // 3. 目标盈亏 + 趋势加权完赛预测
    final plannedNow = goal.plannedSecondsAtMeters(distanceM);
    final timeBank = (plannedNow - elapsedSeconds).round();
    final avgPace = elapsedSeconds / (distanceM / 1000);
    final recentPace = _recentPaceEstimate(avgPace);
    final weightedRemPace = 0.35 * avgPace + 0.65 * recentPace;
    final projectedTotal = (elapsedSeconds + math.max(0, remKm) * weightedRemPace)
        .round();

    String statusZh;
    String statusEn;
    if (timeBank >= 12) {
      statusZh =
          '累计比计划快${_spokenShortDiff(timeBank, false)}，预计${_spokenClock(projectedTotal, false)}完赛';
      statusEn =
          '${_spokenShortDiff(timeBank, true)} ahead of schedule, projected finish ${_spokenClock(projectedTotal, true)}';
    } else if (timeBank <= -12) {
      statusZh =
          '累计比计划慢${_spokenShortDiff(-timeBank, false)}，预计${_spokenClock(projectedTotal, false)}完赛';
      statusEn =
          '${_spokenShortDiff(-timeBank, true)} behind schedule, projected finish ${_spokenClock(projectedTotal, true)}';
    } else {
      statusZh = '总用时准点咬住目标，预计${_spokenClock(projectedTotal, false)}完赛';
      statusEn =
          'right on schedule, projected finish ${_spokenClock(projectedTotal, true)}';
    }

    // 4. 下一公里可执行调整建议 + 安全熔断 + 赛段切换提示
    final nextPhase = goal.phaseTargetAtKm(km + 0.5);
    final requiredPace = (goal.targetDurationSec - elapsedSeconds) / remKm;
    final safetyFuse = goal.basePaceSecPerKm - requiredPace > 22;
    final inFirstSixtyPct = (km / goal.targetKm) <= 0.6;

    String adviceVoiceZh;
    String adviceVoiceEn;

    if (trend == PaceTrendKind.earlySurge ||
        (inFirstSixtyPct &&
            (trend == PaceTrendKind.fastDrift || timeBank >= 35))) {
      adviceVoiceZh =
          '长距离前程偏快容易后程掉速，下一公里建议压回${_spokenPace(nextPhase.idealSec, false)}左右';
      adviceVoiceEn =
          'Going out too fast risks fading late; ease next km back to ${_spokenPace(nextPhase.idealSec, true)}';
      _latestAdviceZh =
          '前程偏快 · 下公里建议压回 ${formatPaceInput(nextPhase.idealSec)}/km';
      _latestAdviceEn =
          'Early pace fast · ease next km to ${formatPaceInput(nextPhase.idealSec)}/km';
    } else if (trend == PaceTrendKind.uphillEffort) {
      adviceVoiceZh =
          '本公里有明显上坡，配速略慢属正常，缩小步幅把下段稳在${_spokenPace(nextPhase.idealSec, false)}';
      adviceVoiceEn =
          'Uphill kilometer explains the slower split; shorten stride and settle near ${_spokenPace(nextPhase.idealSec, true)}';
      _latestAdviceZh =
          '上坡合理降速 · 平路恢复 ${formatPaceInput(nextPhase.idealSec)}/km';
      _latestAdviceEn =
          'Uphill effort · settle back to ${formatPaceInput(nextPhase.idealSec)}/km';
    } else if (safetyFuse && timeBank < -20) {
      final safeHold = math.max(
        goal.basePaceSecPerKm + 8,
        math.min(recentPace, goal.basePaceSecPerKm + 35),
      );
      final realisticFinish = (elapsedSeconds + remKm * safeHold).round();
      adviceVoiceZh =
          '目前落后较多，切勿猛冲硬追谨防拉伤，建议按${_spokenPace(safeHold, false)}稳住节奏，预计${_spokenClock(realisticFinish, false)}安全完赛';
      adviceVoiceEn =
          'Do not surge hard to chase the clock; hold a steady ${_spokenPace(safeHold, true)} for a strong ${_spokenClock(realisticFinish, true)} finish';
      _latestAdviceZh =
          '安全熔断 · 勿猛冲，稳在 ${formatPaceInput(safeHold)}/km 完赛';
      _latestAdviceEn =
          'Pace guard · hold steady ${formatPaceInput(safeHold)}/km, no surging';
    } else if (timeBank <= -15) {
      final targetNext = requiredPace.clamp(
        nextPhase.minSec - 10,
        nextPhase.maxSec,
      );
      final remShown = _formatKm(remKm);
      adviceVoiceZh =
          '剩余$remShown公里每公里稳在${_spokenPace(targetNext, false)}即可追回，放松肩臂加快一点步频';
      adviceVoiceEn =
          'Hold ${_spokenPace(targetNext, true)} over the remaining $remShown km to get back on goal; relax shoulders and quicken cadence';
      _latestAdviceZh =
          '连续纠偏 · 下公里建议稳在 ${formatPaceInput(targetNext)}/km';
      _latestAdviceEn =
          'Recovering · aim for ${formatPaceInput(targetNext)}/km next km';
    } else if (trend == PaceTrendKind.erratic) {
      adviceVoiceZh =
          '忽快忽慢非常消耗体能，下一公里请锁定${_spokenPace(nextPhase.idealSec, false)}稳住步频';
      adviceVoiceEn =
          'Pace swings burn extra energy; lock into ${_spokenPace(nextPhase.idealSec, true)} next kilometer';
      _latestAdviceZh =
          '配速波动大 · 锁定 ${formatPaceInput(nextPhase.idealSec)}/km 稳步频';
      _latestAdviceEn =
          'Uneven splits · lock into ${formatPaceInput(nextPhase.idealSec)}/km';
    } else if (!_finalKickAnnounced &&
        goal.strategy == PacingStrategy.negativeSplit &&
        nextPhase.phaseKey == 'kick') {
      _finalKickAnnounced = true;
      adviceVoiceZh =
          '已进入最后四分之一提速段，若呼吸平稳可提速至${_spokenPace(nextPhase.idealSec, false)}冲刺收尾';
      adviceVoiceEn =
          'Entering the final quarter kick; if breathing feels controlled, pick up toward ${_spokenPace(nextPhase.idealSec, true)}';
      _latestAdviceZh =
          '后程提速段 · 可顺势提至 ${formatPaceInput(nextPhase.idealSec)}/km';
      _latestAdviceEn =
          'Final kick · lift toward ${formatPaceInput(nextPhase.idealSec)}/km';
    } else if (!_halfwayAnnounced &&
        goal.targetKm >= 4 &&
        km >= (goal.targetKm / 2).ceil()) {
      _halfwayAnnounced = true;
      adviceVoiceZh =
          '已完成过半里程，配速控制很稳，下一公里继续保持${_spokenPace(nextPhase.idealSec, false)}';
      adviceVoiceEn =
          'Past halfway with steady splits; keep cruising at ${_spokenPace(nextPhase.idealSec, true)}';
      _latestAdviceZh =
          '过半稳健 · 继续保持 ${formatPaceInput(nextPhase.idealSec)}/km';
      _latestAdviceEn =
          'Past halfway · keep holding ${formatPaceInput(nextPhase.idealSec)}/km';
    } else {
      adviceVoiceZh = '节奏很稳，下一公里继续保持${_spokenPace(nextPhase.idealSec, false)}';
      adviceVoiceEn =
          'Smooth rhythm, keep holding ${_spokenPace(nextPhase.idealSec, true)} next kilometer';
      _latestAdviceZh =
          '配速达标 · 继续稳住 ${formatPaceInput(nextPhase.idealSec)}/km';
      _latestAdviceEn =
          'On target · keep steady at ${formatPaceInput(nextPhase.idealSec)}/km';
    }

    final fullZh = '第$km公里，用时$splitSpokenZh，$changeZh。$statusZh。$adviceVoiceZh';
    final fullEn =
        'Kilometer $km, $splitSpokenEn, $changeEn. $statusEn. $adviceVoiceEn';

    return CoachVoiceEvent(
      kind: CoachVoiceKind.kilometerReview,
      kmIndex: km,
      trend: trend,
      text: english ? fullEn : fullZh,
      shortAdvice: english ? _latestAdviceEn! : _latestAdviceZh!,
    );
  }

  static String _formatKm(double km) =>
      (km - km.roundToDouble()).abs() < 0.05
      ? km.round().toString()
      : km.toStringAsFixed(1);

  static String formatClock(int totalSec) {
    final s = math.max(0, totalSec);
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
    }
    return '$m:${sec.toString().padLeft(2, '0')}';
  }

  static String _spokenPace(double secPerKm, bool english) {
    final total = secPerKm.round().clamp(1, 7200);
    final m = total ~/ 60;
    final s = total % 60;
    if (english) {
      return s == 0 ? '$m minutes' : '$m minutes $s seconds';
    }
    return '$m分${s.toString().padLeft(2, '0')}秒';
  }

  static String _spokenShortDiff(int seconds, bool english) {
    final s = math.max(0, seconds);
    final m = s ~/ 60;
    final rem = s % 60;
    if (english) {
      if (m == 0) return '$rem seconds';
      if (rem == 0) return '$m minutes';
      return '$m minutes $rem seconds';
    }
    if (m == 0) return '$rem秒';
    if (rem == 0) return '$m分钟';
    return '$m分${rem.toString().padLeft(2, '0')}秒';
  }

  static String _spokenClock(int totalSec, bool english) {
    final s = math.max(0, totalSec);
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    if (english) {
      if (h > 0) {
        return sec == 0
            ? '$h hours $m minutes'
            : '$h hours $m minutes $sec seconds';
      }
      return sec == 0 ? '$m minutes' : '$m minutes $sec seconds';
    }
    if (h > 0) {
      return sec == 0
          ? '$h小时$m分'
          : '$h小时$m分${sec.toString().padLeft(2, '0')}秒';
    }
    return sec == 0 ? '$m分钟' : '$m分${sec.toString().padLeft(2, '0')}秒';
  }
}
