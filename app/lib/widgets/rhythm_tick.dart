import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

/// 课程每秒节拍音：assets/audio/rhythm_tick.wav 的轻点击声。
/// 复用单个 video_player 控制器（seek 到 0 再播放）逐秒重触发；
/// 初始化失败（平台插件缺失/音频资源无法解码）时静默禁用——
/// 触感与倒计时圆环节拍不受影响，课程节奏不会中断。
class RhythmTick {
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _initializing = false;
  bool _beating = false;
  int _generation = 0;

  @visibleForTesting
  bool get ready => _controller?.value.isInitialized ?? false;

  Future<void> _ensure() async {
    if (_failed || _controller != null || _initializing) return;
    _initializing = true;
    // mixWithOthers：与跑步音乐/语音播报混音（鸿蒙 SHARE_MODE、Android 不抢
    // 音频焦点），节拍声不会暂停或压低用户正在听的音乐。
    final controller = VideoPlayerController.asset(
      'assets/audio/rhythm_tick.wav',
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    try {
      await controller.initialize().timeout(const Duration(seconds: 4));
      await controller.setVolume(0.55);
      if (_failed) {
        unawaited(controller.dispose().catchError((Object _) {}));
      } else {
        _controller = controller;
      }
    } on Object {
      // 先标记失败再后台释放：创建阶段失败时 dispose() 会永久等待，
      // 不能让后续节拍一直卡在初始化中。
      _failed = true;
      unawaited(controller.dispose().catchError((Object _) {}));
    } finally {
      _initializing = false;
    }
  }

  /// 播放一次节拍。上一拍尚未结束时跳过本拍，避免重叠排队。
  Future<void> beat() async {
    if (_beating) return;
    final generation = _generation;
    _beating = true;
    try {
      await _ensure();
      final controller = _controller;
      if (generation != _generation ||
          controller == null ||
          !controller.value.isInitialized) {
        return;
      }
      await controller.seekTo(Duration.zero);
      if (generation == _generation) await controller.play();
    } on Object {
      // 单拍失败不致命；控制器保留，下一秒继续尝试。
    } finally {
      _beating = false;
    }
  }

  void silence() {
    _generation++;
    unawaited(_controller?.pause().catchError((Object _) {}));
  }

  Future<void> dispose() async {
    _generation++;
    final controller = _controller;
    _controller = null;
    _failed = true;
    await controller?.dispose().catchError((Object _) {});
  }
}
