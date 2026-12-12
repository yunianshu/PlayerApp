import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/diagnostics.dart';

/// 课程动作的演示媒体标识：决定加载 assets/videos/{动作}.mp4 真人视频，
/// 以及缺失时回退的 assets/exercises/{动作}.png 示意图。
enum ExerciseAnim {
  jogInPlace, // 原地慢跑：双腿交替小幅摆动
  ankleCircle, // 踝关节环绕：单脚画圈
  jumpingJack, // 开合跳：四肢开合
  lungeTwist, // 弓步转体
  highKnees, // 高抬腿：快速交替、膝盖抬高
  hamstringSwing, // 腿后侧动态拉伸：直腿前摆
  quadStretch, // 大腿前侧拉伸：单腿站立手拉脚
  hamstringStretch, // 大腿后侧拉伸：直腿体前屈
  calfStretch, // 小腿拉伸：弓步压腿
  gluteStretch, // 臀部拉伸：站姿脚踝搭膝
  hipFlexorStretch, // 髋屈肌拉伸：弓步下压
  itBandStretch, // 大腿外侧拉伸：前腿交叉俯身
  breathing, // 深呼吸：胸腔起伏
  bendLeftHamstringStretch, // 俯身左腿后侧拉伸：左脚在前体前屈
  bendRightHamstringStretch, // 俯身右腿后侧拉伸：右脚在前体前屈
  leftQuadStretch, // 左侧大腿前侧拉伸：站立手拉左脚踝
  rightQuadStretch, // 右侧大腿前侧拉伸：站立手拉右脚踝
  wallLeftGluteStretch, // 扶墙左侧臀部拉伸：左踝搭膝向后坐
  wallRightGluteStretch, // 扶墙右侧臀部拉伸：右踝搭膝向后坐
  upperBackStretch, // 上背部拉伸：双手前伸拱背
  lowerBackStretch, // 腰部拉伸：腰背轻柔伸展
  wallLeftCalfStretch, // 靠墙左小腿后侧拉伸：左腿在后弓步压
  wallRightCalfStretch, // 靠墙右小腿后侧拉伸：右腿在后弓步压
}

/// 枚举名转蛇形命名（highKnees → high_knees）。
String _snakeCase(Enum value) {
  final raw = value.toString().split('.').last;
  return raw.replaceAllMapped(
    RegExp('[A-Z]'),
    (m) => '_${m.group(0)!.toLowerCase()}',
  );
}

/// 视频资源路径扩展。
extension ExerciseAnimVideo on ExerciseAnim {
  String get videoAsset => 'assets/videos/${_snakeCase(this)}.mp4';
}

/// 动作对应的示意图资源路径（assets/exercises/ 下放入同名 png 即自动启用，
/// 作为视频缺失或加载失败时的回退画面）。
extension ExerciseAnimAsset on ExerciseAnim {
  String get assetName => 'assets/exercises/${_snakeCase(this)}.png';

  /// Stills preserve the framing of the corresponding warm-up video.
  String get warmupPhoto => 'assets/exercises/course_${_snakeCase(this)}.webp';
}

/// 动作真人演示视频（Keep 同款课程体验）：assets/videos/{动作}.mp4
/// 循环静音播放；初始化失败或超时（无文件/平台插件挂起/解码失败）回退到
/// 调用方传入的示意图，任何阶段都不留黑屏占位。
class ExerciseVideo extends StatefulWidget {
  const ExerciseVideo({
    super.key,
    required this.anim,
    required this.fallbackImage,
    this.loading,
    this.paused = false,
  });

  final ExerciseAnim anim;
  final bool paused;
  final Widget fallbackImage;

  /// 首帧确认前的加载画面；为空时加载期间直接显示 [fallbackImage]。
  /// 失败（无文件/解码失败/超时）后一律切到 [fallbackImage]。
  final Widget? loading;

  @override
  State<ExerciseVideo> createState() => _ExerciseVideoState();
}

