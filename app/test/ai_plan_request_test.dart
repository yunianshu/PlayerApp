import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:runtrail/services/ai_coach_settings.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/services/ai_plan_generator.dart';
import 'package:runtrail/services/ai_training_coach.dart';
import 'package:runtrail/services/body_weight_service.dart';
import 'package:runtrail/services/training_plan_catalog.dart';
import 'package:runtrail/services/training_run_results.dart';

import 'ai_plan_generator_test.dart' show FakeTransport;

// Synthetic fixtures exercise parser capabilities, not exercise prescriptions.
Map<String, dynamic> plan() => {
  'id': 'request-test',
  'name': '合成计划',
  'raceDate': '2027-03-07',
  'raceDistanceKm': 42.195,
  'goalMinutes': 300,
  'inputProfile': {
    'trainingWeekdays': [2, 3, 4, 7],
    'weeklyKm': 22,
  },
  'tasks': [
    for (var i = 1; i <= 7; i++)
      {
        'date': '2027-02-0$i',
        'type': i == 3
            ? 'STRENGTH'
            : i == 7
            ? 'LONG'
            : [2, 4].contains(i)
            ? 'EASY'
            : 'REST',
        'title': '合成训练',
        'km': i == 7
            ? 10.0
            : [2, 4].contains(i)
            ? 6.0
            : 0.0,
        'notes': '原计划合成说明',
        'easyPace': [2, 4, 7].contains(i) ? 420 : null,
        'slowPace': [2, 4, 7].contains(i) ? 480 : null,
      },
  ],
};
Map<String, dynamic> change(
  int day, {
  int? from,
  String type = 'REST',
  double km = 0,
  bool pace = true,
}) => {
  'date': '2027-02-${day.toString().padLeft(2, '0')}',
  if (from != null) 'sourceDate': '2027-02-${from.toString().padLeft(2, '0')}',
  'type': type,
  'km': km,
  'easyPace': km > 0 && pace ? 420 : null,
  'slowPace': km > 0 && pace ? 480 : null,
  'notes': '按本次想法调整，结合实际训练复评。',
};
Map<String, dynamic> response(List<Map<String, dynamic>> changes) => {
  'schemaVersion': 1,
  'summary': '结合实际训练与恢复调整，确认后保存。',
  'warnings': <String>[],
  'changes': changes,
  'requestAssessment': {
    'status': 'fulfilled',
    'explanation': '根据想法调整安排，新增负荷仍需核对实跑与恢复。',
  },
};
AiPlanDraft parse(
  List<Map<String, dynamic>> changes, {
  Map<String, dynamic>? source,
  Set<int>? weekdays,
  Set<String> completed = const {},
  String? request = '目前训练量偏少，希望调整计划',
}) => AiPlanGenerator.parseAdjustment(
  jsonEncode(response(changes)),
  existingPlan: source ?? plan(),
  now: DateTime(2027, 2, 1),
  completed: completed,
  userRequest: request,
  trainingWeekdays: weekdays,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('interactive request permits higher daily weekly and long-run distance without old caps', () {
    final draft = parse([
      change(2, type: 'EASY', km: 16),
      change(4, type: 'EASY', km: 16),
      change(7, type: 'LONG', km: 24),
    ]);
    expect(draft.plan['tasks'][1]['km'], 16);
    expect(draft.plan['tasks'][6]['km'], 24);
    expect(draft.adaptationEvidence.join(), contains('22.0 → 56.0 km'));
    expect(draft.adaptationEvidence.join(), contains('+155%'));
    expect(draft.warnings.join(), contains('新增负荷'));
    expect(draft.plan['tasks'][0], plan()['tasks'][0]);
    expect(plan()['tasks'][1]['km'], 6);
    // No-input automated requests retain their existing conservative contract.
    expect(
      () => parse([change(2, type: 'EASY', km: 16)], request: null),
      throwsA(isA<AiCoachException>()),
    );
  });
  test('interactive increase may lengthen duration but does not invent faster pace', () {
    final draft = parse([
      {...change(2, type: 'EASY', km: 12), 'slowPace': 540},
    ]);
    expect(draft.plan['tasks'][1]['slowPace'], 540);
    expect(
      () => parse([
        {...change(2, type: 'EASY', km: 12), 'easyPace': 300},
      ]),
      throwsA(isA<AiCoachException>()),
    );
  });
  test('interactive request can add a running day rather than only move an old run', () {
    final draft = parse(
      [change(5, type: 'EASY', km: 4, pace: false)],
      weekdays: {2, 3, 4, 5, 7},
    );
    expect(draft.plan['tasks'][4]['type'], 'EASY');
    expect(draft.plan['tasks'][4]['easyPace'], isNull);
    expect(draft.adaptationEvidence.join(), contains('22.0 → 26.0 km'));
    expect(
      () => parse([change(5, type: 'EASY', km: 4)], weekdays: {2, 3, 4, 5, 7}),
      throwsA(isA<AiCoachException>()),
    );
  });
  test('adding a hard session is not capped at the old count but recovery remains protected', () {
    final draft = parse([change(2, type: 'TEMPO', km: 7)]);
    expect(draft.plan['tasks'][1]['type'], 'TEMPO');
    expect(
      () => parse([
        change(2, type: 'TEMPO', km: 7),
        change(4, type: 'LONG', km: 10),
      ]),
      throwsA(isA<AiCoachException>()),
    );
    expect(
      () => parse(
        [
          change(4, type: 'LONG', km: 10),
          change(5, type: 'TEMPO', km: 7, pace: false),
        ],
        weekdays: {2, 3, 4, 5, 7},
      ),
      throwsA(isA<AiCoachException>()),
    );
  });
  test(
    'short boundary windows still reject three hard sessions within seven days',
    () {
      final source = plan();
      source['tasks'] = (source['tasks'] as List).take(6).toList();
      source['inputProfile']['trainingWeekdays'] = [2, 3, 4, 6];
      expect(
        () => parse([
          change(2, type: 'TEMPO', km: 6),
          change(4, type: 'TEMPO', km: 6),
          change(6, type: 'TEMPO', km: 6, pace: false),
        ], source: source),
        throwsA(
          isA<AiCoachException>().having(
            (e) => e.message,
            'message',
            contains('高负荷至多两次'),
          ),
        ),
      );
    },
  );
  test('sparse reordered plans use calendar gaps rather than adjacent list entries', () {
    final source = plan();
    source['tasks'] = [source['tasks'][3], source['tasks'][1]];
    final draft = parse([
      change(2, type: 'TEMPO', km: 8),
      change(4, type: 'TEMPO', km: 8),
    ], source: source);
    expect(
      (draft.plan['tasks'] as List).every((t) => t['type'] == 'TEMPO'),
      true,
    );
  });

  test(
    'calendar recovery guards survive the spring daylight-saving transition',
    () {
      final source = plan();
      source['raceDate'] = '2027-05-07';
      source['inputProfile']['trainingWeekdays'] = [7, 1];
      source['tasks'] = [
        {...plan()['tasks'][1], 'date': '2027-03-14'},
        {...plan()['tasks'][3], 'date': '2027-03-15'},
      ];
      expect(
        () => AiPlanGenerator.parseAdjustment(
          jsonEncode(
            response([
              {...change(2, type: 'TEMPO', km: 8), 'date': '2027-03-14'},
              {...change(4, type: 'TEMPO', km: 8), 'date': '2027-03-15'},
            ]),
          ),
          existingPlan: source,
          now: DateTime(2027, 3, 13),
          completed: {},
          userRequest: '调整训练',
        ),
        throwsA(
          isA<AiCoachException>().having(
            (e) => e.message,
            'message',
            contains('相邻'),
          ),
        ),
      );
    },
  );
  test(
    'calendar seven-day window excludes the eighth date across daylight saving',
    () {
      final source = plan();
      source['raceDate'] = '2027-05-07';
      source['inputProfile']['trainingWeekdays'] = [1, 5];
      final dates = ['2027-03-12', '2027-03-15', '2027-03-19'];
      source['tasks'] = [
        for (final date in dates) {...plan()['tasks'][1], 'date': date},
      ];
      final draft = AiPlanGenerator.parseAdjustment(
        jsonEncode(
          response([
            for (final date in dates)
              {...change(2, type: 'TEMPO', km: 8), 'date': date},
          ]),
        ),
        existingPlan: source,
        now: DateTime(2027, 3, 11),
        completed: {},
        userRequest: '调整训练',
      );
      expect(
        (draft.plan['tasks'] as List).every((t) => t['type'] == 'TEMPO'),
        true,
      );
    },
  );

  test('rest-day availability allows Sunday long run to move to Saturday', () {
    final draft = parse(
      [change(7), change(6, from: 7, type: 'LONG', km: 10)],
      weekdays: {2, 3, 4, 6},
    );
    expect(draft.plan['tasks'][5]['type'], 'LONG');
    expect(draft.plan['tasks'][6]['type'], 'REST');
    expect(draft.plan['inputProfile']['trainingWeekdays'], [2, 3, 4, 6]);
    expect(draft.userRequest, isNotEmpty);
    expect(draft.requestExplanation, contains('已采纳'));
    expect(draft.plan.containsKey('userRequest'), false);
    expect(
      () => parse([change(7), change(6, from: 7, type: 'LONG', km: 10)]),
      throwsA(isA<AiCoachException>()),
    );
  });
  test('same-week swap releases both sources and cannot duplicate or overwrite runs', () {
    final draft = parse([
      change(4, from: 7, type: 'LONG', km: 10),
      change(7, from: 4, type: 'EASY', km: 6),
    ]);
    expect(draft.plan['tasks'][3]['type'], 'LONG');
    expect(draft.plan['tasks'][6]['km'], 6);
    for (final edits in [
      [change(4, from: 7, type: 'LONG', km: 10)],
      [change(7), change(4, from: 7, type: 'LONG', km: 10)],
      [
        change(4, from: 7, type: 'LONG', km: 10),
        change(2, from: 7, type: 'LONG', km: 10),
        change(7),
      ],
    ]) {
      expect(() => parse(edits), throwsA(isA<AiCoachException>()));
    }
  });
  test(
    'user-directed rescheduling is not blocked by the old seven-day boundary',
    () {
      final source = plan();
      for (var day = 8; day <= 14; day++) {
        (source['tasks'] as List).add({...change(day), 'title': '休息'});
      }
      final draft = parse([
        change(2),
        change(9, from: 2, type: 'EASY', km: 6),
      ], source: source);
      expect(draft.plan['tasks'][1]['type'], 'REST');
      expect(draft.plan['tasks'][8]['km'], 6);
      expect(draft.adaptationEvidence.join(), contains('原训练块无跑量'));
      expect(
        () => parse(
          [change(2), change(9, from: 2, type: 'EASY', km: 6)],
          source: source,
          request: null,
        ),
        throwsA(isA<AiCoachException>()),
      );
    },
  );
  test('taper volume uses current evidence rather than an absolute old-plan ceiling', () {
    final source = plan()..['raceDate'] = '2027-02-14';
    final draft = parse([change(2, type: 'EASY', km: 8)], source: source);
    expect(draft.plan['tasks'][1]['km'], 8);
    expect(draft.warnings.join(), contains('新增负荷'));
    expect(
      () => parse([change(2, type: 'LONG', km: 8)], source: source),
      throwsA(isA<AiCoachException>()),
    );
  });
  test('swap cannot import an outside hard session into an existing taper hard day', () {
    final source = plan()..['raceDate'] = '2027-02-21';
    source['tasks'][1].addAll({'type': 'LONG', 'km': 20.0});
    source['tasks'][6].addAll({'type': 'TEMPO', 'km': 5.0});
    expect(
      () => parse([
        change(7, from: 2, type: 'LONG', km: 20),
        change(2, from: 7, type: 'TEMPO', km: 5),
      ], source: source),
      throwsA(
        isA<AiCoachException>().having(
          (e) => e.message,
          'message',
          contains('赛前两周'),
        ),
      ),
    );
  });
  test(
    'protected dates and structural guards still reject user-directed changes',
    () {
      for (final edits in [
        [change(1, type: 'EASY', km: 5, pace: false)],
        [change(2, type: 'EASY', km: -1)],
        [change(2, type: 'EASY', km: 101)],
        [change(2, type: 'UNKNOWN', km: 3)],
        [change(2, type: 'REST', km: 1)],
        [change(2, type: 'EASY', km: 7), change(2, type: 'EASY', km: 8)],
      ]) {
        expect(() => parse(edits), throwsA(isA<AiCoachException>()));
      }
      expect(
        () =>
            parse([change(2, type: 'EASY', km: 8)], completed: {'2027-02-02'}),
        throwsA(isA<AiCoachException>()),
      );
      final race = plan();
      race['tasks'][6].addAll({'type': 'RACE', 'km': 42.195});
      expect(
        () => parse([change(7, type: 'EASY', km: 8)], source: race),
        throwsA(isA<AiCoachException>()),
      );
    },
  );
  test(
    'new availability covers all editable tasks, not just changed tasks',
    () {
      expect(
        () => parse([], weekdays: {2, 3, 4, 6}),
        throwsA(isA<AiCoachException>()),
      );
      for (final days in [
        <int>{},
        {1},
        {0, 1},
        {1, 2, 3, 4, 5, 6, 7},
      ]) {
        expect(
          () => parse([], weekdays: days),
          throwsA(isA<AiCoachException>()),
        );
      }
    },
  );
  test('legacy plans infer strength availability as well as running', () {
    final source = plan()..remove('inputProfile');
    expect(AiPlanGenerator.allowedAdjustmentWeekdays(source), {2, 3, 4, 7});
    expect(
      parse([
        change(3, type: 'STRENGTH'),
      ], source: source).plan['tasks'][2]['type'],
      'STRENGTH',
    );
  });
  test(
    'Xiamen adjustment defaults only use remaining editable workouts',
    () async {
      final plan = await TrainingPlanCatalog.plan(
        TrainingPlanCatalog.builtInId,
      );
      final now = DateTime(2026, 11, 27);
      expect(AiPlanGenerator.allowedAdjustmentWeekdays(plan, now: now), {
        2,
        4,
        6,
        7,
      });
      final saturdays = (plan['tasks'] as List)
          .map((t) => t['date'] as String)
          .where((date) => DateTime.parse(date).weekday == DateTime.saturday)
          .toSet();
      expect(
        AiPlanGenerator.allowedAdjustmentWeekdays(
          plan,
          now: now,
          completed: saturdays,
        ),
        {2, 4, 7},
      );
    },
  );
  test('model must explicitly explain how the runner request was handled', () {
    for (final assessment in [
      null,
      {'status': 'yes', 'explanation': 'ok'},
      {'status': 'fulfilled', 'explanation': ''},
    ]) {
      expect(
        () => AiPlanGenerator.parseAdjustment(
          jsonEncode({...response([]), 'requestAssessment': assessment}),
          existingPlan: plan(),
          now: DateTime(2027, 2, 1),
          completed: {},
          userRequest: '想加量',
        ),
        throwsA(isA<AiCoachException>()),
      );
    }
  });
  test('one bounded request combines ideas plan actual records and optional weight, not secrets', () async {
    final source = plan();
    source['secret'] = 'unrelated-secret';
    source['tasks'][0]['notes'] = 'protected-private-note';
    final fake = FakeTransport(
      jsonEncode({
        ...response([change(2, type: 'EASY', km: 8)]),
        'weightAssessment': {
          'used': false,
          'reason': '仅一个测量点，趋势未知；加量不能依靠体重推导。',
          'supportingSignals': [],
        },
      }),
    );
    final draft = await AiPlanGenerator.generateAdjustment(
      existingPlan: source,
      now: DateTime(2027, 2, 1),
      completed: {},
      actualKm: {'2027-01-31': 6},
      feedback: {
        '2027-01-31': {'fatigue': 4},
      },
      runSummary: TrainingRunSummary([], DateTime(2027, 2, 1)),
      weightSummary: BodyWeightSummary([
        const BodyWeightRecord(date: '2027-02-01', kg: 70),
      ], asOf: DateTime(2027, 2, 1)),
      userRequest: '  想增加一些跑量  ',
      trainingWeekdays: {2, 3, 4, 7},
      config: const AiCoachConfig(
        endpoint: 'https://example.test/chat',
        model: 'fake',
      ),
      apiKey: 'never-in-body',
      transport: fake,
    );
    final messages = fake.body!['messages'] as List;
    final payload = jsonDecode(messages.last['content'] as String) as Map;
    expect(payload['userRequest'], '想增加一些跑量');
    expect(payload['adjustmentMode'], 'user_directed_volume_change');
    expect(payload['currentPlanReference']['weeks'][0]['currentKm'], 22);
    expect(payload.containsKey('limits'), false);
    expect(payload['recentActualKm'], {'2027-01-31': 6});
    expect(payload['bodyWeightSummary'], isNotNull);
    expect(payload['actualTrainingSummary'], isNotNull);
    expect(jsonEncode(fake.body), isNot(contains('unrelated-secret')));
    expect(jsonEncode(fake.body), isNot(contains('protected-private-note')));
    expect(jsonEncode(fake.body), isNot(contains('never-in-body')));
    expect(draft.adaptationEvidence.join(), contains('22.0 → 24.0 km'));
    expect(draft.adaptationEvidence.join(), contains('缺少近期实跑证据'));
    expect(draft.requestExplanation, isNotEmpty);
  });
  test(
    'actual training informs warnings without becoming a hard load ceiling',
    () async {
      final fake = FakeTransport(
        jsonEncode(response([change(2, type: 'EASY', km: 8)])),
      );
      final draft = await AiPlanGenerator.generateAdjustment(
        existingPlan: plan(),
        now: DateTime(2027, 2, 1),
        completed: {},
        actualKm: {'2027-01-31': 6},
        feedback: {},
        userRequest: '希望加量',
        runSummary: TrainingRunSummary([
          RunRecord(
            start: DateTime(2027, 1, 31, 8),
            end: DateTime(2027, 1, 31, 9),
            distanceM: 6000,
            durationS: 3000,
            calories: 0,
          ),
        ], DateTime(2027, 2, 1)),
        config: const AiCoachConfig(
          endpoint: 'https://example.test/chat',
          model: 'fake',
        ),
        apiKey: 'fake',
        transport: fake,
      );
      expect(draft.plan['tasks'][1]['km'], 8);
      final evidence = draft.adaptationEvidence.join();
      expect(evidence, contains('单次跑量尚未验证'));
      expect(evidence, contains('2027-02-02 8.0 km'));
      expect(evidence, contains('折合每 7 天 1.5 km'));
      expect(evidence, contains('不是能力上限'));
    },
  );

  test(
    'blank oversized requests and reported pain fail before transmission',
    () async {
      for (final text in ['', '  ', 'a' * 1501, '想加量']) {
        final fake = FakeTransport(jsonEncode(response([])));
        await expectLater(
          AiPlanGenerator.generateAdjustment(
            existingPlan: plan(),
            now: DateTime(2027, 2, 1),
            completed: {},
            actualKm: {},
            feedback: text == '想加量'
                ? {
                    '2027-02-01': {'pain': 1},
                  }
                : {},
            userRequest: text,
            config: const AiCoachConfig(
              endpoint: 'https://example.test/chat',
              model: 'fake',
            ),
            apiKey: 'fake',
            transport: fake,
          ),
          throwsA(isA<AiCoachException>()),
        );
        expect(fake.calls, 0);
      }
    },
  );
  test('confirmation atomically saves increased tasks and availability with original history', () async {
    await TrainingPlanCatalog.addDraft(plan());
    await TrainingPlanCatalog.activate('request-test');
    final draft = parse(
      [
        change(2, type: 'EASY', km: 8),
        change(7),
        change(6, from: 7, type: 'LONG', km: 12),
      ],
      weekdays: {2, 3, 4, 6},
    );
    expect(
      (await TrainingPlanCatalog.plan('request-test'))['tasks'][1]['km'],
      6,
    );
    await TrainingPlanCatalog.applyFutureRevision(
      planId: 'request-test',
      expectedRevision: 0,
      tasks: (draft.plan['tasks'] as List).cast<Map<String, dynamic>>(),
      now: DateTime(2027, 2, 1),
      completedSnapshot: {},
      trainingWeekdays: draft.trainingWeekdays,
    );
    final saved = await TrainingPlanCatalog.plan('request-test');
    expect(saved['inputProfile']['trainingWeekdays'], [2, 3, 4, 6]);
    expect(saved['history'][0]['plan']['tasks'][1]['km'], 6);
    expect(saved['tasks'][1]['km'], 8);
    expect(saved['tasks'][5]['km'], 12);
    expect(saved['revision'], 1);
    await expectLater(
      TrainingPlanCatalog.applyFutureRevision(
        planId: 'request-test',
        expectedRevision: 0,
        tasks: (draft.plan['tasks'] as List).cast<Map<String, dynamic>>(),
        now: DateTime(2027, 2, 1),
        completedSnapshot: {},
        trainingWeekdays: draft.trainingWeekdays,
      ),
      throwsStateError,
    );
  });
}
