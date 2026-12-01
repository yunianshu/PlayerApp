import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/widgets/common.dart';
import 'package:runtrail/widgets/app_nav_bar.dart';
import 'package:runtrail/widgets/theme_picker.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

void main() {
  for (final p in AppPalette.values) {
    test('${p.style.name} retains its identity in a standalone route', () {
      expect(AppPalette.fromThemeData(buildTheme(p.style)), p);
    });

    test('${p.style.name} field, caption and error contrast', () {
      final theme = buildTheme(p.style);
      final input = theme.inputDecorationTheme;
      expect(
        contrast(input.focusedBorder!.borderSide.color, p.surface2),
        greaterThanOrEqualTo(3),
      );
      for (final background in [p.bg, p.surface, p.surface2]) {
        expect(contrast(p.textMuted, background), greaterThanOrEqualTo(4.5));
      }
      expect(
        contrast(theme.colorScheme.onError, p.danger),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

  testWidgets(
    'phone and tablet layouts share a bounded column and safe navigation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(bottom: 22);
      addTearDown(tester.view.reset);
      const surface = Key('reading-column');
      for (final width in [
        320.0,
        360.0,
        375.0,
        390.0,
        414.0,
        430.0,
        768.0,
        1024.0,
      ]) {
        tester.view.physicalSize = Size(width, 844);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: const PageSafeArea(child: SizedBox.expand(key: surface)),
              bottomNavigationBar: AppNavBar(
                items: const [
                  NavItem.icon(Icons.home, 'Home'),
                  NavItem.icon(Icons.school, 'Courses'),
                  NavItem.icon(Icons.bar_chart, 'Stats'),
                  NavItem.icon(Icons.person, 'Me'),
                ],
                center: RunStartButton(label: 'Start run', onPressed: () {}),
                index: 0,
                onSelected: (_) {},
              ),
            ),
          ),
        );
        await tester.pump();
        final content = tester.getRect(find.byKey(surface));
        expect(
          content.width,
          width > AppLayout.contentWidth ? AppLayout.contentWidth : width,
        );
        expect(content.center.dx, width / 2);
        final tiles = find.descendant(
          of: find.byType(AppNavBar),
          matching: find.byType(InkWell),
        );
        expect(tiles.evaluate().length, greaterThanOrEqualTo(4));
        for (final element in tiles.evaluate()) {
          final box = element.renderObject! as RenderBox;
          expect(box.size.width, greaterThanOrEqualTo(48));
          expect(box.size.height, greaterThanOrEqualTo(48));
          expect(
            box.localToGlobal(box.size.bottomRight(Offset.zero)).dy,
            lessThanOrEqualTo(844 - 22),
          );
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'system buttons have an opaque surface clear of navigation blur',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.padding = const FakeViewPadding(bottom: 22);
      addTearDown(tester.view.reset);
      for (final palette in [AppPalette.light, AppPalette.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(palette.style),
            home: Scaffold(
              extendBody: true,
              body: const ColoredBox(
                color: Colors.red,
                child: SizedBox.expand(),
              ),
              bottomNavigationBar: AppNavBar(
                index: 0,
                items: const [NavItem.icon(Icons.home, 'Home')],
                onSelected: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final nav = find.byType(AppNavBar);
        final filter = find.descendant(
          of: nav,
          matching: find.byType(BackdropFilter),
        );
        if (palette == AppPalette.light) {
          expect(tester.getRect(filter).bottom, 822);
        } else {
          expect(filter, findsNothing);
        }
        final opaqueSurfaces = find.descendant(
          of: nav,
          matching: find.byWidgetPredicate(
            (w) =>
                w is ColoredBox && w.color == palette.tabbarBg.withAlpha(255),
          ),
        );
        expect(
          opaqueSurfaces.evaluate().any((element) {
            final box = element.renderObject! as RenderBox;
            return (box.localToGlobal(Offset.zero) & box.size).contains(
              const Offset(195, 835),
            );
          }),
          isTrue,
        );
      }
    },
  );

  testWidgets('compact period controls retain 48 dp touch targets', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Segmented<int>(
              options: const [(0, '周'), (1, '月'), (2, '年')],
              value: 0,
              compact: true,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(find.byType(InkWell), findsNWidgets(3));
    for (final ink in find.byType(InkWell).evaluate()) {
      final size = ink.size!;
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.height, lessThan(70));
    }
    expect(
      tester.getCenter(find.text('周')).dy,
      tester.getCenter(find.text('年')).dy,
    );
  });

  testWidgets('summary metrics give long labels a new row at 2x', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppThemeStyle.dark),
        home: const Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2)),
            child: SizedBox(
              width: 240,
              child: HeroStats(
                items: [
                  HeroStatItem('Time', '32:00'),
                  HeroStatItem('Runs', '1 run'),
                  HeroStatItem('Calories', '287 kcal'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getTopLeft(find.text('Runs')).dy,
      greaterThan(tester.getBottomLeft(find.text('32:00')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('appearance icon exposes its name and action as one target', (
    tester,
  ) async {
    var activations = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CircleBtn(
            Icons.palette_outlined,
            tooltip: 'Appearance',
            onTap: () => activations++,
          ),
        ),
      ),
    );
    final target = find.bySemanticsLabel('Appearance');
    expect(target, findsOneWidget);
    await tester.tap(target);
    expect(activations, 1);
  });

  testWidgets(
    'narrow enlarged theme menu gives names and descriptions full width',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final tc = ThemeController()..mode = AppThemeMode.readout;
      addTearDown(tc.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: tc,
          child: MaterialApp(
            theme: buildTheme(tc.effectiveStyle),
            home: const Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  size: Size(320, 640),
                  textScaler: TextScaler.linear(2),
                ),
                child: ThemePickerSheet(),
              ),
            ),
          ),
        ),
      );
      final lastOption = find.byKey(const ValueKey('theme-option-训练手账'));
      await tester.ensureVisible(lastOption);
      expect(tester.getSize(lastOption).width, greaterThanOrEqualTo(260));
      expect(
        tester.widget<Text>(find.text(AppThemeStyle.journal.summary)).maxLines,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'enlarged run duration and pace stay readable on narrow screens',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: SizedBox(
                width: 272,
                child: RunMetrics(
                  duration: '12:34:56',
                  paceLabel: 'Current pace',
                  pace: '6′15″',
                  calories: '1024',
                ),
              ),
            ),
          ),
        ),
      );
      final time = find.text('12:34:56');
      final pace = find.text('6′15″');
      expect(
        tester.getTopLeft(pace).dy,
        greaterThan(tester.getBottomLeft(time).dy),
      );
      final timeText = tester.renderObject<RenderParagraph>(time);
      expect(timeText.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'start action accepts keyboard activation and blocks repeats while busy',
    (tester) async {
      var starts = 0;
      var busy = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Center(
                child: RunStartButton(
                  label: busy ? 'Preparing run' : 'Start run',
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          starts++;
                          busy = true;
                        }),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(starts, 1);
      expect(find.byTooltip('Preparing run'), findsOneWidget);
      expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNull,
      );
    },
  );
}
