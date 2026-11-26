import 'package:flutter/material.dart';

import '../widgets/exercise_video.dart';
import '../widgets/muscle_diagram.dart';

enum CourseSide { left, right }

/// 跑步协助课程的单一动作步骤。
class CourseStep {
  const CourseStep({
    required this.name,
    required this.tip,
    required this.seconds,
    required this.icon,
    this.anim,
    this.side,
    this.primaryMuscles = const {},
    this.secondaryMuscles = const {},
    this.twoSided = false,
  });

  /// 动作名称（中文即 i18n key，英文经 _en 字典翻译）。
  final String name;

  /// 动作要点提示。
  final String tip;

  /// 该步骤时长（秒）。
  final int seconds;

  /// 步骤图标。
  final IconData icon;

  /// Only verified, matching demonstration media. Null uses text guidance.
  final ExerciseAnim? anim;

  /// The participant’s side, never inferred by mirroring an unverified clip.
  final CourseSide? side;

  /// 主发力肌群（肌群图示深红高亮）。
  final Set<MuscleGroup> primaryMuscles;

  /// 辅助发力肌群（浅红高亮）。
  final Set<MuscleGroup> secondaryMuscles;

  /// 单侧动作（中途需要"换边"提示；交替类动作如开合跳不算）。
  final bool twoSided;
}

/// 课程过程中的整点播报决策（纯函数，便于测试）。
/// [remaining] 为当前步骤剩余秒数；返回 null 表示这一秒不播报。
/// 对齐 Keep 的全程语音引导：换边/时间过半 + 剩余 10 秒/5 秒倒计时。
String? courseAnnouncement({
  required int remaining,
  required int seconds,
  required bool twoSided,
}) {
  final half = seconds ~/ 2;
  if (remaining == half && remaining > 5) {
    if (twoSided) return '换边';
    if (seconds >= 45) return '时间过半';
  }
  if (remaining == 10 && seconds > 12) return '还剩10秒';
  if (remaining == 5 && seconds > 8 && half != 5) return '还剩5秒';
  return null;
}

/// 一节协助课程（跑前热身 / 跑后拉伸）：按顺序自动推进的动作序列。
class AssistCourse {
  const AssistCourse({required this.title, required this.steps});

  final String title;
  final List<CourseStep> steps;

  Duration get total =>
      Duration(seconds: steps.fold(0, (sum, s) => sum + s.seconds));
}

/// 跑前热身：唤醒心率与关节，约 3 分半。
/// 参照主流跑步 App（Keep 等）的动态热身编排：自下而上激活踝、髋、核心。
const warmupCourse = AssistCourse(
  title: '跑前热身',
  steps: [
    CourseStep(
      name: '原地慢跑',
      tip: '轻盈落地，逐渐把心率带起来',
      seconds: 30,
      icon: Icons.directions_run,
      anim: ExerciseAnim.jogInPlace,
      primaryMuscles: {MuscleGroup.quads, MuscleGroup.calves},
      secondaryMuscles: {MuscleGroup.core},
    ),
    CourseStep(
      name: '踝关节环绕',
      tip: '脚尖点地画最大的圆，双脚交替',
      seconds: 30,
      icon: Icons.rotate_right,
      anim: ExerciseAnim.ankleCircle,
      primaryMuscles: {MuscleGroup.calves},
      secondaryMuscles: {},
    ),
    CourseStep(
      name: '开合跳',
      tip: '落地屈膝缓冲，保持稳定节奏',
      seconds: 30,
      icon: Icons.fitness_center,
      anim: ExerciseAnim.jumpingJack,
      primaryMuscles: {MuscleGroup.shoulders, MuscleGroup.calves},
      secondaryMuscles: {MuscleGroup.quads},
    ),
    CourseStep(
      name: '弓步转体',
      tip: '前膝对准脚尖，转体看向后方',
      seconds: 40,
      icon: Icons.accessibility_new,
      anim: ExerciseAnim.lungeTwist,
      primaryMuscles: {MuscleGroup.quads, MuscleGroup.glutes},
      secondaryMuscles: {MuscleGroup.core, MuscleGroup.back},
    ),
    CourseStep(
      name: '高抬腿',
      tip: '大腿抬至水平，核心收紧不后仰',
      seconds: 30,
      icon: Icons.flash_on,
      anim: ExerciseAnim.highKnees,
      primaryMuscles: {MuscleGroup.quads, MuscleGroup.hipFlexors},
      secondaryMuscles: {MuscleGroup.core},
    ),
    CourseStep(
      name: '腿后侧动态拉伸',
      tip: '直腿体前屈，感受大腿后侧发力',
      seconds: 40,
      icon: Icons.straighten,
      anim: ExerciseAnim.hamstringSwing,
      primaryMuscles: {MuscleGroup.hamstrings},
      secondaryMuscles: {MuscleGroup.calves, MuscleGroup.glutes},
    ),
  ],
);

