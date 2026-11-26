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
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byKey(const ValueKey('home-pacing-goal-card')), findsOneWidget);
    expect(find.text('本次目标'), findsOneWidget);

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
