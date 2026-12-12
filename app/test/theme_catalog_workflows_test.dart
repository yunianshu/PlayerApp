import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/prefs.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/pages/body_weight_page.dart';
import 'package:runtrail/pages/course_page.dart';
import 'package:runtrail/pages/courses_page.dart';
import 'package:runtrail/pages/running_page.dart';
import 'package:runtrail/services/body_weight_service.dart';
import 'package:runtrail/services/courses.dart';
import 'package:runtrail/services/marathon_training_service.dart';
import 'package:runtrail/services/run_tracker.dart';
import 'package:runtrail/widgets/theme_picker.dart';
import 'package:runtrail/widgets/training_month_calendar.dart';

const approvedThemes = {
  'light': '清透玻璃',
  'dark': '高燃运动',
  'editorial': '编辑风',
  'readout': '起跑读数',
  'rhythm': '周节奏',
  'journal': '训练手账',
  'alpine': '山野测绘',
  'harbor': '港湾航图',
  'clay': '红土跑道',
  'blueprint': '工程蓝图',
  'stopwatch': '琥珀秒表',
  'dusk': '紫暮夜跑',
  'press': '铅印晨报',
  'citrus': '柑橘晨光',
  'metro': '都市导视',
  'plum': '梅色花笺',
};

Future<ThemeController> openThemePage(
  WidgetTester tester,
  AppThemeStyle style,
  Widget home, {
  Size viewport = const Size(320, 640),
  double textScale = 2,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = viewport;
  addTearDown(tester.view.reset);
  final controller = ThemeController()
    ..mode = AppThemeMode.values.byName(style.name);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => controller),
        ChangeNotifierProvider.value(value: LocaleController.instance),
        ChangeNotifierProvider(create: (_) => RunTracker()),
      ],
      child: ListenableBuilder(
        listenable: controller,
        builder: (_, _) => MaterialApp(
          locale: Locale(LocaleController.instance.code),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('zh'), Locale('en')],
          theme: buildTheme(controller.effectiveStyle),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: home,
        ),
      ),
    ),
  );
  await tester.pump();
  return controller;
}

