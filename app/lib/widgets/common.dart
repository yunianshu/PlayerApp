import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';

/// 全局滚动阻尼：快速减速 + 回弹。
/// 父级 AlwaysScrollable 保证内容不足一屏时也能拖动，回弹处处生效。
const ScrollPhysics dampedPhysics = BouncingScrollPhysics(
  parent: AlwaysScrollableScrollPhysics(),
  decelerationRate: ScrollDecelerationRate.fast,
);

/// Tab 页需在自己的 Scaffold / SafeArea 外调用：HomeShell 的 extendBody
/// 会把实际底栏高度写入 MediaQuery.padding.bottom（含设备安全区），
/// 这里再加 16 的呼吸间距。独立路由下没有底栏，只避让系统安全区。
double tabScrollBottomPadding(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + 16;

/// Keep reading surfaces and their actions aligned on wide windows.
class PageColumn extends StatelessWidget {
  const PageColumn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppLayout.contentWidth),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

/// A bounded reading column inside the device and keyboard-safe scaffold.
class PageSafeArea extends StatelessWidget {
  const PageSafeArea({
    super.key,
    required this.child,
    this.top = true,
    this.bottom = true,
  });

  final Widget child;
  final bool top;
  final bool bottom;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: top,
    bottom: bottom,
    child: PageColumn(child: child),
  );
}

/// The page background stays full bleed around the bounded content.
class Backdrop extends StatelessWidget {
  final Widget child;

  const Backdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final gradient = bgGradient(context.colors);
    final column = PageColumn(child: child);
    if (gradient == null) return column;
    return DecoratedBox(
      decoration: BoxDecoration(gradient: gradient),
      child: column,
    );
  }
}

/// 环形进度指标（清透玻璃首页主卡）：36px 圆环 + 数值/标签。
class RingMetric extends StatelessWidget {
  final double progress; // 0..1
  final String value;
  final String label;
  final Color ringColor;
  final Color trackColor;

  const RingMetric({
    super.key,
    required this.progress,
    required this.value,
    required this.label,
    required this.ringColor,
    required this.trackColor,
  });

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.heroInk;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 36,
          height: 36,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: 1,
                strokeWidth: 4,
                strokeCap: StrokeCap.round,
                color: trackColor,
              ),
              TweenAnimationBuilder<double>(
                tween: Tween(
                  begin: 0,
                  end: progress.isFinite ? progress.clamp(0, 1) : 0,
                ),
                duration: MediaQuery.of(context).disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (_, v, child) => CircularProgressIndicator(
                  value: v,
                  strokeWidth: 4,
                  strokeCap: StrokeCap.round,
                  color: ringColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 9,
                  color: scaleAlpha(ink, 0.8),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 卡片容器。外观由主题决定：柔和投影 / 发丝线 / 无边平面。
/// [inverse] 为 true 时渲染为反色卡。
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double? radius;
  final bool inverse;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppLayout.inset),
    this.radius,
    this.inverse = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: padding,
      decoration: cardDecoration(
        c,
        radius: radius,
        color: inverse ? c.inverseSurface : null,
        border: !inverse,
      ),
      child: child,
    );
  }
}

/// 「图标 + 标签」小行。
class IconLabel extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final double size;

  const IconLabel(
    this.icon,
    this.label, {
    super.key,
    this.color,
    this.size = 13,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: size, color: color ?? c.textMuted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: TextStyle(fontSize: size - 1.5, color: c.textSecondary),
          ),
        ),
      ],
    );
  }
}

