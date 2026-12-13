import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'common.dart';
import 'harmony_bottom_dock.dart';

/// 底部导航的一项。
class NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  /// 读屏标签；为空时直接朗读 [label]。
  final String? semanticLabel;

  /// 这一格的 Key，供测试与截图定位。
  final Key? widgetKey;

  const NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.semanticLabel,
    this.widgetKey,
  });

  const NavItem.icon(this.icon, this.label, {this.semanticLabel})
    : activeIcon = icon,
      widgetKey = null;
}

/// 底部导航。外观由主题决定：清透玻璃与高燃运动是磨砂玻璃条，编辑风是墨色条；
/// 起跑读数与训练手账是石墨条加下划线，周节奏是白条加胶囊选中。
/// 所有主题都贴住屏幕底边、通栏铺满，不留外边距。
/// [center] 是插在正中的开跑按钮（训练计划页的三段导航没有它）。
class AppNavBar extends StatelessWidget {
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelected;
  final Widget? center;

  const AppNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
    this.center,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rule = c.heroRule;
    final solidBar = c.tabbarBg.withAlpha(255);
    final blur = c.navLook == NavLook.glass && c.tabbarBg != solidBar;
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: rule ?? c.stroke,
              width: rule == null ? 1 : 2,
            ),
          ),
        ),
        position: DecorationPosition.foreground,
        child: HarmonyBottomDock(
          color: c.tabbarBg,
          filter: blur ? ImageFilter.blur(sigmaX: 24, sigmaY: 24) : null,
          child: PageColumn(child: _body(context)),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final middle = items.length ~/ 2;
    final c = context.colors;
    // 以整组最宽的标签计算同一缩放比例，避免只有长单词被缩小。
    final painter = TextPainter(
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    );
    final measure = TextStyle(
      fontFamily: c.bodyFont,
      fontFamilyFallback: const ['Noto Sans SC'],
      fontWeight: FontWeight.w700,
      fontSize: c.navLook == NavLook.text ? 14 : 12,
    );
    double labelWidth = 0;
    for (final item in items) {
      painter.text = TextSpan(text: item.label, style: measure);
      painter.layout();
      if (painter.width > labelWidth) labelWidth = painter.width;
    }
    painter.dispose();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i == middle && center != null) center!,
            Expanded(
              child: _NavTab(
                key:
                    items[i].widgetKey ??
                    ValueKey('nav-tab-$i-${items[i].label}'),
                item: items[i],
                labelWidth: labelWidth.ceilToDouble(),
                active: index == i,
                onTap: () => onSelected(i),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The central run action is shared by touch, keyboard and screen readers.
class RunStartButton extends StatelessWidget {
  const RunStartButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(c.startRadius);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: c.startGradient ? buttonGradient(c) : null,
          color: c.startGradient ? null : c.startColor,
          borderRadius: radius,
          boxShadow: c.startGlow
              ? [
                  BoxShadow(
                    color: c.glow,
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: SizedBox.square(
            dimension: 54,
            child: Tooltip(
              message: label,
              excludeFromSemantics: true,
              child: Semantics(
                label: label,
                child: IconButton(
                  onPressed: onPressed,
                  style: IconButton.styleFrom(
                    foregroundColor: c.startInk,
                    focusColor: scaleAlpha(c.startInk, .28),
                    shape: RoundedRectangleBorder(borderRadius: radius),
                  ),
                  icon: onPressed == null
                      ? SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: c.startInk,
                          ),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 28),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  final NavItem item;
  final double labelWidth;
  final bool active;
  final VoidCallback onTap;

  const _NavTab({
    super.key,
    required this.item,
    required this.labelWidth,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final look = c.navLook;
    final pill = look == NavLook.pill;
    // 墨色底栏（编辑风）：textMuted 在墨底上不可读，未选中项用柔化的米白。
    // 胶囊选中（周节奏）：文字始终用墨色，靠整块淡色胶囊表示选中。
    final accent = active
        ? (look == NavLook.ink ? c.accent : c.actionForeground)
        : c.navInactive;
    final iconColor = pill && !active ? c.textMuted : accent;
    final labelColor = pill ? (active ? c.accent : c.textPrimary) : accent;
    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 180);
    // 窄屏也为相邻标签留出字间空白，触控区仍覆盖整格。
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedScale(
          scale: active && !pill ? 1.1 : 1.0,
          duration: duration,
          curve: Curves.easeOutBack,
          child: Icon(
            active ? item.activeIcon : item.icon,
            size: pill ? 20 : 21,
            color: iconColor,
          ),
        ),
        const SizedBox(height: 3),
        AnimatedDefaultTextStyle(
          duration: duration,
          style: TextStyle(
            fontFamily: c.bodyFont,
            fontFamilyFallback: const ['Noto Sans SC'],
            fontSize: look == NavLook.text ? 14 : 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: labelColor,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: labelWidth,
                child: Text(
                  item.label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ],
    );
    if (!pill) {
      // 玻璃条、墨色条、下划线三种：整格可点，选中只换色（下划线主题另加顶部横杠）。
      Widget tile = content;
      if (look == NavLook.underline) {
        tile = Stack(
          alignment: Alignment.center,
          children: [
            if (active)
              Positioned(
                top: 0,
                child: Container(width: 60, height: 3, color: c.accent),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: tile,
            ),
          ],
        );
      } else if (look == NavLook.text) {
        tile = Stack(
          alignment: Alignment.center,
          children: [
            if (active)
              Positioned(
                top: 0,
                child: Container(width: 24, height: 3, color: c.accent),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: tile,
            ),
          ],
        );
      }
      return Semantics(
        button: true,
        selected: active,
        label: item.semanticLabel,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: tile,
          ),
        ),
      );
    }
    // 胶囊选中（周节奏）：每一项占满分配到的宽度，选中项垫一块淡色胶囊。
    return Semantics(
      button: true,
      selected: active,
      label: item.semanticLabel,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
          padding: const EdgeInsets.symmetric(vertical: 3),
          decoration: active
              ? BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                )
              : null,
          child: content,
        ),
      ),
    );
  }
}