/// Public course order/durations verified 2026-11-04 against
/// https://www.calorietech.com/plans/573ad4af7dad26e77f070a7e (Keep plan
/// 573ad4af7dad26e77f070a7e). Ten steps total 240 seconds; the page advertises
/// five minutes but does not establish transition timing, so no extra minute is
/// invented. Every step bundles its own side-matched demonstration clip from the
/// exercise library linked by that plan page; missing-media fallback stays in
/// place for platforms where decoding fails.
const stretchCourse = AssistCourse(
  title: '跑后拉伸',
  steps: [
    CourseStep(
      name: '俯身左腿后侧拉伸',
      tip: '左脚向前，脚跟着地；屈右膝，背部平直轻轻前倾',
      seconds: 20,
      icon: Icons.straighten,
      anim: ExerciseAnim.bendLeftHamstringStretch,
      side: CourseSide.left,
      primaryMuscles: {MuscleGroup.hamstrings},
      secondaryMuscles: {MuscleGroup.calves},
    ),
    CourseStep(
      name: '俯身右腿后侧拉伸',
      tip: '右脚向前，脚跟着地；屈左膝，背部平直轻轻前倾',
      seconds: 20,
      icon: Icons.straighten,
      anim: ExerciseAnim.bendRightHamstringStretch,
      side: CourseSide.right,
      primaryMuscles: {MuscleGroup.hamstrings},
      secondaryMuscles: {MuscleGroup.calves},
    ),
    CourseStep(
      name: '左侧大腿前侧拉伸',
      tip: '左手轻扶左脚背，左膝朝下，保持直立；需要时可扶稳支撑物',
      seconds: 30,
      icon: Icons.accessibility_new,
      anim: ExerciseAnim.leftQuadStretch,
      side: CourseSide.left,
      primaryMuscles: {MuscleGroup.quads},
    ),
    CourseStep(
      name: '右侧大腿前侧拉伸',
      tip: '右手轻扶右脚背，右膝朝下，保持直立；需要时可扶稳支撑物',
      seconds: 30,
      icon: Icons.accessibility_new,
      anim: ExerciseAnim.rightQuadStretch,
      side: CourseSide.right,
      primaryMuscles: {MuscleGroup.quads},
    ),
    CourseStep(
      name: '扶墙左侧臀部拉伸',
      tip: '扶墙站稳，左脚踝搭在右大腿上，轻屈右膝并向后坐',
      seconds: 20,
      icon: Icons.airline_seat_recline_normal,
      anim: ExerciseAnim.wallLeftGluteStretch,
      side: CourseSide.left,
      primaryMuscles: {MuscleGroup.glutes},
    ),
    CourseStep(
      name: '扶墙右侧臀部拉伸',
      tip: '扶墙站稳，右脚踝搭在左大腿上，轻屈左膝并向后坐',
      seconds: 20,
      icon: Icons.airline_seat_recline_normal,
      anim: ExerciseAnim.wallRightGluteStretch,
      side: CourseSide.right,
      primaryMuscles: {MuscleGroup.glutes},
    ),
    CourseStep(
      name: '上背部拉伸',
      tip: '双手在身前相扣并轻轻前伸，放松肩颈，缓慢呼吸',
      seconds: 20,
      icon: Icons.accessibility_new,
      anim: ExerciseAnim.upperBackStretch,
      primaryMuscles: {MuscleGroup.back},
      secondaryMuscles: {MuscleGroup.shoulders},
    ),
    CourseStep(
      name: '腰部拉伸',
      tip: '仅在舒适范围轻柔伸展腰背，不弹震或强行扭转',
      seconds: 20,
      icon: Icons.self_improvement,
      anim: ExerciseAnim.lowerBackStretch,
      primaryMuscles: {MuscleGroup.back},
    ),
    CourseStep(
      name: '靠墙左小腿后侧拉伸',
      tip: '双手扶墙，左脚脚尖抵墙、脚跟着地，身体轻轻前倾',
      seconds: 30,
      icon: Icons.south,
      anim: ExerciseAnim.wallLeftCalfStretch,
      side: CourseSide.left,
      primaryMuscles: {MuscleGroup.calves},
    ),
    CourseStep(
      name: '靠墙右小腿后侧拉伸',
      tip: '双手扶墙，右脚脚尖抵墙、脚跟着地，身体轻轻前倾',
      seconds: 30,
      icon: Icons.south,
      anim: ExerciseAnim.wallRightCalfStretch,
      side: CourseSide.right,
      primaryMuscles: {MuscleGroup.calves},
    ),
  ],
);