/// 居中的数据小卡（图标+标签在上，数值在下）。
class MetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const MetricTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: cardDecoration(c, radius: c.radius),
        child: Column(
          children: [
            IconLabel(icon, label, size: 12),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: numberStyle(c, size: 18, color: valueColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keep live and saved run measurements readable at the runner's text scale.
class RunMetrics extends StatelessWidget {
  const RunMetrics({
    super.key,
    required this.duration,
    required this.paceLabel,
    required this.pace,
    required this.calories,
  });

  final String duration, paceLabel, pace, calories;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final metrics = [
      (Icons.timer_outlined, '时长'.tr, duration),
      (Icons.speed_outlined, paceLabel, pace),
      (Icons.local_fire_department_outlined, '卡路里'.tr, calories),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final minTileWidth = MediaQuery.textScalerOf(context).scale(82);
        if (constraints.maxWidth >= minTileWidth * 3 + 20) {
          return Row(
            children: [
              for (final (index, (icon, label, value)) in metrics.indexed) ...[
                if (index > 0) const SizedBox(width: 10),
                MetricTile(icon: icon, label: label, value: value),
              ],
            ],
          );
        }
        return AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (icon, label, value) in metrics)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    overflowAlignment: OverflowBarAlignment.end,
                    spacing: 8,
                    children: [
                      IconLabel(icon, label, size: 14),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          value,
                          maxLines: 1,
                          style: numberStyle(c, size: 18),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// 进度条：主题轨道色 + 主题填充（清透玻璃与高燃运动为渐变，其余为实色）。
class GradientProgress extends StatelessWidget {
  final double value; // 0..1
  final double height;
  final Color? trackColor;
  final Color? fillColor;

  const GradientProgress({
    super.key,
    required this.value,
    this.height = 8,
    this.trackColor,
    this.fillColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final gradient = c.buttonLook == ButtonLook.gradient && fillColor == null
        ? accentGradient(c)
        : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Container(color: trackColor ?? c.track),
            // 进度变化时平滑过渡；非有限值（如目标为 0 的除法结果）按 0 处理。
            TweenAnimationBuilder<double>(
              tween: Tween(
                begin: 0,
                end: value.isFinite ? value.clamp(0, 1) : 0,
              ),
              duration: MediaQuery.of(context).disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (_, v, child) => FractionallySizedBox(
                widthFactor: v,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: gradient,
                    color: gradient == null ? (fillColor ?? c.accent) : null,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 主按钮：加深渐变 / 强调色实心 / 墨色实心，由主题决定。
class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  const PrimaryButton({super.key, required this.label, this.onTap, this.icon});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onTap != null;
    final foreground = !enabled ? c.textMuted : c.onButtonGradient;
    final gradient = c.buttonLook == ButtonLook.gradient;
    final glow = isVisible(c.glow);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          // 渐变两端各加深：亮色端与白字对比不足（浅色主题 accent2 端 1.76）。
          gradient: gradient && enabled ? buttonGradient(c) : null,
          color: !enabled ? c.surface2 : (gradient ? null : c.buttonFill),
          borderRadius: BorderRadius.circular(c.radius),
          boxShadow: gradient && glow && enabled
              ? [
                  BoxShadow(
                    color: c.glow,
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Semantics(
          button: true,
          enabled: enabled,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(c.radius),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: foreground, size: 20),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 次级按钮（纸卡底，或发丝线卡主题下的透明底 + 发丝边框）。
/// 文字用主文字色保证对比度。
class GhostButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? color;

  const GhostButton(this.label, {super.key, this.onTap, this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final outlined = c.cardLook == CardLook.hairline;
    final radius = BorderRadius.circular(c.radius);
    final fg = onTap == null ? c.textMuted : (color ?? c.textPrimary);
    return Material(
      color: outlined ? Colors.transparent : c.surface,
      shape: outlined
          ? RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(color: c.stroke),
            )
          : RoundedRectangleBorder(borderRadius: radius),
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: fg, size: 17),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 圆形小按钮（返回/分享等；发丝线卡主题下为透明底 + 发丝边框）。
class CircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final String? tooltip;

  const CircleBtn(
    this.icon, {
    super.key,
    this.onTap,
    this.size = 38,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final outlined = c.cardLook == CardLook.hairline;
    final button = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(size / 2),
      child: SizedBox.square(
        dimension: math.max(48, size),
        child: Center(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: outlined ? Colors.transparent : c.surface,
              shape: BoxShape.circle,
              border: outlined ? Border.all(color: c.stroke) : null,
            ),
            child: Icon(
              icon,
              size: size * 0.5,
              color: onTap == null ? c.textMuted : c.textPrimary,
            ),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      label: tooltip,
      button: true,
      enabled: onTap != null,
      child: tooltip == null
          ? button
          : Tooltip(message: tooltip!, excludeFromSemantics: true, child: button),
    );
  }
}

// ---------------------------------------------------------------------------
// 六套主题共用的结构组件：页面只组合它们，外观全部来自主题令牌。
// ---------------------------------------------------------------------------

/// 英文眉题（如 RUN / STATS）。只有用眉题的主题才显示。
class Kicker extends StatelessWidget {
  final String text;
  final Color? color;

  const Kicker(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (!c.hasKicker) return const SizedBox.shrink();
    final label = Text(
      text.toUpperCase(),
      style: kickerStyle(c, color: color),
    );
    if (!c.kickerDot) return label;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 8, color: c.accent),
        const SizedBox(width: 6),
        Flexible(child: label),
      ],
    );
  }
}

/// 页面标题。编辑风用衬线体，训练手账用楷体。
class AppTitle extends StatelessWidget {
  final String text;
  final double size;
  final Color? color;
  final int? maxLines;

  const AppTitle(
    this.text, {
    super.key,
    this.size = 26,
    this.color,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: titleStyle(context.colors, size: size, color: color),
      ),
    );
  }
}

/// 页首的眉题 + 标题，下方可带一行内容（如分段控件）。
/// [trailing] 放在标题右侧；宽度不足时自动换到下一行。
/// [overline] 是标题上方的一行小字（如问候语），与眉题同时出现时排在眉题之后。
class PageHeading extends StatelessWidget {
  final String title;
  final String? kicker;
  final String? overline;
  final Widget? trailing;
  final double titleSize;

  const PageHeading({
    super.key,
    required this.title,
    this.kicker,
    this.overline,
    this.trailing,
    this.titleSize = 26,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final side = trailing;
    final headingTitle = AppTitle(title, size: titleSize);
    final caption = overline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (kicker != null) ...[
          Kicker(kicker!),
          SizedBox(height: c.hasKicker ? 2 : 0),
        ],
        if (caption != null)
          Text(caption, style: TextStyle(fontSize: 13, color: c.textSecondary)),
        // 小字行与标题之间留一点距离，没有小字行时保持原来的紧凑排布。
        if (caption != null) const SizedBox(height: 2),
        if (side == null)
          headingTitle
        else
          SizedBox(
            width: double.infinity,
            child: OverflowBar(
              spacing: 8,
              overflowSpacing: 8,
              alignment: MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.start,
              children: [headingTitle, side],
            ),
          ),
      ],
    );
  }
}

/// 主卡。每屏只有一张：渐变或纯色底、主题边线与光晕，并可绘制主题纹样。
class HeroCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final bool ornament;

  /// 次一级的主卡，见 [HeroTone]。
  final bool quiet;

  const HeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.ornament = true,
    this.quiet = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tone = HeroTone(c, quiet: quiet);
    final radius = BorderRadius.circular(c.heroCorner);
    // 主卡是通栏的块级元素：即使外层是 AnimatedSwitcher 这类给出宽松约束的
    // Stack，也撑满可用宽度。
    Widget card = SizedBox(
      width: double.infinity,
      child: Container(
        padding: padding,
        decoration: tone.decoration(),
        child: child,
      ),
    );
    if ((c.heroRule != null && !tone.paper) ||
        (ornament && !tone.paper && c.heroOrnament != HeroOrnament.none)) {
      // 主卡本身是 Stack 的非定位子项，由它决定大小（外层可能是高度不限的
      // ListView）；粗线与纹样作为定位子项叠在它上面。passthrough 让主卡
      // 继续撑满父级给的宽度。
      card = ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            card,
            if (c.heroRule != null)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 2,
                child: ColoredBox(color: c.heroRule!),
              ),
            if (ornament && c.heroOrnament == HeroOrnament.arc)
              Positioned(
                top: -92,
                right: -52,
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0x45C1B8FF), Color(0x33B7D4F0)],
                    ),
                  ),
                ),
              ),
            if (ornament && c.heroOrnament == HeroOrnament.track)
              const Positioned.fill(
                child: ExcludeSemantics(child: HeroTrackLines()),
              ),
            if (ornament &&
                (c.heroOrnament == HeroOrnament.contour ||
                    c.heroOrnament == HeroOrnament.grid ||
                    c.heroOrnament == HeroOrnament.lanes))
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _HeroMarkPainter(c.heroOrnament, c.heroInk),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return card;
  }
}

/// Printed marks on the outer third of the card leave the readouts unobscured.
class _HeroMarkPainter extends CustomPainter {
  const _HeroMarkPainter(this.mark, this.ink);
  final HeroOrnament mark;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final width = math.min(126.0, size.width * .32);
    final bounds = Rect.fromLTWH(size.width - width, 0, width, size.height);
    canvas.save();
    canvas.clipRect(bounds);
    canvas.translate(bounds.left, bounds.top);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = ink.withAlpha(30);
    switch (mark) {
      case HeroOrnament.contour:
        for (var i = 0; i < 5; i++) {
          final inset = i * 11.0;
          final curve = Path()
            ..moveTo(width - 10 - inset, -1)
            ..cubicTo(width - 50 - inset, size.height * .30,
                width + 7 - inset, size.height * .48,
                width - 29 - inset, size.height * .62)
            ..quadraticBezierTo(width - 58 - inset, size.height * .78,
                width - 49 - inset, size.height + 1);
          canvas.drawPath(curve, paint);
        }
      case HeroOrnament.grid:
        for (var x = 12.0; x < width; x += 16) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
        }
        for (var y = 8.0; y < size.height; y += 16) {
          canvas.drawLine(Offset(0, y), Offset(width, y), paint);
        }
      case HeroOrnament.lanes:
        for (var i = 0; i < 4; i++) {
          final start = width * .6 + 9 * i;
          canvas.drawLine(Offset(start + 32, 0),
              Offset(start - 30, size.height), paint);
        }
      default:
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HeroMarkPainter oldDelegate) =>
      oldDelegate.mark != mark || oldDelegate.ink != ink;
}

