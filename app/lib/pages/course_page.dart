import 'dart:async';
import 'dart:math' show pi;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show AssetManifest, HapticFeedback, rootBundle;

import '../core/i18n.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../core/theme_controller.dart';
import '../services/courses.dart';
import '../services/tts_service.dart';
import '../services/run_feedback_diagnostics.dart';
import '../widgets/common.dart';
import '../widgets/course_cue.dart';
import '../widgets/exercise_video.dart';
import '../widgets/muscle_diagram.dart';
import '../widgets/rhythm_tick.dart';
import '../widgets/run_instruments.dart';

/// 协助课程播放页：按步骤自动推进的引导训练（跑前热身 / 跑后拉伸）。
/// 每步开始口播动作名称（尊重语音开关），完成页返回 true；
/// 中途退出返回 false/null，由调用方决定后续流程。
class CoursePage extends StatefulWidget {
  const CoursePage({
    super.key,
    required this.course,
    required this.finishedTitle,
  });

  final AssistCourse course;
  final String finishedTitle;

  static Route<bool> route(AssistCourse course, String finishedTitle) =>
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) =>
            CoursePage(course: course, finishedTitle: finishedTitle),
      );

  @override
  State<CoursePage> createState() => _CoursePageState();
}

class _CoursePageState extends State<CoursePage> with WidgetsBindingObserver {
  int _index = 0;
  int _remaining = 0;
  bool _paused = false;
  bool _finished = false;
  Timer? _ticker;
  bool _spokenCurrentStep = false;
  bool _confirmingQuit = false;
  bool _left = false;
  int _mediaRequest = 0;
  int _lifecycleEpoch = 0;
  late final Future<Set<String>> _assets = AssetManifest.loadFromAssetBundle(
    rootBundle,
  ).then((manifest) => manifest.listAssets().toSet());

  /// 每秒节拍音（assets/audio/rhythm_tick.wav），失败时静默降级。
  final RhythmTick _rhythmTick = RhythmTick();

  /// 当前步骤是否有演示媒体：视频/图片用全屏演示 + 下方信息条，
  /// 无媒体时用动作图标占位。
  bool _hasVideo = false;
  bool _hasImage = false;

  AssistCourse get _course => widget.course;

  CourseStep get _step => _course.steps[_index];
  bool get _showStretchPoster => identical(_course, stretchCourse);

