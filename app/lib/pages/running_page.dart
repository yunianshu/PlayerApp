import 'dart:async';

import 'package:flutter/material.dart';

import '../widgets/app_toast.dart';

import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/background_service.dart';
import '../services/live_pacing_coach.dart';
import '../services/run_prs.dart';
import '../services/run_storage.dart';
import '../services/run_tracker.dart';
import '../services/tts_service.dart';
import '../services/run_feedback_diagnostics.dart';
import '../services/tracking_policies.dart';
import '../widgets/common.dart';
import '../widgets/run_finish_overlay.dart';
import '../widgets/run_readout.dart';
import 'summary_page.dart';

/// 跑步进行中：轨迹 + 实时距离/时长/配速/卡路里 + 暂停/停止/锁屏。
/// 支持：每公里语音播报、低速自动暂停、目标配速提醒。
class RunningPage extends StatefulWidget {
  const RunningPage({super.key});

  static Route<void> route() => MaterialPageRoute(
    builder: (_) => const RunningPage(),
    fullscreenDialog: true,
  );

  @override
  State<RunningPage> createState() => _RunningPageState();
}

class _RunningPageState extends State<RunningPage> with WidgetsBindingObserver {
  bool _locked = false;
  bool _ending = false;
  bool _manuallyResuming = false;

  /// 长按结束后的全屏结束动画：展示期间拦截交互，进总结页时随页面移除。
  bool _finishing = false;
  late final RunTracker _tracker;
  Timer? _paceTimer;
  PaceTargetEvaluator? _paceEvaluator;
  PaceDeviation? _paceDeviation;
  double? _best1kmSec;
  double? _longestDistanceM;
  bool _longestAnnounced = false;
  bool _halfMarathonAnnounced = false;
  bool _fullMarathonAnnounced = false;
  DateTime? _lastGpsVoiceAt;

