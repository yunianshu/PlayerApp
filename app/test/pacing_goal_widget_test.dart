import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart'; // ignore: depend_on_referenced_packages
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/launcher_icon_controller.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/data/database.dart';
import 'package:runtrail/pages/home_page.dart';
import 'package:runtrail/services/live_pacing_coach.dart';

class _TestDocs extends PathProviderPlatform {
  _TestDocs(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await RunDatabase.instance.close();
    final dir = await Directory.systemTemp.createTemp('runtrail-pacer-home-');
    PathProviderPlatform.instance = _TestDocs(dir.path);
    await databaseFactory.setDatabasesPath(dir.path);
    SharedPreferences.setMockInitialValues({});
    LocaleController.instance.pref = AppLanguage.zh;
  });

  tearDown(() async => RunDatabase.instance.close());

  testWidgets('首页常驻显示本次目标卡片，可配置自定义长跑目标并实时刷新', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final theme = ThemeController();
    final icons = LauncherIconController(theme);
    addTearDown(icons.dispose);
    addTearDown(theme.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: icons),
          ChangeNotifierProvider.value(value: LocaleController.instance),
        ],
        child: MaterialApp(
          theme: buildTheme(theme.effectiveStyle),
          home: const HomePage(),
        ),
      ),
    );
    // SQLite completes on a real isolate. Wait until the home summary is built
    // before opening a sheet over the home loading indicator.
    final loadedSummary = find.text('本周里程');
    for (var i = 0; i < 400 && loadedSummary.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(loadedSummary, findsOneWidget);

    expect(find.byKey(const ValueKey('home-pacing-goal-card')), findsOneWidget);
    expect(find.text('本次目标'), findsOneWidget);

    final forecastEntry = find.byKey(const ValueKey('home-pacing-forecast'));
    expect(find.text('跑前配速计算器'), findsOneWidget);
    expect(find.text('配速预测完赛表'), findsNothing);
    await tester.ensureVisible(forecastEntry);
    await tester.tap(forecastEntry);
    await tester.pumpAndSettle();

    final finishTime = find.byKey(const ValueKey('forecast-finish-time'));
    expect(find.text('预计完赛 · 42.195 km'), findsOneWidget);
    expect(tester.widget<Text>(finishTime).data, '4:59:35');
    for (final km in [5, 10, 20, 30]) {
      expect(find.byKey(ValueKey('forecast-checkpoint-$km')), findsOneWidget);
    }
    final paceInput = find.byKey(const ValueKey('forecast-pace-input'));
    await tester.enterText(paceInput, '7:30');
    await tester.pump();
    expect(tester.widget<Text>(finishTime).data, '5:16:28');
    expect(find.text('37:30'), findsOneWidget);
    expect(find.text('1:15:00'), findsOneWidget);
    expect(find.text('2:30:00'), findsOneWidget);
    expect(find.text('3:45:00'), findsOneWidget);

    await tester.enterText(paceInput, '7:75');
    await tester.pump();
    expect(tester.widget<Text>(finishTime).data, '—');
    expect(find.text('请输入 1:30–30:00 的配速'), findsOneWidget);
    await tester.enterText(paceInput, '7:30');
    await tester.pump();

    final half = find.byKey(const ValueKey('forecast-distance-21.0975'));
    await tester.ensureVisible(half);
    await tester.tap(half);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(finishTime).data, '2:38:14');
    expect(find.byKey(const ValueKey('forecast-checkpoint-30')), findsNothing);

    final ten = find.byKey(const ValueKey('forecast-distance-10.0'));
    await tester.ensureVisible(ten);
    await tester.tap(ten);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(finishTime).data, '1:15:00');
    expect(find.byKey(const ValueKey('forecast-checkpoint-10')), findsNothing);

    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(PacingGoalStore.instance.saved.mode, PacingGoalMode.free);
    expect(find.byKey(const ValueKey('forecast-pace-input')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('home-pacing-goal-card')));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 80));
    }

    await tester.tap(find.byKey(const ValueKey('pacing-mode-custom')));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.enterText(find.byKey(const ValueKey('pacing-input-km')), '15');
    await tester.enterText(
      find.byKey(const ValueKey('pacing-input-duration')),
      '1:30:00',
    );
    await tester.pump();
    expect(find.textContaining('全程均速 6:00/km'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pacing-goal-save')));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 80));
    }

    expect(find.textContaining('15 km · 目标 1:30:00'), findsOneWidget);
    expect(PacingGoalStore.instance.saved.targetKm, 15);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
  });
}