/// 主卡上的标签行（「本周里程」）。夜间主题拉开字距。
class HeroLabel extends StatelessWidget {
  final String text;
  final double size;
  final bool quiet;

  const HeroLabel(this.text, {super.key, this.size = 12, this.quiet = false});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: HeroTone.of(context, quiet: quiet).labelText(size: size),
    );
  }
}

/// 主卡上的色块（目标、指标）。清透玻璃为半透明白，夜间为更深的面。
class HeroChip extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool quiet;

  const HeroChip({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    this.quiet = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tone = HeroTone(c, quiet: quiet);
    final border = tone.chipBorder;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: tone.chip,
        borderRadius: BorderRadius.circular(c.chipRadius),
        border: border == null ? null : Border.all(color: border),
      ),
      child: child,
    );
  }
}

/// 主卡的一项指标。
class HeroStatItem {
  final String label, value;
  final IconData? icon;

  /// 仅环形样式使用：0..1 的进度。
  final double? progress;

  const HeroStatItem(this.label, this.value, {this.icon, this.progress});
}

/// 主卡的指标行。构图由主题决定：环形、无框文字、色块，或竖线分栏。
class HeroStats extends StatelessWidget {
  final List<HeroStatItem> items;
  final bool quiet;

  const HeroStats({super.key, required this.items, this.quiet = false});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tone = HeroTone(c, quiet: quiet);
    // 环形样式需要进度值；没有进度的指标（次数、配速）退回色块。
    final look = c.heroStatLook == HeroStatLook.rings &&
            items.every((item) => item.progress == null)
        ? HeroStatLook.boxed
        : c.heroStatLook;
    if (look == HeroStatLook.rings) {
      // 环形指标垫在主卡色块里：渐变主卡的右下角偏亮，白字直接压上去对比不足。
      return HeroChip(
        quiet: tone.quiet,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          runSpacing: 8,
          children: [
            for (final (i, item) in items.indexed)
              RingMetric(
                progress: item.progress ?? 0,
                value: item.value,
                label: item.label,
                ringColor: i == 0 ? tone.ink : [c.ringA, c.ringB][(i - 1) % 2],
                trackColor: scaleAlpha(tone.ink, i == 0 ? 0.22 : 0.14),
              ),
          ],
        ),
      );
    }
    if (items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = look == HeroStatLook.ruled ? 18.0 : 10.0;
        final minWidth = MediaQuery.textScalerOf(context).scale(65);
        final columns = ((constraints.maxWidth + gap) / (minWidth + gap))
            .floor()
            .clamp(1, items.length);
        final width = (constraints.maxWidth - (columns - 1) * gap) / columns;
        final children = [
          for (final item in items)
            SizedBox(width: width, child: _heroStatBlock(c, tone, look, item)),
        ];
        if (look == HeroStatLook.ruled && columns == items.length) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0)
                    VerticalDivider(width: gap, thickness: 1, color: c.stroke),
                  child,
                ],
              ],
            ),
          );
        }
        return Wrap(spacing: gap, runSpacing: 8, children: children);
      },
    );
  }

  Widget _heroStatBlock(
    AppPalette c,
    HeroTone tone,
    HeroStatLook look,
    HeroStatItem item,
  ) {
    final icon = item.icon;
    switch (look) {
      case HeroStatLook.plain:
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 12, color: c.textMuted),
                    const SizedBox(width: 5),
                  ],
                  Flexible(
                    child: Text(
                      item.label,
                      style: TextStyle(fontSize: 10, color: c.textMuted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(item.value, style: heroValueStyle(c, size: 15)),
              ),
            ],
          ),
        );
      case HeroStatLook.ruled:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(item.label, style: tone.mutedText()),
            const SizedBox(height: 3),
            Text(item.value, style: tone.valueText(size: 20)),
          ],
        );
      case HeroStatLook.boxed:
        return HeroChip(
          quiet: tone.quiet,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 12, color: tone.muted),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      item.label,
                      style: TextStyle(fontSize: 10.5, color: tone.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              // 数值放不下时按比例缩小，不折成两行把色块撑高一倍。
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(item.value, style: tone.valueText(size: 14)),
              ),
            ],
          ),
        );
      case HeroStatLook.rings:
        return const SizedBox.shrink();
    }
  }
}

