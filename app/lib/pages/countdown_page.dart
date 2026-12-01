import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/tts_service.dart';
import '../services/run_feedback_diagnostics.dart';

/// 运动开始前全屏倒计时：3 -> 2 -> 1 -> GO。
/// 开启语音播报时逐字口播数字；跑步真正开始后由记录页播报开始。
class CountdownPage extends StatefulWidget {
  final VoidCallback onComplete;

  const CountdownPage({super.key, required this.onComplete});

  @override
  State<CountdownPage> createState() => _CountdownPageState();
}

class _CountdownPageState extends State<CountdownPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _totalSeconds = 3;
  late final AnimationController _controller;
  late final Animation<double> _progress;
  int _current = _totalSeconds;
  int _spokenNumber = -1;
  bool _completed = false;
  bool _foreground = true;
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: _totalSeconds),
      // This duration is the race clock, even when decorative motion is off.
      animationBehavior: AnimationBehavior.preserve,
    );
    _progress = Tween<double>(begin: 1.0, end: 0.0).animate(_controller);

    _controller.addListener(() {
      final elapsedMs = (_controller.value * _totalSeconds * 1000).round();
      if (elapsedMs >= _totalSeconds * 1000) {
        _complete();
        return;
      }
      final remaining = (_totalSeconds - elapsedMs ~/ 1000).clamp(
        1,
        _totalSeconds,
      );
      if (remaining != _current) {
        unawaited(
          RunFeedbackDiagnostics.haptic(
            'countdown_tick',
            HapticFeedback.mediumImpact,
          ),
        );
        setState(() => _current = remaining);
      }
      _speakNumber(_current);
    });

    // TTS 初始化与倒计时并行；就绪后补播当前数字（通常来得及播 3）。
    if (Prefs.instance.voiceEnabled) {
      unawaited(
        TtsService.ensureInitialized().then((_) => _speakNumber(_current)),
      );
    }

    if (_foreground) _controller.forward();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground || _completed || _cancelled) return;
    _foreground = foreground;
    if (foreground) {
      _speakNumber(_current);
      _controller.forward();
    } else {
      _controller.stop();
      _spokenNumber = -1;
      if (Prefs.instance.voiceEnabled) unawaited(TtsService.stop());
    }
  }

  void _complete() {
    if (_cancelled ||
        !_foreground ||
        _completed ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    _completed = true;
    unawaited(
      RunFeedbackDiagnostics.haptic(
        'countdown_complete',
        HapticFeedback.heavyImpact,
      ),
    );
    widget.onComplete();
  }

  void _cancel() {
    if (_cancelled || _completed) return;
    _cancelled = true;
    _controller.stop();
    if (Prefs.instance.voiceEnabled) unawaited(TtsService.stop());
  }

  /// 逐字播报数字；同一数字只播一次，打断式覆盖上一条。
  void _speakNumber(int number) {
    if (!mounted || _completed || _cancelled || !_foreground) return;
    if (_spokenNumber == number) return;
    if (!Prefs.instance.voiceEnabled || !TtsService.isReady) return;
    _spokenNumber = number;
    unawaited(TtsService.speak('$number', flush: true));
  }

  Widget _countText(AppPalette c) {
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      transitionBuilder: (child, anim) => ScaleTransition(
        scale: Tween<double>(begin: 0.92, end: 1.0).animate(anim),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: Text(
        '$_current',
        key: ValueKey<int>(_current),
        // 倒计时数字用主题的展示数字；保持墨色，由环形进度承担强调。
        style: displayNumberStyle(c, size: 116, color: c.textPrimary),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Widget ring(double progress) => CircularProgressIndicator(
      value: progress,
      strokeWidth: 10,
      backgroundColor: c.track,
      color: c.actionForeground,
    );
    return PopScope(
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (didPop) _cancel();
      },
      child: Scaffold(
        backgroundColor: scaleAlpha(c.bg, 0.94),
        body: SafeArea(
          child: Stack(
            children: [
              if (Navigator.canPop(context))
                Align(
                  alignment: Alignment.topLeft,
                  child: IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: '取消'.tr,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ),
              Center(
                child: Semantics(
                  label: '开跑倒计时'.tr,
                  value: '$_current',
                  excludeSemantics: true,
                  child: SizedBox.square(
                    dimension: 220,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (reduceMotion)
                          ring(_current / _totalSeconds)
                        else
                          AnimatedBuilder(
                            animation: _progress,
                            builder: (context, _) => ring(_progress.value),
                          ),
                        Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _countText(c),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
