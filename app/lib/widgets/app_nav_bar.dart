import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/theme.dart';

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
    final blur = c.navLook == NavLook.glass;
    // 玻璃条：先让下面滚动的内容被模糊，再叠一层半透明底色。
    Widget bar = ColoredBox(
      color: c.tabbarBg,
      child: _body(c, floating: blur || c.navLook == NavLook.ink),
    );
    if (blur) {
      // BackdropFilter 会模糊它所在图层里已经画过的全部内容；没有 ClipRect
      // 时整页都会发虚，所以这里必须把模糊裁进底栏自己的矩形。
      bar = ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: bar,
        ),
      );
    }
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
        child: SafeArea(top: false, child: bar),
      ),
    );
  }

  Widget _body(AppPalette c, {required bool floating}) {
    final middle = items.length ~/ 2;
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

class _NavTab extends StatelessWidget {
  final NavItem item;
  final bool active;
  final VoidCallback onTap;

  const _NavTab({
    super.key,
    required this.item,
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
    final accent = active ? c.accent : c.navInactive;
    final iconColor = pill && !active ? c.textMuted : accent;
    final labelColor = pill ? (active ? c.accent : c.textPrimary) : accent;
    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 180);
    // 六套主题的导航都带图标；训练手账字号略大。
    const showIcon = true;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (showIcon) ...[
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
        ],
        AnimatedDefaultTextStyle(
          duration: duration,
          style: TextStyle(
            fontFamily: c.bodyFont,
            fontFamilyFallback: const ['Noto Sans SC'],
            fontSize: look == NavLook.text ? 14 : 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: labelColor,
          ),
          child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis),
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