/// 主卡的进度表达：进度条或刻度尺，由主题决定；不显示进度的主题返回空。
class HeroProgressView extends StatelessWidget {
  final double value; // 0..1

  /// 刻度尺的量程；value × max 是当前值。
  final double max;

  final bool quiet;

  const HeroProgressView({
    super.key,
    required this.value,
    this.max = 1,
    this.quiet = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tone = HeroTone(c, quiet: quiet);
    final safe = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    switch (c.heroProgress) {
      case HeroProgress.none:
        return const SizedBox.shrink();
      case HeroProgress.ruler:
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ScaleRuler(value: safe * max, max: max),
        );
      case HeroProgress.bar:
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: GradientProgress(
            value: safe,
            trackColor: tone.track,
            fillColor: tone.bar,
          ),
        );
    }
  }
}

/// 运动日历单元格的圆角：直角主题（起跑读数、训练手账）用小圆角方块，其余用圆形。
BorderRadius calendarCellRadius(AppPalette c) =>
    c.sharp ? BorderRadius.circular(c.chipRadius) : BorderRadius.circular(999);

/// 刻度尺：带细刻度的量程线，强调色标出当前值所在的一段，末端刻度用强调色。
class ScaleRuler extends StatelessWidget {
  final double value, max;

  const ScaleRuler({super.key, required this.value, required this.max});

