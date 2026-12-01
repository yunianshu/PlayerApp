import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/theme_controller.dart';

/// 外观主题选择：自动模式，加六套主题各自的预览卡。
Future<void> showThemePicker(BuildContext context) {
  final c = context.readColors;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: c.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(c.sheetRadius)),
    ),
    builder: (_) => const ThemePickerSheet(),
  );
}

class ThemePickerSheet extends StatelessWidget {
  const ThemePickerSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tc = context.watch<ThemeController>();
    final auto = tc.mode == AppThemeMode.auto;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '外观主题'.tr,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '自动模式：白天清透玻璃，夜间高燃运动'.tr,
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
            const SizedBox(height: 14),
            Semantics(
              selected: auto,
              child: ListTile(
                key: ValueKey('theme-option-${'跟随时间自动'.tr}'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                tileColor: c.surface2,
                leading: Icon(
                  Icons.brightness_auto_outlined,
                  color: c.actionForeground,
                ),
                trailing: auto
                    ? Icon(Icons.check_circle, color: c.actionForeground)
                    : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(c.radius),
                ),
                title: Text('跟随时间自动'.tr),
                subtitle: Text('6:00–19:00 清透玻璃，其余时间高燃运动'.tr),
                onTap: () {
                  tc.setMode(AppThemeMode.auto);
                  Navigator.pop(context);
                },
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, space) {
                const gap = 12.0;
                final minWidth =
                    MediaQuery.textScalerOf(context).scale(14) * 10.5;
                final columns = ((space.maxWidth + gap) / (minWidth + gap))
                    .floor()
                    .clamp(1, 3);
                final width = (space.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final p in AppPalette.values)
                      SizedBox(
                        width: width,
                        child: _OptionCard(
                          selected: tc.mode.name == p.style.name,
                          onTap: () {
                            tc.setMode(
                              AppThemeMode.values.byName(p.style.name),
                            );
                            Navigator.pop(context);
                          },
                          preview: ThemePreview(p),
                          label: p.style.label.tr,
                          summary: p.style.summary.tr,
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget preview;
  final String label, summary;

  const _OptionCard({
    required this.selected,
    required this.onTap,
    required this.preview,
    required this.label,
    required this.summary,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(c.radius);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: c.tileFill,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? c.actionForeground : c.stroke,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          key: ValueKey('theme-option-$label'),
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: SizedBox(
                    width: double.infinity,
                    height: 64,
                    child: preview,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    if (selected)
                      Icon(
                        Icons.check_circle,
                        size: 18,
                        color: c.actionForeground,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  summary,
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 一套主题的缩略预览：场地、主卡、纸卡与底栏都取自该主题自己的令牌。
class ThemePreview extends StatelessWidget {
  final AppPalette palette;

  const ThemePreview(this.palette, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.stroke),
      ),
      child: Stack(
        children: [
          Positioned(
            top: 7,
            left: 8,
            width: 84,
            height: 30,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.centerLeft,
              decoration: heroDecoration(p, radius: 4),
              child: Text('5.1', style: heroNumberStyle(p, size: 18)),
            ),
          ),
          Positioned(
            top: 12,
            right: 8,
            width: 44,
            height: 9,
            child: DecoratedBox(decoration: cardDecoration(p, radius: 2)),
          ),
          Positioned(
            top: 25,
            right: 8,
            width: 30,
            height: 9,
            child: DecoratedBox(decoration: cardDecoration(p, radius: 2)),
          ),
          Positioned(
            left: 8,
            bottom: 16,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  width: 6,
                  height: 9,
                  decoration: BoxDecoration(
                    color: p.highlight,
                    borderRadius: BorderRadius.circular(p.barRadius),
                  ),
                ),
                const SizedBox(width: 3),
                Container(
                  width: 6,
                  height: 14,
                  decoration: BoxDecoration(
                    color: p.barColor,
                    borderRadius: BorderRadius.circular(p.barRadius),
                  ),
                ),
                const SizedBox(width: 3),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: p.barColor,
                    borderRadius: BorderRadius.circular(p.barRadius),
                  ),
                ),
                const SizedBox(width: 3),
                Container(
                  width: 6,
                  height: 11,
                  decoration: BoxDecoration(
                    color: p.barColor,
                    borderRadius: BorderRadius.circular(p.barRadius),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 10,
            child: Center(
              child: Container(
                width: 96,
                height: 6,
                decoration: BoxDecoration(
                  color: p.tabbarBg,
                  borderRadius: BorderRadius.circular(
                    p.navLook == NavLook.glass || p.navLook == NavLook.ink
                        ? 3
                        : 0,
                  ),
                  border: Border.all(color: p.stroke),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 10,
                  height: 4,
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
