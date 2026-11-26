import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../services/courses.dart';
import '../widgets/common.dart';
import 'course_page.dart';

/// 课程列表页（底栏 tab）：跑前热身 / 跑后拉伸随时可练。
/// 参照 Keep 的课程列表形态：图标 + 名称 + 简介 + 时长动作数。
class CoursesPage extends StatelessWidget {
  const CoursesPage({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<LocaleController>();
    final c = context.colors;
    final en = LocaleController.instance.isEnglish;
    return Scaffold(
      body: Backdrop(
        child: SafeArea(
          top: false,
          bottom: false,
          child: ListView(
            physics: dampedPhysics,
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.of(context).padding.top + 8,
              20,
              tabScrollBottomPadding(context),
            ),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '跑步课程'.tr,
                    style: TextStyle(
                      fontFamily: c.isEditorial ? 'Playfair Display' : null,
                      fontFamilyFallback: c.isEditorial
                          ? const ['Noto Sans SC']
                          : null,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: c.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _courseCard(
                context,
                c,
                course: warmupCourse,
                finishedTitle: '热身完成！',
                cover: 'assets/exercises/warmup_course_cover.jpg',
                intro: en
                    ? 'Dynamic moves to wake up joints and muscles before you run'
                    : '从原地慢跑开始，逐步活动全身',
              ),
              const SizedBox(height: 12),
              _courseCard(
                context,
                c,
                course: stretchCourse,
                finishedTitle: '拉伸完成！',
                cover: 'assets/exercises/bend_left_hamstring_stretch.png',
                intro: en
                    ? 'Static stretches for the major muscle groups after you run'
                    : '静态拉伸主要肌群，配合深呼吸帮助身体恢复',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _courseCard(
    BuildContext context,
    AppPalette c, {
    required AssistCourse course,
    required String finishedTitle,
    required String cover,
    required String intro,
  }) {
    final en = LocaleController.instance.isEnglish;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey(course.title),
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () =>
              Navigator.of(context)
                  .push(CoursePage.route(course, finishedTitle)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Image.asset(
                    cover,
                    width: 88,
                    height: 108,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.title.tr,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        intro,
                        style: TextStyle(fontSize: 13, color: c.textSecondary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        en
                            ? '${course.steps.length} moves · ${formatDuration(course.total)}'
                            : '${course.steps.length} 个动作 · ${formatDuration(course.total)}',
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.play_circle_outline,
                  size: 26,
                  color: c.actionForeground,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