  static String _label(double v) =>
      v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const divisions = 4;
    return ExcludeSemantics(
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 8,
            child: CustomPaint(
              painter: _ScalePainter(
                fraction: max > 0 ? (value / max).clamp(0.0, 1.0) : 0.0,
                ink: c.textMuted,
                accent: c.accent,
                divisions: divisions,
              ),
            ),
          ),
          const SizedBox(height: 3),
          LayoutBuilder(
            builder: (context, constraints) {
              final style = numberStyle(c, size: 12, color: c.textMuted);
              final labels = [
                for (var i = 0; i <= divisions; i++) _label(max * i / divisions),
              ];
              final measure = TextPainter(
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              );
              final inherited = DefaultTextStyle.of(context).style.merge(style);
              var stride = 1;
              while (stride < divisions) {
                final ticks = [
                  for (var i = 0; i <= divisions; i += stride) labels[i],
                ];
                measure.text = TextSpan(
                  text: ticks.join('  '),
                  style: inherited,
                );
                measure.layout();
                if (measure.width <= constraints.maxWidth) break;
                stride *= 2;
              }
              measure.dispose();
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i <= divisions; i += stride)
                    Flexible(
                      child: Text(
                        labels[i],
                        style: i == divisions
                            ? style.copyWith(color: c.accent)
                            : style,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ScalePainter extends CustomPainter {
  const _ScalePainter({
    required this.fraction,
    required this.ink,
    required this.accent,
    required this.divisions,
  });

  final double fraction;
  final Color ink, accent;
  final int divisions;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()..color = ink..strokeWidth = .65;
    final minor = divisions * 8;
    for (var i = 0; i <= minor; i++) {
      final x = size.width * i / minor;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, i % 8 == 0 ? size.height : 3),
        pen,
      );
    }
    canvas.drawLine(Offset.zero, Offset(size.width, 0), pen);
    pen.color = accent;
    canvas.drawRect(
      Rect.fromLTRB(0, 0, size.width * fraction, 2.5),
      pen,
    );
  }

  @override
  bool shouldRepaint(_ScalePainter old) =>
      old.fraction != fraction ||
      old.ink != ink ||
      old.accent != accent ||
      old.divisions != divisions;
}

/// 一周七天的里程柱图。柱色、圆角与「今天」的标法由主题决定：
/// 多数主题把今天那根换成强调色；周节奏把今天那根整根套在柠檬黄绿底里。
class WeekBars extends StatelessWidget {
  final List<double> km;
  final int todayIndex;
  final double maxHeight;