  int get _elapsedSeconds =>
      _course.steps.take(_index).fold(0, (sum, s) => sum + s.seconds) +
      (_step.seconds - _remaining);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _remaining = _step.seconds;
    _startTicker();
    _probeImage();
    if (Prefs.instance.voiceEnabled) {
      unawaited(TtsService.ensureInitialized());
      // 课程开场白 + 第一节引导（Keep 式全程语音）；TTS 未就绪时由
      // speak 内部等待，队列顺序保留。
      _speak(
        LocaleController.instance.isEnglish
            ? 'Welcome to ${_course.title.tr}. ${_course.steps.length} moves, about ${_course.total.inMinutes} minutes.'
            : '欢迎来到${_course.title}，共${_course.steps.length}个动作，约${_course.total.inMinutes}分钟',
      );
      _speakStep();
    }
  }

  @override
  void dispose() {
    _leave();
    _mediaRequest++;
    unawaited(_rhythmTick.dispose());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _leave() {
    if (_left) return;
    _left = true;
    _ticker?.cancel();
    _rhythmTick.silence();
    if (Prefs.instance.voiceEnabled) unawaited(TtsService.stop());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _lifecycleEpoch++;
      if (!_finished && !_paused) _setPaused(true, announce: false);
    }
  }

  void _setPaused(bool paused, {bool announce = true}) {
    setState(() => _paused = paused);
    if (paused) {
      _rhythmTick.silence();
      _spokenCurrentStep = false;
      _ticker?.cancel();
      if (Prefs.instance.voiceEnabled) unawaited(TtsService.stop());
      if (announce) _speak('已暂停'.tr);
    } else {
      _startTicker();
      if (announce) _speak('继续课程'.tr);
      _speakStep(resuming: true);
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    if (_paused || _finished) return;
    var lastTick = 0;
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      final elapsed = timer.tick - lastTick;
      lastTick = timer.tick;
      _tick(elapsed);
    });
  }

  void _tick(int elapsed) {
    if (_paused || _finished) return;
    // 每秒节拍：轻点击声 + 轻微触感，与倒计时圆环同步——课程进行的
    // 每一秒都有可感知的节奏（Keep 式全程节拍），不依赖语音开关。
    // 节拍触感不走 RunFeedbackDiagnostics：每秒落盘会挤掉有用的诊断日志。
    unawaited(_rhythmTick.beat());
    unawaited(HapticFeedback.selectionClick().catchError((Object _) {}));
    if (_remaining > elapsed) {
      setState(() => _remaining -= elapsed);
      // 整点播报：换边 / 时间过半 / 倒计时（决策在纯函数里，便于测试）。
      final announcement = courseAnnouncement(
        remaining: _remaining,
        seconds: _step.seconds,
        twoSided: _step.twoSided,
      );
      if (announcement != null) _speak(announcement.tr);
      return;
    }
    // 本节结束：震动反馈并推进到下一节（或收尾）。
    unawaited(
      RunFeedbackDiagnostics.haptic(
        'course_step_complete',
        HapticFeedback.mediumImpact,
      ),
    );
    var overdue = elapsed - _remaining;
    var next = _index + 1;
    while (next < _course.steps.length &&
        overdue >= _course.steps[next].seconds) {
      overdue -= _course.steps[next++].seconds;
    }
    if (next == _course.steps.length) {
      _finish();
    } else {
      _goTo(next, elapsed: overdue, restartTimer: false);
    }
  }

  void _goTo(int index, {int elapsed = 0, bool restartTimer = true}) {
    if (_finished || index < 0 || index >= _course.steps.length) return;
    if (Prefs.instance.voiceEnabled) unawaited(TtsService.stop());
    setState(() {
      _index = index;
      _remaining = _course.steps[index].seconds - elapsed;
      _spokenCurrentStep = false;
      _hasVideo = false;
      _hasImage = false;
    });
    _probeImage();
    if (restartTimer) _startTicker();
    _speakStep();
  }

  void _finish() {
    if (_finished) return;
    _ticker?.cancel();
    _rhythmTick.silence();
    _mediaRequest++;
    if (Prefs.instance.voiceEnabled) unawaited(TtsService.stop());
    unawaited(
      RunFeedbackDiagnostics.haptic(
        'course_complete',
        HapticFeedback.heavyImpact,
      ),
    );
    setState(() => _finished = true);
    _speakFinish();
  }

  /// 探测当前步骤的演示媒体（视频优先，其次图片；决定全屏/回退布局）。
  Future<void> _probeImage() async {
    final request = ++_mediaRequest;
    final anim = _course.steps[_index].anim;
    if (anim == null) return;
    var video = false;
    var image = false;
    try {
      final assets = await _assets;
      video = assets.contains(anim.videoAsset);
      image = assets.contains(anim.assetName);
    } on Object {
      // Without a manifest, keep the text guidance available.
    }
    if (mounted && !_finished && request == _mediaRequest) {
      setState(() {
        _hasVideo = video;
        _hasImage = image;
      });
    }
  }

  /// 每节开始口播动作名 + 动作要点；第一节带"第一个动作"引导，
  /// 之后带"下一个动作"预告（排队接续，不打断上一条）。
  void _speakStep({bool resuming = false}) {
    if (_spokenCurrentStep || !mounted || _paused) return;
    _spokenCurrentStep = true;
    if (!Prefs.instance.voiceEnabled) return;
    final parts = [
      if (!resuming) (_index == 0 ? '第一个动作' : '下一个动作').tr,
      _step.name.tr,
      _step.tip.tr,
    ];
    _speak(parts.join(LocaleController.instance.isEnglish ? '. ' : '，'));
  }

  /// 语音播报统一入口（尊重语音开关）。
  void _speak(String text) {
    if (!Prefs.instance.voiceEnabled) return;
    unawaited(TtsService.speak(text));
  }

  void _speakFinish() {
    if (!Prefs.instance.voiceEnabled) return;
    unawaited(TtsService.speak(widget.finishedTitle.tr));
  }

  Future<void> _confirmQuit() async {
    if (_finished) {
      Navigator.of(context).pop(false);
      return;
    }
    if (_confirmingQuit) return;
    _confirmingQuit = true;
    final wasPaused = _paused;
    final lifecycleEpoch = _lifecycleEpoch;
    _setPaused(true, announce: false);
    final quit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('结束课程？'.tr),
        content: Text('剩余动作将不再继续'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('继续课程'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('结束'.tr),
          ),
        ],
      ),
    );
    if (!mounted) return;
    _confirmingQuit = false;
    if (quit == true) {
      Navigator.of(context).pop(false);
    } else if (!wasPaused && lifecycleEpoch == _lifecycleEpoch) {
      _setPaused(false, announce: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PopScope(
      canPop: _finished,
      // Supported by the HarmonyOS Flutter 3.22 fork too.
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (didPop) {
          _leave();
        } else {
          unawaited(_confirmQuit());
        }
      },
      child: _finished
          ? _buildFinished(c)
          : c.usesCourseAtlas
          ? _courseAtlas(c)
          : _classic(c),
    );
  }

  Widget _classic(AppPalette c) {
    final clock = _CountdownRing(
      remaining: _remaining,
      seconds: _step.seconds,
      color: c.actionForeground,
      track: scaleAlpha(c.actionForeground, .15),
    );
    final elapsed = formatDuration(Duration(seconds: _elapsedSeconds));
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: '结束课程？'.tr,
          onPressed: _confirmQuit,
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(_course.title.tr, style: titleStyle(c, size: 19)),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final compact =
                box.maxHeight < 560 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3;
            final wide = box.maxWidth > 600 && box.maxWidth > box.maxHeight;
            final heading = Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    spacing: 12,
                    overflowSpacing: 4,
                    children: [
                      Text(
                        '动作 {0} / {1}'.trArgs([
                          _index + 1,
                          _course.steps.length,
                        ]),
                        style: appTextStyle(
                          c,
                          fontSize: 14,
                          color: c.textSecondary,
                        ),
                      ),
                      Text(
                        '$elapsed / ${formatDuration(_course.total)}',
                        style: numberStyle(
                          c,
                          size: 14,
                          color: c.actionForeground,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  GradientProgress(
                    value: _elapsedSeconds / _course.total.inSeconds,
                  ),
                ],
              ),
            );
            final cue = CourseCue(
              course: _course,
              index: _index,
              countdown: compact ? null : clock,
            );
            final bar = Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (compact) ...[clock, const SizedBox(width: 10)],
                      Flexible(child: _controls(c, compact: compact)),
                    ],
                  ),
                  if (_paused)
                    Text(
                      '已暂停'.tr,
                      style: TextStyle(fontSize: 12, color: c.textSecondary),
                    ),
                ],
              ),
            );
            if (wide) {
              return Row(
                children: [
                  Expanded(child: _mediaStage(c)),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(children: [heading, cue]),
                          ),
                        ),
                        bar,
                      ],
                    ),
                  ),
                ],
              );
            }
            return Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, room) => SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading,
                          const SizedBox(height: 10),
                          SizedBox(
                            height: (room.maxHeight * (compact ? .55 : .68))
                                .clamp(178.0, 560.0),
                            child: _mediaStage(c),
                          ),
                          cue,
                        ],
                      ),
                    ),
                  ),
                ),
                bar,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _courseAtlas(AppPalette c) {
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final compactEnglish =
        largeText &&
        MediaQuery.sizeOf(context).width < 410 &&
        LocaleController.instance.isEnglish;
    final title = Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(_course.title.tr, style: titleStyle(c, size: 20)),
          ),
          TextButton(onPressed: _confirmQuit, child: Text('结束'.tr)),
        ],
      ),
    );
    final guidance = CourseCue(course: _course, index: _index);
    final toolbar = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: _atlasControls(c),
    );
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            title,
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  if (box.maxWidth >= 580 && box.maxWidth > box.maxHeight) {
                    return Row(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(
                              left: 16,
                              bottom: 12,
                            ),
                            child: _atlasStage(c, compactLabels: largeText),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(
                                child: SingleChildScrollView(child: guidance),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                child: _atlasControls(c, landscape: true),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, content) => SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: SizedBox(
                                    height:
                                        (content.maxHeight *
                                                (largeText ? .54 : .76))
                                            .clamp(
                                              compactEnglish ? 260.0 : 150.0,
                                              640.0,
                                            )
                                            .clamp(0.0, content.maxHeight)
                                            .toDouble(),
                                    child: _atlasStage(
                                      c,
                                      compactLabels: compactEnglish,
                                    ),
                                  ),
                                ),
                                guidance,
                              ],
                            ),
                          ),
                        ),
                      ),
                      toolbar,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _atlasStage(AppPalette c, {bool compactLabels = false}) {
    final anim = _step.anim;
    final isWarmup = identical(_course, warmupCourse);
    final photo = anim != null && (isWarmup || _showStretchPoster || _hasImage)
        ? Image.asset(
            isWarmup ? anim.warmupPhoto : anim.assetName,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
            errorBuilder: (_, error, stack) => _mediaPlaceholder(c),
          )
        : _mediaPlaceholder(c);
    return Container(
      key: const Key('course-atlas-stage'),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(c.radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  Text(
                    '动作 {0} / {1}'.trArgs([_index + 1, _course.steps.length]),
                    key: const Key('course-atlas-position'),
                    style: TextStyle(
                      color: c.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_step.side != null) _sideBadge(c, compact: compactLabels),
                ],
              ),
            ),
          ),
          if (MediaQuery.textScalerOf(context).scale(1) <= 1.3 &&
              MediaQuery.sizeOf(context).height >= 580)
            CourseSequence(
              course: _course,
              index: _index,
              remaining: _remaining,
            ),
          Expanded(
            child: SizedBox.expand(
              child: anim != null && _hasVideo
                  ? ExerciseVideo(
                      anim: anim,
                      paused: _paused,
                      fallbackImage: photo,
                    )
                  : photo,
            ),
          ),
        ],
      ),
    );
  }

  Widget _atlasControls(AppPalette c, {bool landscape = false}) {
    final last = _index + 1 == _course.steps.length;
    final remaining = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          '$_remaining',
          key: const Key('course-remaining'),
          semanticsLabel: '剩余{0}秒'.trArgs([_remaining]),
          style: numberStyle(
            c,
            size: 42,
          ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        const SizedBox(width: 3),
        ExcludeSemantics(
          child: Text(
            '秒'.tr,
            style: TextStyle(color: c.textSecondary, fontSize: 14),
          ),
        ),
      ],
    );
    final previous = _atlasStepButton(
      label: '上一个动作'.tr,
      icon: const Icon(Icons.skip_previous_rounded),
      onPressed: _index == 0 ? null : () => _goTo(_index - 1),
    );
    final advance = _atlasStepButton(
      label: (last ? '完成' : '下一个动作').tr,
      icon: Icon(last ? Icons.check_rounded : Icons.skip_next_rounded),
      onPressed: () => last ? _finish() : _goTo(_index + 1),
    );
    final pause = FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: c.accent,
        foregroundColor: c.onAccentSolid,
        minimumSize: const Size(64, 48),
        padding: EdgeInsets.symmetric(horizontal: landscape ? 8 : 12),
      ),
      onPressed: () => _setPaused(!_paused),
      icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text((_paused ? '继续' : '暂停').tr),
      ),
    );
    if (landscape) {
      // 示范与提示分栏后，控制键和剩余秒数仍固定可见。
      return Row(
        children: [
          Expanded(
            flex: 4,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: remaining,
            ),
          ),
          previous,
          Flexible(flex: 7, child: pause),
          advance,
        ],
      );
    }
    final controls = Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [previous, pause, advance],
    );
    final dial =
        c.style == AppThemeStyle.stopwatch &&
        MediaQuery.sizeOf(context).width >= 350 &&
        MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          if (dial)
            ElapsedDial(
              elapsedSeconds: _remaining,
              ink: c.actionForeground,
              size: 89,
              child: remaining,
            )
          else
            remaining,
          controls,
        ],
      ),
    );
  }

  Widget _atlasStepButton({
    required String label,
    required Icon icon,
    required VoidCallback? onPressed,
  }) => Semantics(
    button: true,
    enabled: onPressed != null,
    label: label,
    onTap: onPressed,
    excludeSemantics: true,
    child: IconButton(tooltip: label, icon: icon, onPressed: onPressed),
  );

  /// 动作画面完整呈现，名称、要点和倒计时在媒体下方。
  /// 单侧动作在左上角常驻侧别角标，视频/示意图/占位任一状态都能看到练哪一侧。
  Widget _mediaStage(AppPalette c) => Stack(
    fit: StackFit.expand,
    children: [
      _hasVideo && _step.anim != null
          ? ExerciseVideo(
              anim: _step.anim!,
              paused: _paused,
              fallbackImage: _fallbackImage(c),
              loading: _mediaLoading(c),
            )
          : _hasImage || _showStretchPoster
          ? _fallbackImage(c)
          : _mediaPlaceholder(c),
      if (_step.side != null)
        Positioned(top: 10, left: 12, child: _sideBadge(c)),
    ],
  );

  /// 跑后拉伸首帧就绪前在实拍预览上显示加载状态。
  Widget _mediaLoading(AppPalette c) => Container(
    key: const Key('course-media-loading'),
    color: _showStretchPoster ? null : c.surface,
    alignment: _showStretchPoster ? Alignment.bottomRight : Alignment.center,
    padding: _showStretchPoster ? const EdgeInsets.all(12) : null,
    child: SizedBox(
      width: 28,
      height: 28,
      child: CircularProgressIndicator(strokeWidth: 2.5, color: c.accent),
    ),
  );

  Widget _sideBadge(AppPalette c, {bool compact = false}) => Container(
    key: const Key('course-side'),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: c.accent,
      borderRadius: BorderRadius.circular(c.chipRadius),
    ),
    child: Text(
      (compact
              ? (_step.side == CourseSide.left ? '左' : '右')
              : (_step.side == CourseSide.left ? '左侧动作' : '右侧动作'))
          .tr,
      semanticsLabel: (_step.side == CourseSide.left ? '左侧动作' : '右侧动作').tr,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: c.onAccentSolid,
      ),
    ),
  );

  /// 跑后拉伸使用全身实拍预览，其余课程使用动作示意图。
  Widget _fallbackImage(AppPalette c) => _step.anim == null
      ? _mediaPlaceholder(c)
      : Image.asset(
          _step.anim!.assetName,
          fit: _showStretchPoster ? BoxFit.contain : BoxFit.cover,
          errorBuilder: (_, e, st) => _mediaPlaceholder(c),
        );

  /// Original muscle diagram is a reference, not a substitute instructor clip.
  Widget _mediaPlaceholder(AppPalette c) => Container(
    key: const Key('course-text-guidance'),
    color: c.surface,
    alignment: Alignment.center,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_step.primaryMuscles.isNotEmpty)
            MuscleDiagram(
              primary: _step.primaryMuscles,
              secondary: _step.secondaryMuscles,
              height: 100,
            )
          else
            Icon(_step.icon, size: 64, color: c.textMuted),
          if (_step.primaryMuscles.isNotEmpty) _muscleLegend(c),
          const SizedBox(height: 8),
          Text(
            '肌群参考 · 非动作演示'.tr,
            style: TextStyle(fontSize: 12, color: c.textSecondary),
          ),
          const SizedBox(height: 8),
          Text(
            // 有演示视频的步骤走到这里只可能是加载/解码失败，不能说"没有视频"。
            (_step.anim == null ? '暂无匹配演示视频，请按文字指引练习' : '演示视频暂不可用，请按文字指引练习').tr,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: c.textSecondary),
          ),
          const SizedBox(height: 6),
          Text(
            '保持舒适，不弹震；疼痛或不熟悉动作时暂停'.tr,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.textSecondary),
          ),
        ],
      ),
    ),
  );

  /// 播放控制条（两种布局共用）。
  Widget _controls(AppPalette c, {bool compact = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Semantics(
          button: true,
          enabled: _index != 0,
          label: '上一个动作'.tr,
          child: CircleBtn(
            _index == 0 ? Icons.first_page : Icons.skip_previous,
            size: 48,
            onTap: _index == 0 ? null : () => _goTo(_index - 1),
          ),
        ),
        SizedBox(width: compact ? 6 : 26),
        Container(
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.accent),
          child: IconButton(
            iconSize: 34,
            tooltip: (_paused ? '继续课程' : '暂停').tr,
            color: c.onAccentSolid,
            onPressed: () {
              _setPaused(!_paused);
            },
            icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
          ),
        ),
        SizedBox(width: compact ? 6 : 26),
        Semantics(
          button: true,
          label: (_index + 1 == _course.steps.length ? '完成' : '下一个动作').tr,
          child: CircleBtn(
            Icons.skip_next,
            size: 48,
            onTap: () {
              if (_index + 1 < _course.steps.length) {
                _goTo(_index + 1);
              } else {
                _finish();
              }
            },
          ),
        ),
      ],
    );
  }

  /// 肌群图例：● 主发力 ● 辅助。
  Widget _muscleLegend(AppPalette c) {
    final secColor = Color.lerp(c.danger, c.surface, 0.2)!;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: c.danger, shape: BoxShape.circle),
        ),
        const SizedBox(width: 3),
        Text('主发力'.tr, style: TextStyle(fontSize: 12, color: c.textSecondary)),
        const SizedBox(width: 8),
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: secColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 3),
        Text('辅助'.tr, style: TextStyle(fontSize: 12, color: c.textSecondary)),
      ],
    );
  }

  Widget _buildFinished(AppPalette c) {
    return Scaffold(
      backgroundColor: c.bg,
      body: PageSafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scaleAlpha(c.accent, 0.14),
                  ),
                  child: Icon(
                    Icons.self_improvement,
                    size: 46,
                    color: c.actionForeground,
                  ),
                ),
                const SizedBox(height: 20),
                AppTitle(widget.finishedTitle.tr, size: 24),
                const SizedBox(height: 8),
                Text(
                  LocaleController.instance.isEnglish
                      ? '${_course.steps.length} moves · ${_course.total.inMinutes} min'
                      : '共${_course.steps.length}个动作 · 约${_course.total.inMinutes}分钟',
                  style: TextStyle(fontSize: 13, color: c.textSecondary),
                ),
                const SizedBox(height: 32),
                PrimaryButton(
                  label: '完成'.tr,
                  onTap: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 倒计时圆环：剩余秒数居中，环形进度按秒平滑递减（视觉节奏）。
/// TweenAnimationBuilder 以旧值为起点动画到新值，换步时自动重置。
class _CountdownRing extends StatelessWidget {
  const _CountdownRing({
    required this.remaining,
    required this.seconds,
    required this.color,
    required this.track,
  });

  final int remaining;
  final int seconds;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    const size = 68.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            key: const Key('course-countdown-ring'),
            tween: Tween(end: remaining / seconds),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            builder: (context, value, _) => CustomPaint(
              painter: _CountdownRingPainter(
                progress: value.clamp(0.0, 1.0),
                color: color,
                track: track,
              ),
              size: const Size.square(size),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(9),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$remaining',
                key: const Key('course-remaining'),
                semanticsLabel: LocaleController.instance.isEnglish
                    ? '$remaining seconds remaining'
                    : '剩余$remaining秒',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: color,
                  height: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountdownRingPainter extends CustomPainter {
  const _CountdownRingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 3;
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = track;
    canvas.drawCircle(center, radius, trackPaint);
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -pi / 2,
      2 * pi * progress,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(_CountdownRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}
