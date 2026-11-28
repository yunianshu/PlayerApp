import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/theme_controller.dart';
import 'common.dart';

/// AI 计划页沿用的主题入口。六套主题合并后，Material 主题的组件样式与这里
/// 生成的是同一套：有 ThemeController 时按它的当前主题生成，保证从事件回调里
/// （页面已被卸载的上下文之外）取到的也是正确的主题；没有控制器时沿用页面所在的。
class PlanDesign {
  final AppPalette palette;

  const PlanDesign._(this.palette);

  /// 取当前调色板。优先问 ThemeController；弹层等拿不到 Provider 的位置
  /// 按页面背景色反查是哪一套主题。
  static PlanDesign of(BuildContext context, {bool listen = true}) {
    final controller = Provider.of<ThemeController?>(context, listen: listen);
    final base = Theme.of(context);
    return PlanDesign._(
      controller?.effectivePalette ?? AppPalette.fromThemeData(base),
    );
  }

  static ThemeData theme(BuildContext context) {
    final controller = Provider.of<ThemeController?>(context, listen: false);
    return controller == null
        ? Theme.of(context)
        : buildTheme(controller.effectiveStyle);
  }
}

/// 表单与说明分区：纸卡 + 眉题 + 标题。
class PlanSection extends StatelessWidget {
  final String eyebrow, title;
  final String? subtitle;
  final Widget child;

  const PlanSection({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.child,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final p = PlanDesign.of(context).palette;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: cardDecoration(p),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            eyebrow.toUpperCase(),
            style: kickerStyle(
              p,
              // 强调色画在纸面上不够清楚的主题（编辑风）眉题用墨色。
              color: p.accentOnPaper ? p.accent : p.textSecondary,
              size: 10,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: appTextStyle(
              p,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              height: 1.3,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle!,
              style: appTextStyle(p, color: p.textSecondary, height: 1.55),
            ),
          ],
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }
}

/// AI 计划页的主卡：与全应用的主卡同一套外观。
class PlanHero extends StatelessWidget {
  final String eyebrow, title, subtitle;
  final List<Widget> children;

  const PlanHero({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.children = const [],
  });

  @override
  Widget build(BuildContext context) {
    // AI 计划页可能在没有 ThemeController 的场景里打开（历史遗留的独立主题入口），
    // 调色板统一经 PlanDesign 取。
    final tone = HeroTone(PlanDesign.of(context).palette);
    final c = tone.c;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      child: HeroCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 4,
                  height: 30,
                  decoration: BoxDecoration(
                    color: tone.number,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    eyebrow.toUpperCase(),
                    style: kickerStyle(c, color: tone.muted, size: 11),
                  ),
                ),
                Icon(Icons.auto_awesome_outlined, color: tone.number, size: 24),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: appTextStyle(
                c,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                height: 1.2,
                letterSpacing: -.8,
                color: tone.ink,
              ),
            ),
            const SizedBox(height: 12),
            Text(subtitle, style: appTextStyle(c, color: tone.muted, height: 1.65)),
            if (children.isNotEmpty) ...[
              const SizedBox(height: 22),
              Wrap(spacing: 10, runSpacing: 10, children: children),
            ],
          ],
        ),
      ),
    );
  }
}

/// 指标小块。
class PlanMetric extends StatelessWidget {
  final String label, value;
  final IconData? icon;

  const PlanMetric({super.key, required this.label, required this.value, this.icon});

  @override
  Widget build(BuildContext context) {
    final p = PlanDesign.of(context).palette;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      constraints: const BoxConstraints(maxWidth: 240),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: cardDecoration(p, radius: p.chipRadius, color: p.tileFill),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: p.actionForeground),
            const SizedBox(height: 8),
          ],
          Text(
            value,
            style: numberStyle(p, size: 20, weight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: appTextStyle(
              p,
              color: p.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// 说明与提示块。
class PlanNotice extends StatelessWidget {
  final List<String> messages;

  const PlanNotice({super.key, required this.messages});

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const SizedBox.shrink();
    final p = PlanDesign.of(context).palette;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(p, radius: p.chipRadius, color: p.tileFill),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < messages.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: p.textSecondary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    messages[i],
                    style: appTextStyle(
                      p,
                      color: p.textSecondary,
                      fontSize: 13,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