  /// 上次自动暂停/恢复通知时间：临界抖动造成的短周期翻转只切状态、
  /// 不再震动和播报（反复播报会在鸿蒙上不断抢占音频焦点打断音乐）。
  static const _autoPauseNotifyGap = Duration(seconds: 45);
  DateTime? _lastAutoPauseNotifyAt;
  String? _recordBanner;
  Timer? _recordBannerTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    RunFeedbackDiagnostics.event('running_page', 'opened', {
      'autoPauseEnabled': Prefs.instance.autoPauseEnabled,
      'targetPaceEnabled': Prefs.instance.paceTargetSecPerKm > 0,
      'voiceEnabled': Prefs.instance.voiceEnabled,
    });
    _tracker = context.read<RunTracker>();
    _tracker.onInterval = _announceInterval;
    _tracker.onAutoPause = _onAutoPause;
    _tracker.onGpsStatus = _onGpsStatus;
    _tracker.onCoachVoice = _onCoachVoice;
    if (Prefs.instance.voiceEnabled) {
      if (_tracker.state == RunState.running) {
        unawaited(TtsService.speak(_startRunSpeech(), flush: true));
      } else {
        unawaited(TtsService.ensureInitialized());
      }
    }
    unawaited(_loadPersonalRecords());
    unawaited(_checkNotificationPermission());
    // 启用本次智能领跑目标时由 LivePacingCoach 统一接管配速监控，避免双通道重复提醒。
    if (!_tracker.pacingGoal.isActive &&
        Prefs.instance.paceTargetSecPerKm > 0) {
      _paceEvaluator = PaceTargetEvaluator(
        targetSecPerKm: Prefs.instance.paceTargetSecPerKm,
      );
      _paceTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _feedPaceTarget(),
      );
    }
  }

  String _startRunSpeech() {
    final goal = _tracker.pacingGoal;
    if (!goal.isActive) return '开始跑步！'.tr;
    final en = LocaleController.instance.isEnglish;
    final km = (goal.targetKm - goal.targetKm.roundToDouble()).abs() < 0.05
        ? goal.targetKm.round().toString()
        : goal.targetKm.toStringAsFixed(1);
    final firstIdeal = goal.phaseTargetAtKm(0).idealSec;
    final m = firstIdeal.round() ~/ 60;
    final s = firstIdeal.round() % 60;
    if (en) {
      return 'Start running! Goal $km kilometers, opener target $m minutes $s seconds per kilometer.';
    }
    return '开始跑步！本次目标$km公里，首段建议配速$m分${s.toString().padLeft(2, '0')}秒。';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    RunFeedbackDiagnostics.event('running_page', 'lifecycle', {
      'state': state.name,
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    RunFeedbackDiagnostics.event('running_page', 'closed');
    _paceTimer?.cancel();
    _recordBannerTimer?.cancel();
    _tracker.onInterval = null;
    _tracker.onAutoPause = null;
    _tracker.onGpsStatus = null;
    _tracker.onCoachVoice = null;
    if (!_finishing && Prefs.instance.voiceEnabled) {
      unawaited(TtsService.stop());
    }
    super.dispose();
  }

  /// 通知权限引导：Android 13+ 未授予时锁屏看不到实时成绩，
  /// 提示一次并给出跳设置的入口。
  Future<void> _checkNotificationPermission() async {
    try {
      final granted = await BackgroundService.hasNotificationPermission();
      if (granted || !mounted) return;
      showAppToast(
        context,
        '未授予通知权限，锁屏将看不到实时成绩'.tr,
        duration: const Duration(seconds: 8),
        actionLabel: '去开启'.tr,
        onAction: () => unawaited(BackgroundService.openNotificationSettings()),
      );
    } on Object {
      // 引导失败不影响跑步。
    }
  }

  /// 载入个人纪录（开跑前的历史最好成绩），供破纪录播报比对。
  Future<void> _loadPersonalRecords() async {
    try {
      final prs = await RunPrService.instance.compute();
      if (!mounted) return;
      _best1kmSec = prs.best1kmSec;
      _longestDistanceM = prs.longestRun?.distanceM;
    } on Object {
      // 纪录读取失败只影响破纪录播报，不影响跑步。
    }
  }

  void _announceInterval(
    int unitIndex,
    int intervalM,
    int splitSeconds,
    int totalSeconds,
    int km,
    int? kmSplitSeconds,
  ) {
    if (!mounted || _ending) return;
    RunFeedbackDiagnostics.event('distance_milestone', 'reached', {
      'voiceEnabled': Prefs.instance.voiceEnabled,
      'explicitHaptic': false,
    });
    final en = LocaleController.instance.isEnglish;
    final result = kmAnnouncementText(
      english: en,
      sayDistance: Prefs.instance.voiceDistance,
      sayTime: Prefs.instance.voiceTime,
      sayPace: Prefs.instance.voicePace,
      unitIndex: unitIndex,
      intervalM: intervalM,
      splitSeconds: splitSeconds,
      totalSeconds: totalSeconds,
      km: km,
      kmSplitSeconds: kmSplitSeconds,
      best1kmSec: _best1kmSec,
      longestDistanceM: _longestDistanceM,
      currentDistanceM: _tracker.distanceM,
      longestAlreadyAnnounced: _longestAnnounced,
      halfMarathonAnnounced: _halfMarathonAnnounced,
      fullMarathonAnnounced: _fullMarathonAnnounced,
    );
    if (result.newBest1km && kmSplitSeconds != null) {
      _best1kmSec = kmSplitSeconds.toDouble();
    }
    if (result.newLongest) _longestAnnounced = true;
    if (result.newHalf) _halfMarathonAnnounced = true;
    if (result.newFull) {
      _halfMarathonAnnounced = true;
      _fullMarathonAnnounced = true;
    }
    _showRecordBanner(result, en);
    // 语音关闭时横幅仍显示，只有口播被跳过。
    if (!Prefs.instance.voiceEnabled) return;
    // 启用每 1 公里智能领跑时，整公里点由 _onCoachVoice 播报完整趋势分析与建议，
    // 这里仅追加破纪录/半全马里程碑祝贺，避免整公里重复报两遍距离与配速。
    if (_tracker.pacingGoal.isActive && km > 0) {
      final milestoneOnly = kmAnnouncementText(
        english: en,
        sayDistance: false,
        sayTime: false,
        sayPace: false,
        unitIndex: unitIndex,
        intervalM: intervalM,
        splitSeconds: splitSeconds,
        totalSeconds: totalSeconds,
        km: km,
        kmSplitSeconds: kmSplitSeconds,
        best1kmSec: result.newBest1km && kmSplitSeconds != null
            ? (kmSplitSeconds + 1).toDouble()
            : null,
        longestDistanceM: result.newLongest ? 1 : null,
        currentDistanceM: _tracker.distanceM,
        longestAlreadyAnnounced: !result.newLongest,
        halfMarathonAnnounced: !result.newHalf,
        fullMarathonAnnounced: !result.newFull,
      );
      if (milestoneOnly.text != null) {
        unawaited(TtsService.speak(milestoneOnly.text!));
      }
      return;
    }
    if (result.text != null) {
      unawaited(TtsService.speak(result.text!));
    }
  }

  void _onCoachVoice(CoachVoiceEvent event) {
    if (!mounted || _ending) return;
    RunFeedbackDiagnostics.event('live_pacing_coach', event.kind.name, {
      'voiceEnabled': Prefs.instance.voiceEnabled,
      if (event.kmIndex != null) 'km': event.kmIndex,
    });
    if (event.kind != CoachVoiceKind.kilometerReview) {
      unawaited(
        RunFeedbackDiagnostics.haptic(
          'coach_pace_alert',
          HapticFeedback.heavyImpact,
        ),
      );
    }
    if (!Prefs.instance.voiceEnabled) return;
    unawaited(TtsService.speak(event.text));
  }

  /// 破纪录/里程碑横幅（Keep 同款 trophy 反馈）：4 秒后自动消失。
  void _showRecordBanner(
    ({
      String? text,
      bool newBest1km,
      bool newLongest,
      bool newHalf,
      bool newFull,
    })
    result,
    bool en,
  ) {
    final String? banner;
    if (result.newFull) {
      banner = en ? 'Full marathon distance done!' : '完成全马距离！';
    } else if (result.newHalf) {
      banner = en ? 'Half marathon distance done!' : '完成半马距离！';
    } else if (result.newBest1km) {
      banner = en ? 'New fastest kilometer!' : '刷新一公里最快纪录！';
    } else if (result.newLongest) {
      banner = en ? 'New longest run!' : '刷新最长跑步距离纪录！';
    } else {
      banner = null;
    }
    if (banner == null) return;
    _recordBannerTimer?.cancel();
    _recordBannerTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _recordBanner = null);
    });
    setState(() => _recordBanner = banner);
  }

  /// GPS 丢失/恢复播报（Keep 同款能力）；30 秒内不重复，防信号抖动刷屏。
  /// 时钟取自 tracker（可注入），测试可控。
  void _onGpsStatus(bool lost) {
    if (!mounted || !Prefs.instance.voiceEnabled) return;
    final now = _tracker.currentTime();
    final last = _lastGpsVoiceAt;
    if (last != null && now.difference(last) < const Duration(seconds: 60)) {
      return;
    }
    _lastGpsVoiceAt = now;
    unawaited(
      TtsService.speak(
        lost
            ? (LocaleController.instance.isEnglish
                  ? 'GPS signal lost'
                  : 'GPS信号丢失')
            : (LocaleController.instance.isEnglish
                  ? 'GPS signal restored'
                  : 'GPS信号恢复'),
      ),
    );
  }

  void _onAutoPause(bool paused) {
    if (_manuallyResuming && !paused) return;
    // 短周期内的第二次翻转（判据抖动）静默处理：状态照常切换，
    // 只是震一遍+播一遍的打扰频率被限制在 45 秒至多一次。
    final now = DateTime.now();
    final lastNotify = _lastAutoPauseNotifyAt;
    if (lastNotify != null &&
        now.difference(lastNotify) < _autoPauseNotifyGap) {
      RunFeedbackDiagnostics.event(
        paused ? 'auto_pause' : 'auto_resume',
        'suppressed',
        {'reason': 'feedback_cooldown'},
      );
      return;
    }
    _lastAutoPauseNotifyAt = now;
    unawaited(
      RunFeedbackDiagnostics.haptic(
        paused ? 'auto_pause' : 'auto_resume',
        HapticFeedback.mediumImpact,
        fields: {'autoPauseEnabled': Prefs.instance.autoPauseEnabled},
      ),
    );
    if (!mounted || !Prefs.instance.voiceEnabled) return;
    // flush 立即播：暂停/恢复是即时状态变化，排队等上一条会让人以为没播。
    unawaited(
      TtsService.speak(
        paused ? '已自动暂停，继续跑动即可恢复'.tr : '已自动恢复，加油！'.tr,
        flush: true,
      ),
    );
  }

  /// 手动暂停/继续与自动暂停一样播报语音，并申请音频焦点压低其他应用音量。
  void _togglePause(RunTracker t) {
    final resuming = t.state == RunState.paused;
    if (t.state == RunState.idle || _ending) return;
    unawaited(
      RunFeedbackDiagnostics.haptic(
        resuming ? 'manual_resume' : 'manual_pause',
        HapticFeedback.mediumImpact,
      ),
    );
    if (resuming) {
      _manuallyResuming = true;
      unawaited(t.resume().whenComplete(() => _manuallyResuming = false));
    } else {
      t.pause();
    }
    if (!mounted || !Prefs.instance.voiceEnabled) return;
    // flush 立即播（同上）。
    unawaited(
      TtsService.speak(resuming ? '继续跑步，加油！'.tr : '已暂停'.tr, flush: true),
    );
  }

  void _feedPaceTarget() {
    final evaluator = _paceEvaluator;
    if (evaluator == null || !mounted) return;
    // 未配置目标配速不报快慢：运行中目标被关闭时立即停报并撤横幅。
    if (Prefs.instance.paceTargetSecPerKm <= 0) {
      _paceTimer?.cancel();
      _paceTimer = null;
      _paceEvaluator = null;
      if (_paceDeviation != null) {
        setState(() => _paceDeviation = null);
      }
      return;
    }
    final tracker = _tracker;
    if (tracker.state != RunState.running) return;
    final pace = tracker.currentPace;
    final alert = evaluator.feed(pace, 1);
    if (alert != null) {
      unawaited(
        RunFeedbackDiagnostics.haptic(
          'pace_target',
          HapticFeedback.heavyImpact,
          fields: {'targetPaceEnabled': Prefs.instance.paceTargetSecPerKm > 0},
        ),
      );
      if (Prefs.instance.voiceEnabled) {
        unawaited(
          TtsService.speak(
            paceAlertText(
              deviation: alert,
              paceSecPerKm: pace,
              targetSecPerKm: Prefs.instance.paceTargetSecPerKm,
              english: LocaleController.instance.isEnglish,
            ),
          ),
        );
      }
    }
    if (evaluator.deviation != _paceDeviation) {
      setState(() => _paceDeviation = evaluator.deviation);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.watch<RunTracker>();
    return PopScope(
      canPop: !_finishing && t.state == RunState.idle,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                excluding: _finishing,
                child: AbsorbPointer(
                  absorbing: _finishing,
                  child: Backdrop(
                    child: SafeArea(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final compact =
                              constraints.maxHeight < 510 ||
                              MediaQuery.textScalerOf(context).scale(1) > 1.45;
                          final readout = RunReadout.live(
                            km: t.km,
                            elapsed: t.elapsed,
                            pace: t.currentPace,
                            calories: t.calories,
                            goalKm: t.pacingGoal.isActive
                                ? t.pacingGoal.targetKm
                                : null,
                          );
                          if (_locked) {
                            return _lockedReadings(c, t, readout);
                          }
                          final status = Column(
                            children: [
                              const SizedBox(height: 8),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                child: OverflowBar(
                                  alignment: MainAxisAlignment.spaceBetween,
                                  overflowAlignment: OverflowBarAlignment.start,
                                  spacing: 8,
                                  overflowSpacing: 4,
                                  children: [
                                    AppTitle('跑步中'.tr, size: 22),
                                    _gpsChip(c, t),
                                  ],
                                ),
                              ),
                              if (t.autoPaused)
                                _banner(
                                  c,
                                  Icons.pause_circle_outline,
                                  '已自动暂停 · 跑动后会自动继续'.tr,
                                  c.textSecondary,
                                ),
                              AnimatedSwitcher(
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                                transitionBuilder: (child, anim) =>
                                    SlideTransition(
                                      position:
                                          Tween<Offset>(
                                            begin: const Offset(0, -0.12),
                                            end: Offset.zero,
                                          ).animate(
                                            CurvedAnimation(
                                              parent: anim,
                                              curve: Curves.easeOutCubic,
                                            ),
                                          ),
                                      child: FadeTransition(
                                        opacity: anim,
                                        child: child,
                                      ),
                                    ),
                                child: _recordBanner == null
                                    ? const SizedBox.shrink()
                                    : Container(
                                        key: ValueKey(_recordBanner),
                                        margin: const EdgeInsets.fromLTRB(
                                          16,
                                          8,
                                          16,
                                          0,
                                        ),
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 9,
                                        ),
                                        decoration: BoxDecoration(
                                          color: c.chipBg,
                                          borderRadius: BorderRadius.circular(
                                            c.chipRadius,
                                          ),
                                          border: Border.all(color: c.accent),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.emoji_events_rounded,
                                              size: 15,
                                              color: c.actionForeground,
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                _recordBanner!,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: c.textPrimary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                              ),
                              if (t.pacingGoal.isActive &&
                                  t.coachSnapshot != null)
                                _smartPacerCard(c, t, t.coachSnapshot!, compact)
                              else if (_paceDeviation != null &&
                                  t.state == RunState.running)
                                _paceDiffBanner(c, t),
                              if (t.backgroundError || t.storageError)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    t.storageError
                                        ? '草稿保存失败，请检查存储并及时保存记录'.tr
                                        : '后台定位启动失败，请保持应用在前台记录'.tr,
                                    style: TextStyle(
                                      color: c.danger,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          );
                          return Column(
                            children: [
                              Expanded(
                                child: CustomScrollView(
                                  slivers: [
                                    SliverToBoxAdapter(child: status),
                                    SliverLayoutBuilder(
                                      builder: (context, area) {
                                        // 短内容垂直居中，出现配速建议、横屏或大字号时只滚动读数区。
                                        final available =
                                            area.viewportMainAxisExtent -
                                            area.precedingScrollExtent;
                                        return SliverToBoxAdapter(
                                          child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                              minHeight: available > 0
                                                  ? available
                                                  : 0,
                                            ),
                                            child: Center(
                                              child: Padding(
                                                padding: const EdgeInsets.all(
                                                  20,
                                                ),
                                                child: RunOverview(
                                                  readout: readout,
                                                  points: t.points,
                                                  compact:
                                                      compact ||
                                                      available < 490,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: _controls(c, t),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_finishing) const RunFinishOverlay(),
          ],
        ),
      ),
    );
  }

  /// 智能领跑实时状态卡：进度 + 预计完赛/时间盈亏 + 一句话调整建议 + 最近 5 公里速度变化柱图。
  Widget _smartPacerCard(
    AppPalette c,
    RunTracker t,
    LivePacingSnapshot snap,
    bool compact,
  ) {
    final phaseName = switch (snap.phaseKey) {
      'warmup' => '蓄力段'.tr,
      'cruise' => '巡航段'.tr,
      'kick' => '提速段'.tr,
      'zone' => '区间跑'.tr,
      _ => '匀速段'.tr,
    };
    final kmGoal =
        (snap.goal.targetKm - snap.goal.targetKm.roundToDouble()).abs() < 0.05
        ? snap.goal.targetKm.round().toString()
        : snap.goal.targetKm.toStringAsFixed(1);

    String bankLabel = '';
    Color bankColor = c.actionForeground;
    final bank = snap.timeBankSec;
    if (bank != null) {
      final sec = bank.round();
      bankLabel = '准点'.tr;
      if (sec >= 10) {
        bankLabel = '快{0}秒'.trArgs([sec]);
        bankColor = snap.liveDeviation == PaceDeviation.tooFast
            ? c.danger
            : c.actionForeground;
      } else if (sec <= -10) {
        bankLabel = '慢{0}秒'.trArgs([-sec]);
        bankColor = c.danger;
      }
    }
    final etaText = snap.projectedFinishSec != null
        ? '${'预计完赛'.tr} ${LivePacingCoach.formatClock(snap.projectedFinishSec!)}'
        : '${'目标'.tr} ${LivePacingCoach.formatClock(snap.goal.targetDurationSec)}';

    final recentSplits = snap.splits.length > 5
        ? snap.splits.sublist(snap.splits.length - 5)
        : snap.splits;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        key: const ValueKey('running-smart-pacer-card'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: c.chipBg,
          borderRadius: BorderRadius.circular(c.chipRadius),
          border: Border.all(color: c.stroke),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  '${'目标'.tr} $kmGoal km · $phaseName',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: etaText,
                        style: TextStyle(fontSize: 12, color: c.textSecondary),
                      ),
                      TextSpan(
                        text: bankLabel.isEmpty ? '' : '  $bankLabel',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: bankColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            GradientProgress(
              value: snap.progress,
              height: 5,
              trackColor: c.track,
              fillColor: c.accent,
            ),
            const SizedBox(height: 6),
            Text(
              snap.adviceText,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: snap.liveDeviation != null ? c.danger : c.textPrimary,
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                key: const ValueKey('running-pacing-milestones'),
                onPressed: () => _showPacingMilestones(t),
                icon: const Icon(Icons.table_chart_outlined, size: 16),
                label: Text('配速预测完赛表'.tr),
              ),
            ),
            if (!compact && recentSplits.isNotEmpty) ...[
              const SizedBox(height: 8),
              _splitTrendBars(c, recentSplits),
            ],
          ],
        ),
      ),
    );
  }

  void _showPacingMilestones(RunTracker tracker) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: tracker,
          builder: (context, _) {
            final milestones =
                tracker.coachSnapshot?.milestones ?? const <PacingMilestone>[];
            final theme = Theme.of(context);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('配速预测完赛表'.tr, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('累计跑步时间，不含暂停；并非赛事净计时。'.tr),
                  const SizedBox(height: 12),
                  for (final row in milestones)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text(
                            '${row.isFinish ? "${'终点'.tr} · " : ""}${row.distanceKm.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '')} km',
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            row.cumulativeSeconds == null
                                ? '已到达（无分段计时）'.tr
                                : '${switch (row.status) {
                                    PacingMilestoneStatus.planned => '计划'.tr,
                                    PacingMilestoneStatus.predicted => '预计'.tr,
                                    PacingMilestoneStatus.reached => '实测'.tr,
                                  }} · ${LivePacingCoach.formatClock(row.cumulativeSeconds!)}',
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// 最近 5 公里分段速度变化微缩柱图：柱越高代表配速越快，一眼看出提速/掉速走势。
  Widget _splitTrendBars(AppPalette c, List<KmSplitStat> splits) {
    var slowest = 1;
    var fastest = 99999;
    for (final s in splits) {
      if (s.splitSeconds > slowest) slowest = s.splitSeconds;
      if (s.splitSeconds < fastest) fastest = s.splitSeconds;
    }
    final span = (slowest - fastest).clamp(20, 300);
    return Row(
      children: [
        for (var i = 0; i < splits.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Builder(
              builder: (_) {
                final s = splits[i];
                // 秒数越小速度越快 → 柱越高（12..26 px）。
                final speedRatio = ((slowest - s.splitSeconds) / span).clamp(
                  0.0,
                  1.0,
                );
                final barH = 11.0 + speedRatio * 13.0;
                final barColor = switch (s.status) {
                  SplitPaceStatus.onTarget => c.accent,
                  SplitPaceStatus.tooFast => c.ringB,
                  SplitPaceStatus.tooSlow => c.danger,
                };
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 24,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          height: barH,
                          decoration: BoxDecoration(
                            color: barColor,
                            borderRadius: BorderRadius.circular(c.barRadius),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'K${s.kmIndex} ${formatPaceInput(s.splitSeconds.toDouble())}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: c.textSecondary),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  /// 目标配速偏差横幅（Keep 同款"米数化"交互）：把配速差换算成
  /// 领先/落后目标的米数，大字号直读；配速数值作为次级信息。
  Widget _paceDiffBanner(AppPalette c, RunTracker t) {
    final slow = _paceDeviation == PaceDeviation.tooSlow;
    final color = slow ? c.danger : c.actionForeground;
    final en = LocaleController.instance.isEnglish;
    final diff = paceTargetDiffMeters(
      targetSecPerKm: Prefs.instance.paceTargetSecPerKm,
      elapsedSeconds: t.elapsed.inSeconds.toDouble(),
      distanceM: t.distanceM,
    );
    final String main;
    if (diff == null) {
      main = slow ? '慢于目标'.tr : '快于目标'.tr;
    } else {
      final ahead = diff >= 0;
      final meters = diff.abs().round();
      main = en
          ? '${ahead ? 'ahead' : 'behind'} $meters m'
          : '${ahead ? '快' : '慢'}$meters米';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: c.chipBg,
          borderRadius: BorderRadius.circular(c.chipRadius),
          border: Border.all(color: c.stroke),
        ),
        child: Row(
          children: [
            Icon(
              slow ? Icons.south_east_rounded : Icons.north_east_rounded,
              size: 14,
              color: color,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: main,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    TextSpan(
                      text: '  ·  ${'配速'.tr} ${formatPace(t.currentPace)}',
                      style: TextStyle(fontSize: 12, color: c.textSecondary),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _banner(AppPalette c, IconData icon, String text, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: c.chipBg,
          borderRadius: BorderRadius.circular(c.chipRadius),
          border: Border.all(color: c.stroke),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                style: TextStyle(fontSize: 12, color: c.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gpsChip(AppPalette c, RunTracker t) {
    final (icon, label) = switch (t.state) {
      RunState.paused when t.autoPaused => (
        Icons.pause_circle_outline,
        '已自动暂停'.tr,
      ),
      RunState.paused => (Icons.pause_circle_outline, '已暂停'.tr),
      _ when t.gpsError => (Icons.satellite_alt, 'GPS 不可用'.tr),
      _ when t.poorAccuracy => (Icons.gps_not_fixed, '精度不足，请开启精确定位'.tr),
      _ when !t.hasFix => (Icons.satellite_alt, '搜索 GPS…'.tr),
      _ => (Icons.satellite_alt, 'GPS 记录中'.tr),
    };
    final color = t.gpsError ? c.danger : c.actionForeground;
    // 搜索中：卫星图标呼吸脉冲，降低等待焦虑（Keep 同款交互）。
    final searching =
        t.state != RunState.paused &&
        !t.gpsError &&
        !t.poorAccuracy &&
        !t.hasFix &&
        !MediaQuery.disableAnimationsOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: c.chipBg,
        borderRadius: BorderRadius.circular(c.chipRadius),
        border: Border.all(color: c.stroke),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (searching)
            PulsingIcon(icon, size: 12, color: color)
          else
            Icon(icon, size: 12, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(fontSize: 11, color: c.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _controls(AppPalette c, RunTracker t) {
    final paused = t.state == RunState.paused;
    // 暂停前是墨色圆钮；暂停后改用强调色。强调色在纸面上不够清楚的主题
    // （编辑风）始终用强调色实心，与它的其余按钮一致。
    final accentFill = paused || !c.accentOnPaper;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _roundButton(
          c,
          size: 54,
          color: c.cardLook == CardLook.hairline
              ? Colors.transparent
              : c.surface,
          border: c.cardLook == CardLook.hairline
              ? Border.all(color: c.stroke)
              : null,
          icon: Icons.lock_open_rounded,
          label: '锁定屏幕'.tr,
          iconColor: c.textSecondary,
          onTap: () {
            unawaited(
              RunFeedbackDiagnostics.haptic(
                'screen_lock',
                HapticFeedback.lightImpact,
              ),
            );
            setState(() => _locked = true);
          },
        ),
        const SizedBox(width: 28),
        _roundButton(
          c,
          size: 84,
          color: accentFill ? c.accent : c.textPrimary,
          icon: paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
          label: (paused ? '继续跑' : '暂停').tr,
          iconColor: accentFill ? c.onAccentSolid : c.bg,
          onTap: () => _togglePause(t),
        ),
        const SizedBox(width: 28),
        // 直角主题（起跑读数、训练手账）的结束钮是强调色实心；其余是浅红底 + 红描边。
        _roundButton(
          c,
          size: 54,
          color: c.sharp ? c.accent : c.dangerSoft,
          border: c.sharp ? null : Border.all(color: c.dangerStroke),
          icon: Icons.stop_rounded,
          label: '长按按钮结束并保存'.tr,
          iconColor: c.sharp ? c.onAccentSolid : c.danger,
          // 长按结束并自动保存（与应用内"长按解锁"同一手势习惯）；
          // 轻点只提示，防误触。
          onTap: () {
            showAppToast(context, '长按按钮结束并保存'.tr);
          },
          onLongPress: () => _endRun(t),
        ),
      ],
    );
  }

  Widget _roundButton(
    AppPalette c, {
    required double size,
    required Color color,
    required IconData icon,
    required String label,
    required Color iconColor,
    Border? border,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          width: size,
          height: size,
          // 直角主题用圆角方钮，其余用圆钮；投影随主题，没有投影的主题不画。
          decoration: BoxDecoration(
            color: color,
            shape: c.sharp ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: c.sharp ? BorderRadius.circular(c.radius) : null,
            border: border,
            boxShadow: isVisible(c.cardShadow)
                ? [
                    BoxShadow(
                      color: c.cardShadow,
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Icon(icon, size: size * 0.38, color: iconColor),
        ),
      ),
    );
  }

  // 锁定时不继承滚动偏移，避免配速提示或轨迹占满可见区域。GPS 和暂停状态常驻。
  Widget _lockedReadings(AppPalette c, RunTracker t, RunReadout readout) {
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: LayoutBuilder(
              builder: (context, box) => Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: box.maxWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _gpsChip(c, t),
                        const SizedBox(height: 20),
                        if (box.maxWidth > box.maxHeight && box.maxWidth >= 480)
                          readout.horizontal(context)
                        else
                          readout,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: _unlock(c),
        ),
      ],
    );
  }

  // 锁定时移除操作按钮。读数保持可见，长按仍是唯一的解锁手势。
  Widget _unlock(AppPalette c) => Semantics(
    button: true,
    label: '已锁定，防止误触'.tr,
    child: GestureDetector(
      onLongPress: () {
        unawaited(
          RunFeedbackDiagnostics.haptic(
            'screen_unlock',
            HapticFeedback.lightImpact,
          ),
        );
        setState(() => _locked = false);
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
        decoration: BoxDecoration(
          color: c.buttonFill,
          borderRadius: BorderRadius.circular(c.startRadius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_rounded, size: 22, color: c.onButtonFill),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                '长按解锁'.tr,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: c.onButtonFill,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// 长按结束：先浮现结束动画，同时停止记录并直接保存（不再二次确认），
  /// 动画完整播一遍后再进总结页，进入时已是已保存态。
  Future<void> _endRun(RunTracker t) async {
    if (_ending) return;
    _ending = true;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (Prefs.instance.voiceEnabled) unawaited(TtsService.stop());
    try {
      unawaited(
        RunFeedbackDiagnostics.haptic(
          'manual_end',
          HapticFeedback.mediumImpact,
        ),
      );
      // 长按是刻意手势，动画立即给"已结束"的确定性反馈，不等异步停止完成。
      setState(() => _finishing = true);
      final animStart = DateTime.now();
      final record = await t.stop();
      if (!mounted) return;
      if (record == null) {
        // 轨迹太短，视为放弃
        setState(() => _finishing = false);
        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
        return;
      }
      // 结束即保存：失败时退回总结页手动保存，不丢数据。
      var saved = false;
      try {
        await RunStorage.save(record, t.points);
        saved = true;
      } on Object {
        if (mounted) {
          showAppToast(context, '自动保存失败，请在下一页手动保存'.tr);
        }
      }
      // 保存再快也让动画完整播一遍，避免对勾没落笔就切页。
      final minShow = reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 1600);
      final shown = DateTime.now().difference(animStart);
      if (shown < minShow) await Future<void>.delayed(minShow - shown);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) =>
              SummaryPage.fromTracker(record, t.points, alreadySaved: saved),
        ),
      );
    } catch (_) {
      if (mounted) {
        // 回滚动画让用户可以重试长按。
        setState(() => _finishing = false);
        showAppToast(context, '结束记录失败，请重试'.tr);
      }
    } finally {
      _ending = false;
    }
  }
}