Future<void> tapVisible(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      180,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pump();
  final reachable = target.hitTestable();
  expect(reachable, findsOneWidget);
  await tester.tap(reachable);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> loadCatalogFonts() async {
  const cjk = ['NotoSansSC-Regular', 'NotoSansSC-Bold'];
  for (final family in {
    'Roboto': cjk,
    'Ahem': cjk,
    'Noto Sans SC': cjk,
    'Inter': ['Inter-SemiBold'],
    'Playfair Display': ['PlayfairDisplay-Regular', 'PlayfairDisplay-Bold'],
    'Barlow Condensed': ['BarlowCondensed-Bold', 'BarlowCondensed-BoldItalic'],
    'Training Journal Kai': ['TrainingJournalKai-Regular'],
  }.entries) {
    final loader = FontLoader(family.key);
    for (final asset in family.value) {
      loader.addFont(rootBundle.load('assets/fonts/$asset.ttf'));
    }
    await loader.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadCatalogFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Prefs.instance.voiceEnabled = false;
    LocaleController.instance.pref = AppLanguage.zh;
  });
  tearDown(() => LocaleController.instance.pref = AppLanguage.system);

  test('manual theme identifiers, display order and independent surfaces', () {
    expect(
      AppThemeStyle.values.map((style) => style.name),
      orderedEquals(approvedThemes.keys),
    );
    expect(
      AppThemeStyle.values.map((style) => style.label),
      orderedEquals(approvedThemes.values),
    );
    expect(
      AppThemeMode.values.map((mode) => mode.name),
      orderedEquals(['auto', ...approvedThemes.keys]),
    );
    final signatures = {
      for (final p in AppPalette.values) (p.bg, p.accent, p.heroA),
    };
    expect(signatures.length, approvedThemes.length);
    const aliases = {
      'alpine': 'rhythm',
      'harbor': 'light',
      'clay': 'dark',
      'blueprint': 'readout',
      'stopwatch': 'readout',
      'dusk': 'dark',
      'press': 'editorial',
      'citrus': 'rhythm',
      'metro': 'light',
      'plum': 'journal',
    };
    for (final style in AppThemeStyle.values) {
      expect(style.launcherKey, aliases[style.name] ?? style.name);
      if (AppPalette.of(style).bodyFont == 'Inter') {
        expect(
          buildTheme(style).textTheme.bodyMedium?.fontFamilyFallback,
          contains('Noto Sans SC'),
        );
      }
    }
  });

  testWidgets(
    'all preferences can be chosen, restored and returned to automatic at 320dp / 200%',
    (tester) async {
      final controller = await openThemePage(
        tester,
        AppThemeStyle.light,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showThemePicker(context),
                child: const Text('选择外观'),
              ),
            ),
          ),
        ),
      );
      for (final entry in {...approvedThemes, 'auto': '跟随时间自动'}.entries) {
        await tapVisible(tester, find.text('选择外观'));
        final option = find.byKey(ValueKey('theme-option-${entry.value}'));
        await tester.ensureVisible(option);
        expect(tester.getSize(option).height, greaterThanOrEqualTo(48));
        final description = tester.getSemantics(option).label;
        expect(description, contains(entry.value));
        await tapVisible(tester, option);
        expect(find.byType(ThemePickerSheet), findsNothing);
        expect(controller.mode.name, entry.key);
        final restored = ThemeController();
        await restored.load();
        expect(restored.mode, controller.mode);
        expect(restored.effectiveStyle, controller.effectiveStyle);
        restored.dispose();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final style in AppThemeStyle.values) {
    testWidgets(
      '${style.name} selects a course and retains usable playback controls at 200%',
      (tester) async {
        await openThemePage(tester, style, const CoursesPage());
        await tapVisible(tester, find.text(stretchCourse.title));
        expect(find.byType(CoursePage), findsOneWidget);
        final atlas = AppPalette.of(style).usesCourseAtlas;
        await tapVisible(
          tester,
          atlas ? find.text('暂停') : find.byTooltip('暂停'),
        );
        expect(
          atlas ? find.text('继续') : find.byTooltip('继续课程'),
          findsOneWidget,
        );
        await tapVisible(
          tester,
          atlas ? find.byTooltip('下一个动作') : find.byIcon(Icons.skip_next),
        );
        expect(find.text('右侧动作'), findsOneWidget);
        await tapVisible(
          tester,
          atlas ? find.byTooltip('上一个动作') : find.byIcon(Icons.skip_previous),
        );
        expect(find.text('左侧动作'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('${style.name} locks and unlocks running controls at 200%', (
      tester,
    ) async {
      await openThemePage(tester, style, const RunningPage());
      await tapVisible(tester, find.byIcon(Icons.lock_open_rounded));
      final unlock = find.text('长按解锁');
      await tester.ensureVisible(unlock);
      expect(unlock.hitTestable(), findsOneWidget);
      await tester.longPress(unlock);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);
      expect(unlock, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
      '${style.name} advances the training calendar and selects a real plan date at 200%',
      (tester) async {
        String? selected;
        await openThemePage(
          tester,
          style,
          Scaffold(
            body: SingleChildScrollView(
              child: TrainingMonthCalendar(
                tasks: const [
                  TrainingTask('2027-01-31', 'EASY', '轻松跑', 5, ''),
                  TrainingTask('2027-02-01', 'REST', '休息日', 0, ''),
                ],
                completed: const {},
                selectedDate: '2027-01-31',
                today: '2027-01-31',
                onSelect: (task) => selected = task.date,
              ),
            ),
          ),
        );
        await tapVisible(
          tester,
          find.byKey(const ValueKey('training-month-next')),
        );
        final day = find.byKey(const ValueKey('training-day-2027-02-01'));
        await tapVisible(tester, day);
        expect(selected, '2027-02-01');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('${style.name} validates and saves the weight dialog at 200%', (
      tester,
    ) async {
      final service = BodyWeightService();
      await openThemePage(
        tester,
        style,
        BodyWeightPage(service: service, now: DateTime(2026, 10, 23)),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('weight-add')));
      final displayedDate = find.byKey(const Key('weight-measurement-date'));
      final localizations = MaterialLocalizations.of(
        tester.element(displayedDate),
      );
      final measuredOn = DateTime(2026, 10, 23);
      final formatted = localizations.formatCompactDate(measuredOn);
      expect(tester.widget<Text>(displayedDate).data, formatted);
      expect(
        tester.widget<Text>(displayedDate).semanticsLabel,
        localizations.formatFullDate(measuredOn),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: displayedDate, matching: find.byType(RichText)),
      );
      final lines = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: formatted.length),
      );
      expect(lines.map((box) => box.top).toSet(), hasLength(1));
      final input = find.byKey(const Key('weight-kg'));
      await tapVisible(tester, find.text('保存'));
      expect(find.text('请输入体重（kg）'), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      await tester.enterText(input, '65.4');
      await tapVisible(tester, find.text('保存'));
      expect((await service.snapshot()).records.single.kg, 65.4);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
