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

/// 底部导航。外观由主题决定：清透玻璃与高燃运动是悬浮磨砂胶囊，编辑风是
/// 悬浮墨色胶囊；起跑读数与训练手账是通栏条加下划线，周节奏是通栏条加胶囊选中。
/// [center] 是插在正中的开跑按钮（训练计划页的三段导航没有它）。
class AppNavBar extends StatelessWidget {
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelected;
  final Widget? center;

  /// 悬浮胶囊里是否给选中项垫一块底色。主导航只变色，三段导航垫白底。
  final bool filledSelection;

  const AppNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
    this.center,
    this.filledSelection = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final floating = c.navLook == NavLook.glass || c.navLook == NavLook.ink;
    if (!floating) return _fullBar(c);
    final blur = c.navLook == NavLook.glass;
    final radius = BorderRadius.circular(999);
    return Container(
      margin: EdgeInsets.fromLTRB(16, 0, 16, center == null ? 12 : 12),
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: isVisible(c.cardShadow)
            ? [
                BoxShadow(
                  color: c.cardShadow,
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                  spreadRadius: -8,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: blur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: _body(c, floating: true),
              )
            : _body(c, floating: true),
      ),
    );
  }

  Widget _fullBar(AppPalette c) {
    final rule = c.heroRule;
    return Material(
      color: c.tabbarBg,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: rule ?? c.stroke,
              width: rule == null ? 1 : 2,
            ),
          ),
        ),
        child: _body(c, floating: false),
      ),
    );
  }

  Widget _body(AppPalette c, {required bool floating}) {
    final middle = items.length ~/ 2;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: floating ? (center == null ? 10 : 18) : 8,
        vertical: floating ? 10 : 0,
      ),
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
                filled: filledSelection,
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

  /// 悬浮胶囊里给选中项垫底色。
  final bool filled;

  const _NavTab({
    super.key,
    required this.item,
    required this.active,
    required this.onTap,
    required this.filled,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final look = c.navLook;
    final full = look != NavLook.glass && look != NavLook.ink;
    final pill = look == NavLook.pill;
    // 墨色胶囊（编辑风）：textMuted 在墨底上不可读，未选中项用柔化的米白。
    // 胶囊选中（周节奏）：文字始终用墨色，靠整块淡色胶囊表示选中。
    final accent = active ? c.accent : c.navInactive;
    final iconColor = pill && !active ? c.textMuted : accent;
    final labelColor = pill ? (active ? c.accent : c.textPrimary) : accent;
    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final showIcon = look != NavLook.text;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (showIcon) ...[
          AnimatedScale(
            scale: active && !full ? 1.15 : 1.0,
            duration: duration,
            curve: Curves.easeOutBack,
            child: Icon(
              active ? item.activeIcon : item.icon,
              size: full ? (pill ? 20 : 18) : 21,
              color: iconColor,
            ),
          ),
          SizedBox(height: pill ? 1 : 3),
        ],
        AnimatedDefaultTextStyle(
          duration: duration,
          style: TextStyle(
            fontFamily: c.bodyFont,
            fontFamilyFallback: const ['Noto Sans SC'],
            fontSize: look == NavLook.text ? 14 : 12,
            fontWeight: active
                ? (full ? FontWeight.w700 : FontWeight.w600)
                : FontWeight.w500,
            color: labelColor,
          ),
          child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
    final radius = BorderRadius.circular(c.chipRadius);
    if (!full) {
      return Semantics(
        button: true,
        selected: active,
        label: item.semanticLabel,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: EdgeInsets.symmetric(
              horizontal: filled ? 14 : 0,
              vertical: filled ? 6 : 0,
            ),
            decoration: filled && active
                ? BoxDecoration(
                    color: c.navSelectedFill,
                    borderRadius: BorderRadius.circular(12),
                  )
                : null,
            child: content,
          ),
        ),
      );
    }
    // 通栏条：每一项占满分配到的宽度，高度不低于 54。这里不能给 Container
    // 设 alignment，否则它会撑满 Scaffold 给底栏的整个高度，把正文挤没。
    Widget tile = content;
    if (pill) {
      tile = Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: active
            ? BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(12),
              )
            : null,
        child: tile,
      );
    }
    tile = Stack(
      alignment: Alignment.center,
      children: [
        if (active && !pill)
          Positioned(
            top: 0,
            child: Container(
              // 起跑读数是 60 宽的运动橙下划线，训练手账是 24 宽的朱红下划线。
              width: look == NavLook.underline ? 60 : 24,
              height: 3,
              color: c.accent,
            ),
          ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: pill ? 3 : 5),
          child: tile,
        ),
      ],
    );
    return Semantics(
      button: true,
      selected: active,
      label: item.semanticLabel,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: tile,
          ),
        ),
      ),
    );
  }
}
