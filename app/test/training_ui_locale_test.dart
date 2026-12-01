import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/pages/ai_plan_creation_page.dart';
import 'package:runtrail/pages/body_weight_page.dart';
import 'package:runtrail/pages/training_plan_share_page.dart';
import 'package:runtrail/services/body_weight_service.dart';
import 'package:runtrail/services/marathon_training_service.dart';
import 'package:runtrail/services/training_plan_export.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocaleController.instance.pref = AppLanguage.en;
  });

  tearDown(() => LocaleController.instance.pref = AppLanguage.system);

  test('interpolation preserves user text containing braces', () {
    expect('目标：{0}'.trArgs(['秋季 {0}']), 'Goal: 秋季 {0}');
    LocaleController.instance.pref = AppLanguage.zh;
    expect('目标：{0}'.trArgs(['秋季 {0}']), '目标：秋季 {0}');
  });

  testWidgets('weight entry opens, validates, and keeps its typed value', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BodyWeightPage(
          service: BodyWeightService(),
          now: DateTime(2026, 12, 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('体重记录'), findsNothing);
    expect(
      find.text('No weight entries yet. Add your first measurement.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('weight-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('weight-kg')), '6');
    await tester.tap(find.text('保存'.tr));
    await tester.pumpAndSettle();
    expect(find.text('Enter a weight between 20 and 500 kg'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
  });

  testWidgets('plan setup and missing race validation use English', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AiPlanCreationPage()));
    await tester.pumpAndSettle();
    expect(find.text('Create training plan'), findsOneWidget);
    expect(find.text('Next: current fitness'), findsOneWidget);
    expect(find.text('Choose race date'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('plan-name')), '我的赛事 {0}');
    await tester.tap(find.text('Next: current fitness'));
    await tester.pump();
    expect(find.text('Select a race date'), findsOneWidget);
    expect(find.text('我的赛事 {0}'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
    'sharing shows the actual date range and translates its actions',
    (tester) async {
      final data = TrainingPlanExportData(
        name: '我的赛事 {0}',
        raceDate: '2027-03-14',
        goal: '完赛',
        createdAt: DateTime(2026, 12, 1),
        tasks: const [TrainingTask('2026-12-01', 'REST', '休息', 0, '')],
        completed: const {},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: TrainingPlanSharePage(data: data, palette: AppPalette.dark),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Share full training plan'), findsOneWidget);
      expect(find.text('2026-12-01 — 2026-12-01 · Days: 1'), findsOneWidget);
      expect(find.text('Include full workout instructions'), findsOneWidget);
      expect(find.text('Generate full plan images'), findsOneWidget);
    },
  );
}
