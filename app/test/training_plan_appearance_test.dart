import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/core/training_plan_style.dart';
import 'package:runtrail/data/database.dart';
import 'package:runtrail/pages/marathon_training_page.dart';
import 'package:runtrail/pages/training_schedule_page.dart';
import 'package:runtrail/widgets/training_plan_nav_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('runtrail-plan-style-');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(dir.path);
    await RunDatabase.instance.db;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() async {
    await RunDatabase.instance.close();
    await dir.delete(recursive: true);
  });

  testWidgets('plan appearance persists and follows both schedule shortcuts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final selector = find.byKey(const ValueKey('training-plan-appearance'));
    final dashboard = find.byKey(const ValueKey('training-dashboard-scroll'));
    Future<void> openPlan() async {
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => ThemeController(),
          child: const MaterialApp(home: MarathonTrainingPage()),
        ),
      );
      for (var i = 0; i < 100 && dashboard.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(dashboard, findsOneWidget);
    }

    await openPlan();
    expect(
      TrainingPlanAppearance.of(tester.element(dashboard)),
      TrainingPlanStyle.rhythm,
    );
    for (final (style, week) in [
      (TrainingPlanStyle.readout, false),
      (TrainingPlanStyle.journal, true),
    ]) {
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text(style.label).last);
      await tester.pumpAndSettle();
      expect(await TrainingPlanStyle.load(), style);
      final shortcut = find.byKey(
        ValueKey(week ? 'training-open-week' : 'training-open-all'),
      );
      expect(shortcut.hitTestable(), findsOneWidget);
      await tester.tap(shortcut.hitTestable());
      await tester.pumpAndSettle();
      final schedule = find.byType(TrainingSchedulePage);
      expect(TrainingPlanAppearance.of(tester.element(schedule)), style);
      expect(
        tester
            .widget<TrainingPlanNavBar>(find.byType(TrainingPlanNavBar))
            .index,
        week ? 2 : 1,
      );
      if (week) {
        await tester.pageBack();
      } else {
        await tester.tap(
          find.byKey(const ValueKey('training-open-today')).hitTestable(),
        );
      }
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox());
    await openPlan();
    expect(
      TrainingPlanAppearance.of(tester.element(dashboard)),
      TrainingPlanStyle.journal,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