class _ExerciseVideoState extends State<ExerciseVideo> {
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _configured = false;
  bool _frameConfirmed = false;
  Timer? _firstFrameTimeout;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(covariant ExerciseVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.anim != widget.anim) {
      _release();
      _failed = false;
      _frameConfirmed = false;
      _init();
    } else if (oldWidget.paused != widget.paused) {
      unawaited(_syncPlayback());
    }
  }

  Future<void> _init() async {
    final controller = VideoPlayerController.asset(
      widget.anim.videoAsset,
      // CoursePage owns foreground/background transitions and requires explicit resume.
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: true,
        allowBackgroundPlayback: true,
      ),
    );
    _controller = controller;
    try {
      await controller.initialize().timeout(const Duration(seconds: 6));
      if (controller != _controller) return;
      await controller.setLooping(true);
      if (controller != _controller) return;
      await controller.setVolume(0);
      if (controller != _controller) return;
      _configured = true;
      controller.addListener(_onVideoChanged);
      await _syncPlayback();
    } on Object catch (error, stack) {
      _fail(controller, error, stack);
    }
  }

  Future<void> _syncPlayback() async {
    final controller = _controller;
    if (!_configured || controller == null) return;
    _firstFrameTimeout?.cancel();
    try {
      if (widget.paused) {
        await controller.pause();
      } else {
        if (!_frameConfirmed) {
          _firstFrameTimeout = Timer(const Duration(seconds: 8), () {
            _fail(
              controller,
              StateError('Video did not advance after play'),
              null,
            );
          });
        }
        await controller.play();
      }
    } on Object catch (error, stack) {
      _fail(controller, error, stack);
    }
  }

  void _onVideoChanged() {
    final controller = _controller;
    if (controller == null) return;
    final value = controller.value;
    if (value.hasError) {
      scheduleMicrotask(
        () => _fail(
          controller,
          StateError(value.errorDescription ?? 'Video playback failed'),
          null,
        ),
      );
    } else if (!_frameConfirmed &&
        value.position > const Duration(milliseconds: 100)) {
      _firstFrameTimeout?.cancel();
      setState(() => _frameConfirmed = true);
    }
  }

  void _fail(
    VideoPlayerController controller,
    Object error,
    StackTrace? stack,
  ) {
    if (!mounted || controller != _controller) return;
    _release();
    setState(() => _failed = true);
    unawaited(
      Diagnostics.logError(
        'ExerciseVideo (${widget.anim.name}, ${Platform.operatingSystem})',
        error,
        stack,
      ),
    );
  }

  void _release() {
    _firstFrameTimeout?.cancel();
    final controller = _controller;
    _controller = null;
    if (_configured) controller?.removeListener(_onVideoChanged);
    _configured = false;
    unawaited(controller?.dispose().catchError((Object _) {}));
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final videoReady =
        !_failed &&
        _frameConfirmed &&
        controller != null &&
        controller.value.isInitialized &&
        controller.value.size != Size.zero;
    final loading = widget.loading;
    final showLoading =
        loading != null && !widget.paused && !videoReady && !_failed;
    return Stack(
      fit: StackFit.expand,
      children: [
        // 示意图常驻底层：加载中/失败/首帧未确认时都显示它，
        // 确认后只切透明度、不卸载子树——运行中换树曾在 ohos 上
        // 触发整帧布局断言风暴，页面直接黑屏。
        Opacity(opacity: videoReady ? 0 : 1, child: widget.fallbackImage),
        // 加载层同样常驻、只切透明度，失败后让位给示意图。隐藏时关掉
        // TickerMode，免得看不见的转圈动画在整段视频播放期间持续驱动重绘。
        if (loading != null)
          Opacity(
            opacity: showLoading ? 1 : 0,
            child: TickerMode(enabled: showLoading, child: loading),
          ),
        // 视频按原始比例居中（contain）：竖屏下方形/横版视频完整可见；
        // 不做 cover 裁剪（会把全身动作裁成中段一条），也不用
        // FittedBox/OverflowBox（无界约束会让 ohos 裸 Texture 得到无限尺寸）。
        if (videoReady)
          Center(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
          ),
      ],
    );
  }
}
