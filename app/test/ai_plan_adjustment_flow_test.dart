import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:runtrail/data/database.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/pages/marathon_training_page.dart';
import 'package:runtrail/services/ai_coach_settings.dart';
import 'package:runtrail/services/ai_training_coach.dart';
import 'package:runtrail/services/training_plan_catalog.dart';

class _Transport implements AiCoachTransport {
  final requests = <Completer<String>>[];
  @override
  Future<String> complete({
    required Uri endpoint,
    required String apiKey,
    required Map<String, Object> body,
  }) {
    final pending = Completer<String>();
    requests.add(pending);
    return pending.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const planId = 'flow-test';
  late String tomorrow;
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('runtrail-adjustment-');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(dir.path);
    await RunDatabase.instance.db;
    SharedPreferences.setMockInitialValues({});
    await AiCoachSettingsStore.instance.save(
      config: const AiCoachConfig(
        endpoint: 'https://example.test/chat',
        model: 'test',
      ),
      apiKey: 'test-key',
      persistKey: false,
    );
    final now = DateTime.now();
    String day(int offset) => DateTime(
      now.year,
      now.month,
      now.day + offset,
    ).toIso8601String().substring(0, 10);
    tomorrow = day(1);
    await TrainingPlanCatalog.addDraft({
      'id': planId,
      'name': '测试计划',
      'raceDistanceKm': 42.195,
      'raceDate': day(40),
      'tasks': [
        for (var i = 0; i < 7; i++)
          {
            'date': day(i),
            'type': i == 1 || i == 3 ? 'EASY' : 'REST',
            'km': i == 1 || i == 3 ? 4.0 : 0.0,
            'title': '测试训练',
            'notes': '测试记录',
          },
      ],
    });
    await TrainingPlanCatalog.activate(planId);
  });
  tearDown(() async {
    await RunDatabase.instance.close();
    await dir.delete(recursive: true);
  });

  testWidgets(
    'consent shows progress, retries with fresh consent, and saves only after review',
    (tester) async {
      tester.view.physicalSize = const Size(410, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final transport = _Transport();
      Future<void> settleRoute() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump();
      }

      // Asset loading and native database queries require the real event loop.
      Future<void> waitFor(bool Function() ready) async {
        for (var i = 0; i < 100 && !ready(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(ready(), isTrue);
      }

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => ThemeController(),
          child: MaterialApp(
            home: MarathonTrainingPage(aiTransport: transport),
          ),
        ),
      );
      await waitFor(
        () => find
            .byKey(const Key('training-dashboard-scroll'))
            .evaluate()
            .isNotEmpty,
      );
      await settleRoute();
      Future<void> scrollTo(String scrollKey, Finder target) async {
        final list = find.byKey(Key(scrollKey));
        final scroll = tester
            .state<ScrollableState>(
              find
                  .descendant(of: list, matching: find.byType(Scrollable))
                  .first,
            )
            .position;
        for (var i = 0; i < 40 && target.evaluate().isEmpty; i++) {
          scroll.jumpTo((scroll.pixels + 450).clamp(0, scroll.maxScrollExtent));
          await tester.pump();
        }
        await tester.ensureVisible(target);
        await settleRoute();
      }

      final entry = find.text('AI 调整计划');
      await scrollTo('training-dashboard-scroll', entry);
      await tester.tap(entry);
      final input = find.byKey(const Key('adjustment-user-request'));
      await waitFor(() => input.evaluate().isNotEmpty);
      await settleRoute();
      final submit = find.byKey(const Key('adjustment-request-submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('请先写下你希望怎样调整计划').hitTestable(), findsOneWidget);
      expect(transport.requests, isEmpty);
      await tester.enterText(input, '缩短明天的轻松跑');
      Future<void> send() async {
        final count = transport.requests.length;
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await waitFor(() => transport.requests.length > count);
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('正在生成调整预览…').hitTestable(), findsOneWidget);
      }

      await send();
      expect(transport.requests, hasLength(1));
      transport.requests.single.completeError(
        const AiCoachException('模型服务暂时不可用'),
      );
      await settleRoute();
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('模型服务暂时不可用').hitTestable(), findsOneWidget);
      await tester.tap(find.text('重新确认请求'));
      await waitFor(() => input.evaluate().isNotEmpty);
      await settleRoute();
      expect(find.text('缩短明天的轻松跑'), findsOneWidget);
      expect(transport.requests, hasLength(1));
      await send();
      expect(transport.requests, hasLength(2));
      transport.requests.last.complete(
        jsonEncode({
          'schemaVersion': 1,
          'summary': '缩短明天的轻松跑',
          'warnings': [],
          'requestAssessment': {'status': 'fulfilled', 'explanation': '已缩短里程。'},
          'changes': [
            {
              'date': tomorrow,
              'type': 'EASY',
              'km': 3,
              'easyPace': null,
              'slowPace': null,
              'notes': '缩短至三公里。',
            },
          ],
        }),
      );
      await waitFor(() => find.text('调整预览').evaluate().isNotEmpty);
      await settleRoute();
      expect(find.text('调整预览'), findsOneWidget);
      expect(
        await tester.runAsync(() => TrainingPlanCatalog.revision(planId)),
        0,
      );
      final confirm = find.byKey(const Key('adjustment-confirm'));
      await scrollTo('adjustment-review-scroll', confirm);
      await tester.tap(confirm);
      await waitFor(() => find.text('已保存 AI 调整方案').evaluate().isNotEmpty);
      await settleRoute();
      expect(find.text('已保存 AI 调整方案'), findsOneWidget);
      final saved = (await tester.runAsync(
        () => TrainingPlanCatalog.plan(planId),
      ))!;
      expect(saved['revision'], 1);
      expect(
        (saved['tasks'] as List).singleWhere(
          (t) => t['date'] == tomorrow,
        )['km'],
        3,
      );
    },
  );
}
