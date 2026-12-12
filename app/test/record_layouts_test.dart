import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/pages/theme_layouts/record_layouts.dart';
import 'package:runtrail/pages/theme_layouts/theme_layout_data.dart';

final today = DateTime(2026, 11, 29);
final sample = [
  run(23, 6, 40, 4, 25),
  run(25, 18, 10, 5, 29),
  run(28, 7, 35, 6, 36),
];
const styles = [
  AppThemeStyle.alpine,
  AppThemeStyle.blueprint,
  AppThemeStyle.dusk,
  AppThemeStyle.press,
  AppThemeStyle.citrus,
];

RunRecord run(int d, int hh, int mm, double km, int min) {
  final start = DateTime(2026, 11, d, hh, mm);
  return RunRecord(
    id: d * 100 + hh,
    start: start,
    end: start.add(Duration(minutes: min)),
    distanceM: km * 1000,
    durationS: min * 60,
    calories: 0,
    source: RunRecord.sourceManual,
  );
}

Future<void> show(
  WidgetTester tester,
  AppThemeStyle style,
  ValueNotifier<ThemeLayoutData> data, {
  required void Function(RunRecord) record,
  VoidCallback? edit,
  VoidCallback? manual,
  double scale = 1,
  double width = 390,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 800);
  addTearDown(tester.view.reset);
  final actions = ThemeLayoutActions(
    openRecord: record,
    openHistory: () {},
    openManual: manual ?? () {},
    openStats: () {},
    openCourses: () {},
    openTraining: () {},
    editGoal: edit ?? () {},
    openCourse: (_) {},
  );
  await tester.pumpWidget(
    ChangeNotifierProvider<ThemeController>(
      create: (_) =>
          ThemeController()..mode = AppThemeMode.values.byName(style.name),
      child: MaterialApp(
        theme: buildTheme(style),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ValueListenableBuilder<ThemeLayoutData>(
              valueListenable: data,
              builder: (context, value, child) =>
                  RecordLayouts(style: style, data: value, actions: actions),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      f,
      160,
      scrollable: find.byType(Scrollable).last,
    );
  }
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

Finder role(String name) => find.byKey(ValueKey(name));

void main() {
  testWidgets(
    'record detail status bar uses contrasting system icons in all five themes',
    (tester) async {
      final cases = <AppThemeStyle, Brightness>{
        AppThemeStyle.alpine: Brightness.dark,
        AppThemeStyle.citrus: Brightness.dark,
        AppThemeStyle.press: Brightness.dark,
        AppThemeStyle.blueprint: Brightness.light,
        AppThemeStyle.dusk: Brightness.light,
      };
      for (final entry in cases.entries) {
        final data = ValueNotifier(
          ThemeLayoutData(today: today, runs: sample, goalKm: 20),
        );
        await show(tester, entry.key, data, record: (_) {});
        await tap(tester, role('record-layout-open-${entry.key.name}'));
        final appBar = find.descendant(
          of: role('record-layout-detail-${entry.key.name}'),
          matching: find.byType(AppBar),
        );
        expect(
          tester
              .widget<AppBar>(appBar)
              .systemOverlayStyle
              ?.statusBarIconBrightness,
          entry.value,
          reason:
              '${entry.key.name} must declare its native status-bar contrast',
        );
        final overlay = find.descendant(
          of: appBar,
          matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        );
        expect(
          tester
              .widget<AnnotatedRegion<SystemUiOverlayStyle>>(overlay)
              .value
              .statusBarIconBrightness,
          entry.value,
          reason:
              '${entry.key.name} must send the same brightness to the compositor',
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        data.dispose();
      }
    },
  );
  for (final style in styles) {
    testWidgets(
      '${style.name}: semantic activation uses the visible control bounds',
      (tester) async {
        final data = ValueNotifier(
          ThemeLayoutData(today: today, runs: const [], goalKm: 20),
        );
        await show(tester, style, data, record: (_) {});
        final entry = role('record-layout-open-${style.name}');
        await tester.ensureVisible(entry);
        await tester.pumpAndSettle();
        final node = tester.getSemantics(entry);
        final rect = tester.getRect(entry);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(node.rect.width, closeTo(rect.width, .01));
        expect(node.rect.height, closeTo(rect.height, .01));
        expect(node.rect.height, lessThan(200));
        expect(node.label, isNot(contains('本周尚无跑步记录')));
        await tester.tapAt(rect.center);
        await tester.pumpAndSettle();
        expect(role('record-layout-detail-${style.name}'), findsOneWidget);
      },
    );
  }
  for (final lang in [AppLanguage.zh, AppLanguage.en]) {
    for (final style in styles) {
      testWidgets(
        '${style.name} ${lang.name}: scale 2 workflow retains a real selected record',
        (tester) async {
          final locale = LocaleController.instance;
          final old = locale.pref;
          locale.pref = lang;
          addTearDown(() => locale.pref = old);
          final data = ValueNotifier(
            ThemeLayoutData(today: today, runs: sample, goalKm: 20),
          );
          RunRecord? opened;
          await show(
            tester,
            style,
            data,
            record: (r) => opened = r,
            width: 320,
            scale: 2,
          );
          expect(role('record-layout-${style.name}'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tap(tester, role('record-layout-open-${style.name}'));
          expect(role('record-layout-detail-${style.name}'), findsOneWidget);
          if (style == AppThemeStyle.dusk) {
            await tap(tester, find.widgetWithText(ChoiceChip, '午后与晚跑'.tr));
            await tap(
              tester,
              role('record-layout-entry-${sample[1].sessionKey}'),
            );
            expect(opened, same(sample[1]));
          } else if (style == AppThemeStyle.press) {
            await tap(tester, find.widgetWithText(TextButton, '查看跑步详情'.tr));
            expect(opened, same(sample.first));
          } else {
            if (style == AppThemeStyle.blueprint) {
              await tap(tester, find.widgetWithText(ChoiceChip, '按用时'.tr));
            } else {
              await tap(tester, find.widgetWithText(ChoiceChip, '11.28'));
            }
            await tap(
              tester,
              role('record-layout-entry-${sample.last.sessionKey}'),
            );
            expect(opened, same(sample.last));
          }
          expect(tester.takeException(), isNull);
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(role('record-layout-${style.name}'), findsOneWidget);
        },
      );
    }
  }
  testWidgets(
    'an edited goal and deleted run refresh the open contribution sheet',
    (tester) async {
      final data = ValueNotifier(
        ThemeLayoutData(today: today, runs: sample, goalKm: 20),
      );
      await show(
        tester,
        AppThemeStyle.citrus,
        data,
        record: (_) {},
        edit: () {
          data.value = ThemeLayoutData(
            today: today,
            runs: sample.take(2).toList(),
            goalKm: 10,
          );
        },
      );
      await tap(tester, role('record-layout-open-citrus'));
      await tap(tester, find.widgetWithText(ChoiceChip, '11.28'));
      await tap(tester, find.widgetWithText(TextButton, '调整周目标'));
      expect(find.widgetWithText(ChoiceChip, '11.28'), findsNothing);
      expect(find.textContaining('还差 1 km'), findsOneWidget);
      expect(find.textContaining('每格 0.5 km'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  for (final style in styles) {
    testWidgets(
      '${style.name}: empty week and zero goal still expose manual entry',
      (tester) async {
        final data = ValueNotifier(
          ThemeLayoutData(today: today, runs: const [], goalKm: 0),
        );
        int count = 0;
        await show(
          tester,
          style,
          data,
          record: (_) {},
          manual: () => count++,
          scale: 2,
          width: 320,
        );
        await tap(tester, find.text('手动补录'));
        await tap(tester, role('record-layout-open-${style.name}'));
        await tap(tester, find.text('手动补录'));
        expect(count, 2);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'press headline opens the specific longest run on a multi-run day',
    (tester) async {
      final sameDay = run(23, 18, 10, 8.5, 45);
      final data = ValueNotifier(
        ThemeLayoutData(
          today: today,
          runs: [sample.first, sameDay, ...sample.skip(1)],
          goalKm: 20,
        ),
      );
      RunRecord? opened;
      await show(tester, AppThemeStyle.press, data, record: (r) => opened = r);
      await tap(tester, find.text('本周最长'));
      await tap(tester, find.widgetWithText(TextButton, '查看跑步详情'));
      expect(opened, same(sameDay));
    },
  );
}
