import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/pages/ai_plan_adjustment_request_page.dart';
import 'package:runtrail/services/ai_coach_settings.dart';
import 'package:runtrail/services/body_weight_service.dart';
import 'package:runtrail/services/training_run_results.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    ValueChanged<AiPlanAdjustmentRequest?>? onResult,
    AiPlanAdjustmentRequest? initial,
    bool weight = false,
    double scale = 1,
    double keyboardInset = 0,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            viewInsets: EdgeInsets.only(bottom: keyboardInset),
          ),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              child: const Text('open'),
              onPressed: () async {
                final result = await Navigator.push<AiPlanAdjustmentRequest>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AiPlanAdjustmentRequestPage(
                      plan: {
                        'name': '秋季马拉松',
                        'raceDate': '2026-12-06',
                        'inputProfile': {
                          'trainingWeekdays': [2, 4, 6],
                        },
                        'tasks': <Map<String, dynamic>>[],
                      },
                      now: DateTime(2026, 11, 6),
                      completed: const {},
                      initialRequest: initial,
                      weightSummary: weight
                          ? BodyWeightSummary([
                              const BodyWeightRecord(
                                date: '2026-11-06',
                                kg: 70,
                              ),
                            ], asOf: DateTime(2026, 11, 6))
                          : null,
                      runSummary: TrainingRunSummary([], DateTime(2026, 11, 6)),
                      config: const AiCoachConfig(
                        endpoint: 'https://example.com/v1/chat/completions',
                        model: 'test-model',
                      ),
                    ),
                  ),
                );
                onResult?.call(result);
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  // Gutter drags avoid the independently scrolling input and SelectableText.
  Future<void> scrollTo(
    WidgetTester tester,
    Finder target, {
    bool up = false,
  }) async {
    final list = find.byKey(const Key('adjustment-request-scroll'));
    for (var i = 0; i < 80 && target.hitTestable().evaluate().isEmpty; i++) {
      final rect = tester.getRect(list);
      await tester.dragFrom(
        Offset(rect.left + 8, rect.center.dy),
        Offset(0, rect.height * (up ? .65 : -.65)),
      );
      await tester.pumpAndSettle();
    }
    expect(
      target.hitTestable(),
      findsOneWidget,
      reason: 'Target must be reachable by scrolling the actual request list',
    );
  }

  Future<void> submit(WidgetTester tester) async {
    final button = find.byKey(const Key('adjustment-request-submit'));
    await scrollTo(tester, button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('requires ideas and returns trimmed increase request', (
    tester,
  ) async {
    AiPlanAdjustmentRequest? result;
    await open(tester, onResult: (v) => result = v);
    final input = find.byKey(const Key('adjustment-user-request'));
    await tester.enterText(input, '   ');
    await submit(tester);
    expect(result, isNull);
    await scrollTo(tester, input, up: true);
    await tester.enterText(input, '  希望增加下周跑量  ');
    await submit(tester);
    expect(result?.userRequest, '希望增加下周跑量');
    expect(result?.trainingWeekdays, {2, 4, 6});
    expect(result?.includeWeight, isFalse);
    expect(find.byType(AiPlanAdjustmentRequestPage), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('retry retains ideas and weekdays but resets weight consent', (
    tester,
  ) async {
    AiPlanAdjustmentRequest? result;
    await open(
      tester,
      weight: true,
      onResult: (v) => result = v,
      initial: AiPlanAdjustmentRequest(
        userRequest: '增加跑量',
        trainingWeekdays: {1, 4, 7},
        includeWeight: true,
      ),
    );
    expect(find.text('增加跑量'), findsOneWidget);
    final consent = find.byKey(const Key('weight-ai-consent'));
    await scrollTo(tester, consent);
    expect(tester.widget<CheckboxListTile>(consent).value, isFalse);
    await submit(tester);
    expect(result?.trainingWeekdays, {1, 4, 7});
    expect(result?.includeWeight, isFalse);
    expect(tester.takeException(), isNull);
  });
  testWidgets('explicit weekday edits and weight opt-in are returned', (
    tester,
  ) async {
    AiPlanAdjustmentRequest? result;
    await open(tester, weight: true, onResult: (v) => result = v);
    await tester.enterText(
      find.byKey(const Key('adjustment-user-request')),
      '增加跑量，周二改周一',
    );
    final monday = find.byKey(const Key('adjustment-weekday-1'));
    await scrollTo(tester, monday);
    await tester.tap(monday);
    await tester.tap(find.byKey(const Key('adjustment-weekday-2')));
    final consent = find.byKey(const Key('weight-ai-consent'));
    await scrollTo(tester, consent);
    await tester.tap(consent);
    await tester.pumpAndSettle();
    await submit(tester);
    expect(result?.trainingWeekdays, {1, 4, 6});
    expect(result?.includeWeight, isTrue);
    expect(tester.takeException(), isNull);
  });
  testWidgets('320px doubled text with keyboard scrolls to send', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    AiPlanAdjustmentRequest? result;
    await open(
      tester,
      scale: 2,
      keyboardInset: 220,
      weight: true,
      onResult: (v) => result = v,
      initial: AiPlanAdjustmentRequest(
        userRequest: '增加跑量',
        trainingWeekdays: {2, 4, 6},
        includeWeight: false,
      ),
    );
    await submit(tester);
    expect(result?.userRequest, '增加跑量');
    expect(tester.takeException(), isNull);
  });
  testWidgets('blank untouched ideas on a long form scroll back to the error', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    bool returned = false;
    await open(tester, scale: 1.6, onResult: (_) => returned = true);
    await submit(tester);
    expect(returned, isFalse);
    expect(find.text('请先写下你希望怎样调整计划').hitTestable(), findsOneWidget);
  });

  testWidgets('system back discards request', (tester) async {
    var returned = false;
    AiPlanAdjustmentRequest? result;
    await open(
      tester,
      onResult: (v) {
        returned = true;
        result = v;
      },
    );
    await tester.enterText(
      find.byKey(const Key('adjustment-user-request')),
      '先不调整',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(returned, isTrue);
    expect(result, isNull);
    expect(find.text('open'), findsOneWidget);
  });
  testWidgets(
    'invalid weekday selection is visible at the action and can be corrected',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      AiPlanAdjustmentRequest? result;
      await open(
        tester,
        scale: 1.6,
        onResult: (v) => result = v,
        initial: AiPlanAdjustmentRequest(
          userRequest: '周一休息',
          trainingWeekdays: {1, 2, 3, 4, 5, 6, 7},
          includeWeight: false,
        ),
      );
      final fix = find.text('选择 2–6 个训练日后再发送');
      await scrollTo(tester, fix);
      await tester.tap(fix);
      await tester.pumpAndSettle();
      expect(find.text('请选择每周 2–6 个可训练日，保留休息日').hitTestable(), findsOneWidget);
      final monday = find.byKey(const Key('adjustment-weekday-1'));
      await scrollTo(tester, monday, up: true);
      await tester.tap(monday);
      await tester.pumpAndSettle();
      await submit(tester);
      expect(result?.trainingWeekdays, {2, 3, 4, 5, 6, 7});
    },
  );
  testWidgets('invalid weekdays and oversized ideas cannot send', (
    tester,
  ) async {
    AiPlanAdjustmentRequest? result;
    await open(
      tester,
      onResult: (v) => result = v,
      initial: AiPlanAdjustmentRequest(
        userRequest: 'a' * 1501,
        trainingWeekdays: {1},
        includeWeight: false,
      ),
    );
    await submit(tester);
    expect(result, isNull);
    expect(find.byType(AiPlanAdjustmentRequestPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
