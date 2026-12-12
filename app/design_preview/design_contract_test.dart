import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/core/theme.dart';

/// Re-export the editable Pen variables to pencil.json before running this check.
void main() {
  final export = jsonDecode(
    File('../docs/ui-ux/design/pencil.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final tokens = export['tokens'] as Map<String, dynamic>;
  test('shared page and control dimensions match the approved design', () {
    for (final entry in {
      'run-gutter': AppLayout.gutter,
      'run-inset': AppLayout.inset,
      'run-sectionGap': AppLayout.sectionGap,
      'run-touch': AppLayout.touchTarget,
      'run-contentMax': AppLayout.contentWidth,
    }.entries) {
      expect(tokens[entry.key]['value'], entry.value, reason: entry.key);
    }
    expect(
      export['themes'],
      AppPalette.values.map((p) => p.style.name).toList(),
    );
  });

  for (final palette in AppPalette.values) {
    test(
      '${palette.style.name} surfaces, text, actions and shapes match Pen',
      () {
        dynamic design(String key) =>
            (tokens['run-$key']['value'] as List).singleWhere(
              (entry) => entry['theme']['runStyle'] == palette.style.name,
            )['value'];
        for (final entry in <String, Color>{
          'bg': palette.bg,
          'surface': palette.surface,
          'surface2': palette.surface2,
          'accent': palette.accent,
          'accent2': palette.accent2,
          'textPrimary': palette.textPrimary,
          'textSecondary': palette.textSecondary,
          'textMuted': palette.textMuted,
          'danger': palette.danger,
          'stroke': palette.stroke,
          'divider': palette.divider,
          'heroA': palette.heroA,
          'heroB': palette.heroB,
          'heroC': palette.heroC,
          'heroInk': palette.heroInk,
          'heroMuted': palette.heroMuted,
          'heroAccent': palette.heroAccent,
          'barColor': palette.barColor,
          'onHighlight': palette.onHighlight,
          'accentSoft': palette.accentSoft,
          'dangerSoft': palette.dangerSoft,
          'inverseSurface': palette.inverseSurface,
          'onInverse': palette.onInverse,
          'onAccentSolid': palette.onAccentSolid,
          'navSelectedFill': palette.navSelectedFill,
          'navInactive': palette.navInactive,
          'tabbarBg': palette.tabbarBg,
          'startColor': palette.startColor,
          'startInk': palette.startInk,
          'progressTrack': palette.progressTrack,
          'actionForeground': palette.actionForeground,
          'highlight': palette.highlight,
          'buttonFill': palette.buttonFill,
          'onButtonFill': palette.onButtonFill,
        }.entries) {
          final hex = (design(entry.key) as String).substring(1);
          expect(hex.length, anyOf(6, 8), reason: entry.key);
          final argb = hex.length == 8
              ? hex.substring(6) + hex.substring(0, 6)
              : 'ff$hex';
          expect(
            // Pencil stores sRGB hex. Compare the encoded channels, including
            // alpha, for both constant colors and the runtime's mixed surfaces.
            entry.value.toARGB32(),
            int.parse(argb, radix: 16),
            reason: entry.key,
          );
        }
        expect(design('radius'), palette.radius);
        expect(design('chipRadius'), palette.chipRadius);
        expect(design('displaySize'), palette.displaySize);
        expect(design('navLook'), palette.navLook.name);
        expect(design('cardLook'), palette.cardLook.name);
        expect(design('buttonLook'), palette.buttonLook.name);
        expect(design('rowLeading'), palette.rowLeading.name);
        expect(design('heroOrnament'), palette.heroOrnament.name);
        expect(design('heroStatLook'), palette.heroStatLook.name);
        expect(design('heroProgress'), palette.heroProgress.name);
        expect(design('trainingLayout'), palette.trainingLayout.name);
        expect(design('startRadius'), palette.startRadius);
        expect(design('titleFont'), palette.titleFont ?? 'Inter');
        expect(design('numberFont'), palette.numberFont ?? 'Inter');
        expect(design('displayFont'), palette.displayFont ?? 'Inter');
      },
    );
  }
}