  /// 是否在柱顶标出数值。
  final bool showValues;

  const WeekBars({
    super.key,
    required this.km,
    required this.todayIndex,
    this.maxHeight = 76,
    this.showValues = false,
  });

  static const _days = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final maxKm = km.fold(0.01, math.max);
    final plain = !c.todayStamp || c.highlight == c.accent;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (i, value) in km.indexed)
          if (i < _days.length)
            Flexible(
              child: _WeekBar(
                value: value,
                height: value <= 0
                    ? 5.0
                    : (value / maxKm * maxHeight)
                          .clamp(10, maxHeight)
                          .toDouble(),
                label: _days[i].tr,
                today: i == todayIndex,
                barColor: i == todayIndex && plain ? c.highlight : c.barColor,
                wrapped: i == todayIndex && !plain,
                showValue: showValues,
              ),
            ),
      ],
    );
  }
}

class _WeekBar extends StatelessWidget {
  final double value, height;
  final String label;
  final bool today, wrapped, showValue;
  final Color barColor;

  const _WeekBar({
    required this.value,
    required this.height,
    required this.label,
    required this.today,
    required this.wrapped,
    required this.showValue,
    required this.barColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ink = today ? c.actionForeground : c.textMuted;
    final bar = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: height),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (_, h, child) => Container(
        width: 18,
        height: h,
        decoration: BoxDecoration(
          color: value <= 0 ? c.tileFill : barColor,
          borderRadius: BorderRadius.circular(c.barRadius),
        ),
      ),
    );
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showValue)
          Padding(
            padding: EdgeInsets.only(bottom: wrapped ? 1 : 3),
            child: Text(
              value <= 0 ? '—' : value.toStringAsFixed(value % 1 == 0 ? 0 : 1),
              style: numberStyle(
                c,
                size: 12,
                color: today && !wrapped ? ink : c.textPrimary,
              ),
            ),
          ),
        bar,
      ],
    );
    final daySummary =
        "${today ? '${'今天'.tr} · ' : ''}$label · ${value.toStringAsFixed(1)} km";
    return Semantics(
      label: daySummary,
      excludeSemantics: true,
      child: Tooltip(
        message: daySummary,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (wrapped)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                decoration: BoxDecoration(
                  color: c.highlight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: column,
              )
            else
              column,
            const SizedBox(height: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: today ? FontWeight.w700 : FontWeight.w400,
                color: today ? (wrapped ? c.textPrimary : ink) : c.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 分段控件的容器：纸卡底 + 内边距，或透明底 + 发丝线，或逐项描边不加容器。
class SegmentedContainer extends StatelessWidget {
  final Widget child;

  /// 页首用的紧凑版：更小的内边距与控件高度。
  final bool compact;

  const SegmentedContainer({
    super.key,
    required this.child,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final border = c.segmentedOutline ? null : controlBorder(c)?.color;
    return Container(
      padding: c.segmentedOutline
          ? EdgeInsets.zero
          : EdgeInsets.all(compact ? 2 : 3),
      decoration: BoxDecoration(
        color: c.segmentedOutline ? Colors.transparent : controlSurface(c),
        borderRadius: BorderRadius.circular(c.chipRadius),
        border: border == null ? null : Border.all(color: border),
      ),
      child: child,
    );
  }
}

/// 分段控件的一项。选中态由主题决定：实心填充 / 淡色胶囊 / 墨色填充。
class SegmentedOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? child;
  final EdgeInsetsGeometry padding;

  /// 页首用的紧凑版：视觉尺寸约为标准版的三分之二。
  final bool compact;

  const SegmentedOption({
    super.key,
    required this.selected,
    required this.onTap,
    this.label = '',
    this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (fill, ink) = selected
        ? controlSelected(c)
        : (Colors.transparent, c.textMuted);
    final border = c.segmentedOutline
        ? Border.all(color: selected ? fill : c.stroke)
        : null;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(c.chipRadius),
        onTap: onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 160),
          constraints: const BoxConstraints(
            minWidth: AppLayout.touchTarget,
            minHeight: AppLayout.touchTarget,
          ),
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 8)
              : padding,
          decoration: BoxDecoration(
            color: fill,
            border: border,
            borderRadius: BorderRadius.circular(c.chipRadius),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child:
                child ??
                Text(
                  label,
                  style: TextStyle(
                    fontSize: compact ? 11 : 12,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                    color: ink,
                  ),
                ),
          ),
        ),
      ),
    );
  }
}

