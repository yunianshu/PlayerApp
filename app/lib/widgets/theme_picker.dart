import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/theme_controller.dart';

/// 外观主题选择：自动模式及按使用场景分组的主题预览。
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
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final group in ThemeGroup.values) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 8),
                        child: Semantics(
                          header: true,
                          child: Text(group.label.tr, style: sectionStyle(c)),
                        ),
                      ),
                      Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final p in AppPalette.values.where(
                            (p) => p.style.group == group,
                          ))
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
                      ),
                    ],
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

/// Language-independent thumbnail of the selected theme's primary task.
class _CollectionPreview extends CustomPainter {
  const _CollectionPreview(this.p);
  final AppPalette p;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / 132).clamp(0.0, size.height / 54).toDouble();
    if (scale <= 0) return;
    canvas.save();
    canvas.translate(
      (size.width - 132 * scale) / 2,
      (size.height - 54 * scale) / 2,
    );
    canvas.scale(scale);
    final ink = p.textPrimary, accent = p.actionForeground;
    void rule(double x, double y, double end, {double height = 2}) => canvas
        .drawRect(Rect.fromLTWH(x, y, end - x, height), Paint()..color = ink);
    void panel(double x, double y, double w, double h, Color color) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            const Radius.circular(2),
          ),
          Paint()..color = color,
        );
    void line(Offset a, Offset b, Color color) => canvas.drawLine(
      a,
      b,
      Paint()
        ..color = color
        ..strokeWidth = 1.7,
    );
    switch (p.style) {
      case AppThemeStyle.alpine:
        rule(4, 3, 41);
        final path = Path()
          ..moveTo(5, 47)
          ..lineTo(25, 47)
          ..lineTo(25, 36)
          ..lineTo(60, 36)
          ..lineTo(60, 25)
          ..lineTo(98, 25)
          ..lineTo(98, 12)
          ..lineTo(127, 12);
        canvas.drawPath(
          path,
          Paint()
            ..color = accent
            ..strokeWidth = 2.8
            ..style = PaintingStyle.stroke,
        );
        for (final pt in [
          const Offset(25, 36),
          const Offset(60, 25),
          const Offset(98, 12),
        ]) {
          canvas.drawCircle(pt, 2.8, Paint()..color = accent);
        }
      case AppThemeStyle.harbor:
        panel(3, 4, 103, 45, p.heroA);
        for (var i = 0; i < 3; i++) {
          panel(9 + i * 30, 14, 27, 21, p.heroInk);
        }
        panel(109, 4, 19, 21, p.accent);
        panel(109, 28, 19, 21, p.surface2);
      case AppThemeStyle.clay:
        for (final inset in [0.0, 4.0]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                6 + inset,
                4 + inset,
                120 - 2 * inset,
                44 - 2 * inset,
              ),
              const Radius.circular(22),
            ),
            Paint()
              ..color = accent
              ..strokeWidth = 1.8
              ..style = PaintingStyle.stroke,
          );
        }
        rule(51, 24, 81, height: 5);
      case AppThemeStyle.blueprint:
        rule(4, 3, 44, height: 3);
        for (var i = 0; i <= 4; i++) {
          line(Offset(4, 13 + i * 9), Offset(128, 13 + i * 9), accent);
        }
        for (var i = 0; i <= 4; i++) {
          line(Offset(4 + i * 31, 13), Offset(4 + i * 31, 49), accent);
        }
      case AppThemeStyle.stopwatch:
        final dial = Paint()
          ..color = accent
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke;
        canvas.drawCircle(const Offset(66, 24), 21, dial);
        for (var i = 0; i < 12; i++) {
          canvas.save();
          canvas.translate(66, 24);
          canvas.rotate(i * math.pi / 6);
          line(const Offset(0, -16), const Offset(0, -18.5), accent);
          canvas.restore();
        }
        rule(55, 23, 77, height: 4);
        panel(53, 47, 26, 4, accent);
      case AppThemeStyle.dusk:
        panel(4, 5, 78, 31, p.accentSoft);
        panel(85, 5, 43, 31, p.heroA);
        line(const Offset(4, 46), const Offset(128, 46), accent);
        for (final x in [19.0, 36.0, 106.0]) {
          line(Offset(x, 39), Offset(x, 46), accent);
        }
      case AppThemeStyle.press:
        rule(4, 3, 128);
        rule(38, 9, 94, height: 6);
        rule(4, 20, 128);
        for (final x in [5.0, 68.0]) {
          rule(x, 27, x + 44, height: 3);
          for (var i = 0; i < 3; i++) {
            rule(x, 34 + i * 5, x + 53, height: 1);
          }
        }
      case AppThemeStyle.citrus:
        for (var i = 0; i < 20; i++) {
          final fill = Paint()
            ..color = accent
            ..style = i < 15 ? PaintingStyle.fill : PaintingStyle.stroke;
          canvas.drawOval(
            Rect.fromLTWH(33 + i % 5 * 14, 2 + i ~/ 5 * 13, 11, 10),
            fill,
          );
        }
      case AppThemeStyle.metro:
        panel(4, 3, 123, 33, p.heroA);
        line(const Offset(14, 10), const Offset(14, 28), p.heroInk);
        for (final y in [11.0, 26.0]) {
          canvas.drawCircle(Offset(14, y), 2.8, Paint()..color = p.heroInk);
          panel(23, y - 1.6, 70, 3, p.heroInk);
          line(Offset(110, y + 3), Offset(118, y - 4), p.heroInk);
        }
        panel(4, 40, 59, 10, p.surface2);
        panel(68, 40, 59, 10, p.surface2);
      case AppThemeStyle.plum:
        rule(5, 5, 33, height: 7);
        rule(39, 7, 71);
        line(const Offset(10, 20), const Offset(10, 48), accent);
        for (var i = 0; i < 4; i++) {
          rule(18, 21 + i * 8, i == 3 ? 75 : 121, height: 1);
        }
      default:
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CollectionPreview oldDelegate) => p != oldDelegate.p;
}

/// 一套主题的缩略预览：场地、主卡、纸卡与底栏都取自该主题自己的令牌。
class ThemePreview extends StatelessWidget {
  final AppPalette palette;

  const ThemePreview(this.palette, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = palette;
    if (p.style.group != ThemeGroup.original) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: p.bg,
          border: Border.all(color: p.stroke),
          borderRadius: BorderRadius.circular(6),
        ),
        child: CustomPaint(painter: _CollectionPreview(p)),
      );
    }
    final miniatureCorner = p.heroCorner / 3;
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
              decoration: heroDecoration(p, radius: miniatureCorner),
              child: Text('5.1', style: heroNumberStyle(p, size: 18)),
            ),
          ),
          Positioned(
            top: 12,
            right: 8,
            width: 44,
            height: 9,
            child: DecoratedBox(
              decoration: cardDecoration(p, radius: p.radius / 4),
            ),
          ),
          Positioned(
            top: 25,
            right: 8,
            width: 30,
            height: 9,
            child: DecoratedBox(
              decoration: cardDecoration(p, radius: p.radius / 4),
            ),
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
