// 六套主题合并后，训练计划页不再有自己的外观：版式跟随应用主题，
// 「今日」「全部」「周计划」三个入口看到的是同一套主题。
// 旧版训练页单独保存的外观偏好退役，并在首次进入时提示一次。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/launcher_icon_controller.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/data/database.dart';
import 'package:runtrail/pages/marathon_training_page.dart';
import 'package:runtrail/pages/profile_page.dart';
import 'package:runtrail/pages/training_schedule_page.dart';
import 'package:runtrail/widgets/theme_picker.dart';
import 'package:runtrail/widgets/training_plan_nav_bar.dart';
import 'package:runtrail/widgets/training_week_chart.dart';

class _Documents extends PathProviderPlatform {
  _Documents(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

/// 每套版式下「今日」主卡上距离标签的写法。
String _distanceLabel(AppThemeStyle style) =>
    switch (AppPalette.of(style).trainingLayout) {
      TrainingLayout.readout => '目标距离',
      TrainingLayout.journal => '计划里程',
      TrainingLayout.card => '计划距离',
    };

Widget _app(ThemeController controller, Widget home) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: controller),
      ChangeNotifierProvider.value(value: LocaleController.instance),
      ChangeNotifierProvider(
        create: (_) => LauncherIconController(controller)..load(),
      ),
    ],
    // 主题随控制器重建，和真实应用切换主题时走同一条路径。
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) =>
          MaterialApp(theme: buildTheme(controller.effectiveStyle), home: home),
    ),
  );
}

Future<void> _settle(WidgetTester tester, {int rounds = 12}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('runtrail-training-theme-');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(dir.path);
    PathProviderPlatform.instance = _Documents(dir.path);
    await RunDatabase.instance.db;
    SharedPreferences.setMockInitialValues({});
    // rootBundle 会缓存读过的课表及其 Future；上一个测试留下的 Future 属于
    // 已结束的假时钟区间，再等它就永远不会完成。
    rootBundle.evict('assets/training/xiamen_marathon_2027.json');
  });
  tearDown(() async {
    await RunDatabase.instance.close();
    await dir.delete(recursive: true);
  });

  test('旧训练外观偏好被清理，全局主题不变，并留下一次性的去向提示', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(ThemeController.legacyTrainingKey, 'readout');
    await sp.setString('theme_mode', 'light');
    final controller = ThemeController();
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.mode, AppThemeMode.light);
    expect(controller.legacyNotice, '起跑读数');
    expect(sp.get(ThemeController.legacyTrainingKey), isNull);
    controller.clearLegacyNotice();
    expect(controller.legacyNotice, isNull);
    // 再启动不会重复提示。
    await controller.load();
    expect(controller.legacyNotice, isNull);
  });

  test('旧训练外观与当前主题相同时不提示，未知取值被忽略', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('theme_mode', 'rhythm');
    await sp.setString(ThemeController.legacyTrainingKey, 'rhythm');
    final same = ThemeController();
    addTearDown(same.dispose);
    await same.load();
    expect(same.legacyNotice, isNull);
    await sp.setString(ThemeController.legacyTrainingKey, 'neon');
    await sp.setString('theme_mode', 'journal');
    final unknown = ThemeController();
    addTearDown(unknown.dispose);
    await unknown.load();
    expect(unknown.legacyNotice, isNull);
    expect(sp.get(ThemeController.legacyTrainingKey), isNull);
  });

  test('自动模式仍然按时间在清透玻璃与高燃运动之间切换', () {
    final controller = ThemeController();
    addTearDown(controller.dispose);
    expect(controller.mode, AppThemeMode.auto);
    expect(controller.effectiveStyle, AppThemeStyle.byTimeOfDay);
    final byTime = AppPalette.of(AppThemeStyle.byTimeOfDay);
    expect(
      controller.materialThemeMode,
      byTime.isDarkSurface ? ThemeMode.dark : ThemeMode.light,
    );
  });

  for (final style in AppThemeStyle.values) {
    testWidgets('${style.name} 训练页版式跟随主题，三个入口看到同一套主题', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = ThemeController()
        ..mode = AppThemeMode.values.byName(style.name);
      addTearDown(controller.dispose);
      final dashboard = find.byKey(const ValueKey('training-dashboard-scroll'));
      await tester.pumpWidget(
        _app(controller, MarathonTrainingPage(now: DateTime(2026, 11, 27))),
      );
      for (var i = 0; i < 150 && dashboard.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(dashboard, findsOneWidget);
      expect(tester.takeException(), isNull);
      // 2026-11-27 是 5 公里轻松跑：主卡上出现本版式的距离标签。
      expect(find.text(_distanceLabel(style)).hitTestable(), findsOneWidget);
      // 主卡版式在今日卡里直接给出本周跑量柱图；读数与手账版式不画柱图。
      expect(
        find.byType(TrainingWeekChart),
        AppPalette.of(style).trainingLayout == TrainingLayout.card
            ? findsOneWidget
            : findsNothing,
      );

      for (final (key, index) in [
        ('training-open-all', 1),
        ('training-open-week', 2),
      ]) {
        await tester.tap(find.byKey(ValueKey(key)).hitTestable());
        await tester.pumpAndSettle();
        final schedule = find.byType(TrainingSchedulePage);
        expect(schedule, findsOneWidget);
        expect(
          tester.element(schedule).read<ThemeController>().effectiveStyle,
          style,
        );
        expect(
          tester
              .widget<TrainingPlanNavBar>(find.byType(TrainingPlanNavBar))
              .index,
          index,
        );
        expect(
          find.descendant(of: schedule, matching: find.byKey(ValueKey(key))),
          findsOneWidget,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(dashboard, findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('外观主题选择器列出自动模式与所有主题，滚动选择后立即生效并保存', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ThemeController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller, const ProfilePage()));
    await _settle(tester);
    for (final option in AppPalette.values) {
      await tester.ensureVisible(find.byTooltip('外观主题'));
      await tester.tap(find.byTooltip('外观主题').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(ThemePickerSheet), findsOneWidget);
      for (final listed in AppPalette.values) {
        expect(
          find.byKey(ValueKey('theme-option-${listed.style.label}')),
          findsOneWidget,
        );
      }
      expect(find.byKey(const ValueKey('theme-option-跟随时间自动')), findsOneWidget);
      final optionCard = find.byKey(ValueKey('theme-option-${option.style.label}'));
      await tester.ensureVisible(optionCard);
      await tester.pumpAndSettle();
      await tester.tap(optionCard.hitTestable());
      await tester.pumpAndSettle();
      expect(controller.mode.name, option.style.name);
      expect(controller.effectiveStyle, option.style);
      expect(
        (await SharedPreferences.getInstance()).getString('theme_mode'),
        option.style.name,
      );
      expect(find.byType(ThemePickerSheet), findsNothing);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