/// 分段选择（周 / 月 / 年）。选项间距由主题决定。
class Segmented<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  /// 页首用的紧凑版。
  final bool compact;

  const Segmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return SegmentedContainer(
      compact: compact,
      child: Wrap(
        runSpacing: 4,
        children: [
          for (final (i, option) in options.indexed)
            Padding(
              padding: EdgeInsets.only(
                left: i > 0 && context.colors.segmentedOutline ? 4 : 0,
              ),
              child: SegmentedOption(
                selected: option.$1 == value,
                label: option.$2,
                compact: compact,
                onTap: () => onChanged(option.$1),
              ),
            ),
        ],
      ),
    );
  }
}

/// 列表行行首：圆形图标底 / 强调色圆点 / 日期。由主题决定。
class ListLeading extends StatelessWidget {
  final IconData icon;
  final DateTime? date;
  final bool today;
  final double size;

  const ListLeading({
    super.key,
    required this.icon,
    this.date,
    this.today = false,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final leading = c.rowLeading;
    if (leading == RowLeading.dot) {
      return Container(
        width: 6,
        height: 6,
        margin: EdgeInsets.symmetric(horizontal: size * 0.42),
        decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
      );
    }
    final day = date;
    if (leading == RowLeading.date && day != null) {
      const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
      final ink = today ? c.highlight : c.textPrimary;
      return SizedBox(
        width: size,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${day.day}', style: numberStyle(c, size: 20, color: ink)),
            Text(
              weekdays[day.weekday - 1],
              style: TextStyle(
                fontSize: 10,
                fontWeight: today ? FontWeight.w700 : FontWeight.w500,
                color: today ? c.highlight : c.textMuted,
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.tileFill, shape: BoxShape.circle),
      child: Icon(icon, size: size * 0.42, color: c.actionForeground),
    );
  }
}

/// 「今天」标记。色块标签主题画成色块，其余主题只把文字换成强调色。
class TodayTag extends StatelessWidget {
  final String label;
  final double size;

  const TodayTag(this.label, {super.key, this.size = 11});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Text(
      label,
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: c.todayStamp ? c.onHighlight : c.actionForeground,
      ),
    );
    if (!c.todayStamp) return text;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: c.highlight,
        borderRadius: BorderRadius.circular(c.chipRadius),
      ),
      child: text,
    );
  }
}

