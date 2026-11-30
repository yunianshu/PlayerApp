import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/widgets/harmony_bottom_dock.dart';

void main() {
  for (final inset in [0.0, 28.0, 48.0]) {
    testWidgets('Harmony dock paints through a ${inset}px bottom inset', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var taps = 0;
      const control = ValueKey('dock-control');
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(AppThemeStyle.editorial),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: EdgeInsets.only(bottom: inset),
                viewPadding: EdgeInsets.only(bottom: inset),
              ),
              child: Scaffold(
                extendBody: true,
                bottomNavigationBar: HarmonyBottomDock(
                  color: AppPalette.editorial.tabbarBg,
                  child: SizedBox(
                    height: 72,
                    child: TextButton(
                      key: control,
                      onPressed: () => taps++,
                      child: const Text('Tab'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final dock = find.byKey(const ValueKey('harmony-bottom-dock'));
      final dockRect = tester.getRect(dock);
      final controlRect = tester.getRect(find.byKey(control));
      expect(dockRect, Rect.fromLTWH(0, 800 - inset - 72, 360, 72 + inset));
      expect(controlRect.bottom, 800 - inset);
      final background =
          tester.widget<DecoratedBox>(dock).decoration as BoxDecoration;
      expect(background.color, AppPalette.editorial.tabbarBg);
      final overlay = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find
            .ancestor(
              of: dock,
              matching: find.byWidgetPredicate(
                (widget) => widget is AnnotatedRegion<SystemUiOverlayStyle>,
              ),
            )
            .first,
      );
      expect(overlay.value.systemNavigationBarIconBrightness, Brightness.light);
      if (inset > 0) {
        await tester.tapAt(const Offset(180, 799));
        expect(taps, 0);
      }
      await tester.tap(find.byKey(control));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