/// 起跑读数主卡上的跑道线纹样。
class HeroTrackLines extends StatelessWidget {
  const HeroTrackLines({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _HeroTrackPainter(context.colors.accent2.withAlpha(0x88)));
  }
}

class _HeroTrackPainter extends CustomPainter {
  const _HeroTrackPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    // 纹样贴在主卡右侧 120 宽的条带里，坐标以条带左上角为原点。
    const width = 120.0;
    final height = size.height;
    canvas.translate(size.width - width, 0);
    canvas.clipRect(Rect.fromLTWH(0, 0, width, height));
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (var i = 0; i < 6; i++) {
      final x = i * 6.0;
      canvas.drawPath(
        Path()
          ..moveTo(width * .60 + x, -7)
          ..lineTo(12 + x, height * .69)
          ..quadraticBezierTo(-7 + x, height * .96, 22 + x, height + 8)
          ..quadraticBezierTo(40 + x, height + 14, 54 + x, height * .85)
          ..lineTo(width + 20 + x, height * .12),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_HeroTrackPainter old) => old.ink != ink;
}

/// 呼吸脉冲图标：等待类状态（GPS 搜索等）的动画反馈，
/// 借鉴 Keep 的 rt_home_gps_searching 交互（原生实现，不使用其素材）。
class PulsingIcon extends StatefulWidget {
  const PulsingIcon(this.icon, {super.key, this.size = 12, this.color});

  final IconData icon;
  final double size;
  final Color? color;

  @override
  State<PulsingIcon> createState() => _PulsingIconState();
}

class _PulsingIconState extends State<PulsingIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _controller.stop();
      _controller.value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(
        begin: 0.45,
        end: 1,
      ).chain(CurveTween(curve: Curves.easeInOut)).animate(_controller),
      child: ScaleTransition(
        scale: Tween<double>(
          begin: 1,
          end: 1.25,
        ).chain(CurveTween(curve: Curves.easeInOut)).animate(_controller),
        child: Icon(widget.icon, size: widget.size, color: widget.color),
      ),
    );
  }
}

/// 完成庆祝粒子（借鉴 Keep 完赛撒花交互，原生实现）：一次性从顶部两侧
/// 喷出彩色纸屑，2.4 秒后自然消失，不遮挡交互。
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key});

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  late final List<_ConfettiPiece> _pieces;

  @override
  void initState() {
    super.initState();
    final random = math.Random(7);
    _pieces = List.generate(64, (_) => _ConfettiPiece(random));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_controller.isAnimating && _controller.isCompleted) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _ConfettiPainter(_pieces, _controller.value),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _ConfettiPiece {
  _ConfettiPiece(math.Random random)
    : startX = random.nextDouble(),
      delay = random.nextDouble() * 0.3,
      speed = 0.5 + random.nextDouble() * 0.6,
      drift = (random.nextDouble() - 0.5) * 0.35,
      size = 4 + random.nextDouble() * 5,
      colorIndex = random.nextInt(5),
      rotation = random.nextDouble() * math.pi;

  final double startX;
  final double delay;
  final double speed;
  final double drift;
  final double size;
  final int colorIndex;
  final double rotation;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.t);

  final List<_ConfettiPiece> pieces;
  final double t;

  static const _colors = [
    Color(0xFFFF6B6B),
    Color(0xFFFFD93D),
    Color(0xFF6BCB77),
    Color(0xFF4D96FF),
    Color(0xFFFF9F45),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in pieces) {
      final local = (t - p.delay) / (1 - p.delay);
      if (local <= 0 || local >= 1) continue;
      // 抛物线下落：先上抛后落，整体淡出。
      final progress = Curves.easeOut.transform(local.clamp(0, 1));
      final fade = (1 - local).clamp(0.0, 1.0);
      final x = (p.startX + p.drift * progress) * size.width;
      final y =
          size.height * 0.15 * p.speed * (1 - progress) +
          size.height * 0.8 * progress * progress * p.speed;
      final paint = Paint()..color = scaleAlpha(_colors[p.colorIndex], fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotation + progress * 2);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.size,
          height: p.size * 0.6,
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
