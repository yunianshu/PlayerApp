import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart'; // ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart'; // ignore: depend_on_referenced_packages

import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/services/live_pacing_coach.dart';
import 'package:runtrail/services/marathon_training_service.dart';
import 'package:runtrail/services/run_tracker.dart';

class _FakeGeo extends GeolocatorPlatform {
  final positions = StreamController<Position>.broadcast(sync: true);
  final services = StreamController<ServiceStatus>.broadcast(sync: true);
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Stream<ServiceStatus> getServiceStatusStream() => services.stream;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      positions.stream;
}

class _FakeWake extends WakelockPlusPlatformInterface {
  @override
  Future<void> toggle({required bool enable}) async {}
}

class _FakePath extends PathProviderPlatform {
  _FakePath(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocaleController.instance.pref = AppLanguage.zh;
  });

  group('Pacing milestone forecast', () {
    LivePacingSnapshot forecast(double km, double meters, int seconds) {
      final coach = LivePacingCoach(
        goal: RunPacingGoal(
          mode: PacingGoalMode.custom,
          targetKm: km,
          targetDurationSec: (km * 420).round(),
          strategy: PacingStrategy.even,
        ),
      );
      return coach.snapshot(
        distanceM: meters,
        elapsedSeconds: seconds,
        english: false,
      );
    }

    test('marathon lists four checkpoints and its exact finish', () {
      final start = forecast(42.195, 0, 0);
      expect(start.milestones.map((row) => row.distanceKm), [
        5.0,
        10.0,
        20.0,
        30.0,
        42.195,
      ]);
      expect(
        start.milestones.every(
          (r) => r.status == PacingMilestoneStatus.planned,
        ),
        isTrue,
      );
      final live = forecast(42.195, 2000, 800);
      expect(live.milestones.map((r) => r.cumulativeSeconds), [
        2000,
        4000,
        8000,
        12000,
        16878,
      ]);
      expect(live.milestones.last.isFinish, isTrue);
      expect(live.milestones.last.cumulativeSeconds, live.projectedFinishSec);
    });

    test(
      'shorter runs omit distant checkpoints and do not duplicate finish',
      () {
        expect(forecast(3, 0, 0).milestones.map((r) => r.distanceKm), [3.0]);
        expect(forecast(10, 0, 0).milestones.map((r) => r.distanceKm), [
          5.0,
          10.0,
        ]);
        final near = forecast(10, 9980, 3992);
        expect(near.milestones.last.status, PacingMilestoneStatus.predicted);
        expect(near.milestones.last.cumulativeSeconds, 4000);
        expect(near.projectedFinishSec, 4000);
        expect(near.requiredRemainingPaceSec, isNull);
      },
    );

    test('does not substitute current elapsed for missed crossing time', () {
      final rows = forecast(10, 6000, 2400).milestones;
      expect(rows.first.status, PacingMilestoneStatus.reached);
      expect(rows.first.cumulativeSeconds, isNull);
      expect(rows.last.status, PacingMilestoneStatus.predicted);
      expect(rows.last.cumulativeSeconds, 4000);
    });
  });

  group('RunPacingGoal 与负配速积分精度', () {
    test('先慢后快三段目标对称，终点计划累计秒数严格等于目标总用时', () {
      const goal = RunPacingGoal(
        mode: PacingGoalMode.custom,
        targetKm: 16,
        targetDurationSec: 16 * 360, // 1:36:00 (均速 6:00/km)
        strategy: PacingStrategy.negativeSplit,
      );
      expect(goal.isActive, isTrue);
      expect(goal.phaseTargetAtKm(1).idealSec, 372); // 前段 6:12
      expect(goal.phaseTargetAtKm(8).idealSec, 360); // 中段 6:00
      expect(goal.phaseTargetAtKm(14).idealSec, 348); // 后段 5:48
      expect(goal.plannedSecondsAtMeters(16000), closeTo(16 * 360, 1e-6));
    });

    test('PacingGoalStore 持久化与课表转换', () async {
      const custom = RunPacingGoal(
        mode: PacingGoalMode.custom,
        targetKm: 15,
        targetDurationSec: 5400,
        strategy: PacingStrategy.negativeSplit,
      );
      await PacingGoalStore.instance.save(custom);
      final loaded = await PacingGoalStore.instance.load();
      expect(loaded.mode, PacingGoalMode.custom);
      expect(loaded.targetKm, 15);
      expect(loaded.targetDurationSec, 5400);
      expect(loaded.strategy, PacingStrategy.negativeSplit);

      final fromRunTask = PacingGoalStore.goalFromTask(
        const TrainingTask(
          '2026-11-26',
          'LSD',
          '长距离有氧跑',
          18,
          '平稳有氧',
          easyPace: 350,
          slowPace: 380,
        ),
      );
      expect(fromRunTask.isActive, isTrue);
      expect(fromRunTask.strategy, PacingStrategy.zone);
      expect(fromRunTask.targetKm, 18);

      final fromRestTask = PacingGoalStore.goalFromTask(
        const TrainingTask('2026-11-27', 'REST', '恢复休息', 0, ''),
      );
      expect(fromRestTask.isActive, isFalse);
      expect(fromRestTask.planRestDay, isTrue);
    });
  });

  group('LivePacingCoach 纯本地智能分析与多次语音调度', () {
    LivePacingCoach build10kCoach() => LivePacingCoach(
      goal: const RunPacingGoal(
        mode: PacingGoalMode.custom,
        targetKm: 10,
        targetDurationSec: 3600, // 60:00 -> 6:00/km
        strategy: PacingStrategy.even,
      ),
    );

    test('起跑 350–850m 冲太快触发一次起跑防冲保护', () {
      final coach = build10kCoach();
      CoachVoiceEvent? fired;
      for (var i = 0; i < 15; i++) {
        fired = coach.feedRealtime(
          distanceM: 500,
          elapsedSeconds: 130 + i,
          currentPaceSecPerKm: 310,
          totalClimbM: 0,
          dtSeconds: 1,
          english: false,
        );
      }
      expect(fired, isNotNull);
      expect(fired!.kind, CoachVoiceKind.startSurge);
      expect(fired.text, contains('起步偏快'));
      expect(fired.text, contains('6分00秒'));

      // 首公里内不会重复轰炸第二次。
      for (var i = 0; i < 20; i++) {
        expect(
          coach.feedRealtime(
            distanceM: 700,
            elapsedSeconds: 180 + i,
            currentPaceSecPerKm: 310,
            totalClimbM: 0,
            dtSeconds: 1,
            english: false,
          ),
          isNull,
        );
      }
    });

    test('每 1 公里趋势诊断：起跑过快 -> 连续两公里掉速 -> 安全熔断保护', () {
      final coach = build10kCoach();

      final k1 = coach.onDistanceUpdated(
        distanceM: 1000,
        elapsedSeconds: 320,
        totalClimbM: 0,
        english: false,
      )!;
      expect(k1.kind, CoachVoiceKind.kilometerReview);
      expect(k1.trend, PaceTrendKind.earlySurge);
      expect(k1.text, contains('第1公里'));
      expect(k1.text, contains('前程偏快'));

      final k2 = coach.onDistanceUpdated(
        distanceM: 2000,
        elapsedSeconds: 320 + 370,
        totalClimbM: 0,
        english: false,
      )!;
      expect(k2.kmIndex, 2);
      expect(k2.text, contains('比上一公里掉速50秒'));

      final k3 = coach.onDistanceUpdated(
        distanceM: 3000,
        elapsedSeconds: 320 + 370 + 405,
        totalClimbM: 0,
        english: false,
      )!;
      expect(k3.trend, PaceTrendKind.continuousSlowdown);
      expect(k3.text, contains('连续两公里掉速'));
      expect(k3.text, contains('剩余7公里每公里稳在'));

      final k8 = coach.onDistanceUpdated(
        distanceM: 8000,
        elapsedSeconds: 54 * 60,
        totalClimbM: 0,
        english: false,
      )!;
      expect(k8.text, contains('切勿猛冲硬追'));
      final snap = coach.snapshot(
        distanceM: 8000,
        elapsedSeconds: 54 * 60,
        english: false,
      );
      expect(snap.safetyFuseActive, isTrue);
    });

    test('上坡路段降速自动识别为合理爬升，不误报掉速催促', () {
      final coach = build10kCoach();
      coach.onDistanceUpdated(
        distanceM: 1000,
        elapsedSeconds: 360,
        totalClimbM: 0,
        english: false,
      );
      final k2 = coach.onDistanceUpdated(
        distanceM: 2000,
        elapsedSeconds: 360 + 382,
        totalClimbM: 18,
        english: false,
      )!;
      expect(k2.trend, PaceTrendKind.uphillEffort);
      expect(k2.text, contains('上坡'));
    });

    test('段间偏离提醒在整公里边界 180m 内自动静默，在公里中段正常提醒', () {
      final coach = build10kCoach();
      coach.onDistanceUpdated(
        distanceM: 1000,
        elapsedSeconds: 360,
        totalClimbM: 0,
        english: false,
      );

      for (var i = 0; i < 180; i++) {
        final ev = coach.feedRealtime(
          distanceM: 1900,
          elapsedSeconds: 360 + i,
          currentPaceSecPerKm: 410,
          totalClimbM: 0,
          dtSeconds: 1,
          english: false,
        );
        expect(ev, isNull);
      }

      CoachVoiceEvent? midAlert;
      for (var i = 0; i < 20; i++) {
        midAlert ??= coach.feedRealtime(
          distanceM: 1500,
          elapsedSeconds: 550 + i,
          currentPaceSecPerKm: 415,
          totalClimbM: 0,
          dtSeconds: 1,
          english: false,
        );
      }
      expect(midAlert, isNotNull);
      expect(midAlert!.kind, CoachVoiceKind.intraKmDrift);
      expect(midAlert.text, contains('速度有所下滑'));
    });

    test('RunTracker 驱动每 1 公里教练语音回调与分段累积', () async {
      final dir = await Directory.systemTemp.createTemp('runtrail-coach-trk-');
      PathProviderPlatform.instance = _FakePath(dir.path);
      WakelockPlusPlatformInterface.instance = _FakeWake();
      final geo = _FakeGeo();
      GeolocatorPlatform.instance = geo;
      var now = DateTime(2026, 11, 26, 7, 0, 0);
      final tracker = RunTracker(now: () => now);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('runtrail/background'),
        (_) async => null,
      );
      final events = <CoachVoiceEvent>[];
      tracker.onCoachVoice = events.add;

      const goal = RunPacingGoal(
        mode: PacingGoalMode.custom,
        targetKm: 10,
        targetDurationSec: 3600,
        strategy: PacingStrategy.negativeSplit,
      );
      expect(await tracker.start(goal: goal), isTrue);

      for (var step = 0; step <= 21; step++) {
        now = DateTime(2026, 11, 26, 7, 0, 0).add(Duration(seconds: step * 18));
        geo.positions.add(
          Position(
            latitude: (step * 50) / 6371000 * 180 / math.pi,
            longitude: 0,
            altitude: 0,
            timestamp: now,
            accuracy: 5,
            altitudeAccuracy: 1,
            heading: 0,
            headingAccuracy: 0,
            speed: 2.8,
            speedAccuracy: 0.1,
          ),
        );
      }

      expect(events.length, 1);
      expect(events.single.kind, CoachVoiceKind.kilometerReview);
      expect(events.single.kmIndex, 1);
      expect(events.single.text, contains('第1公里'));
      expect(tracker.coachSnapshot?.splits.length, 1);

      await tracker.discard();
      tracker.dispose();
      await geo.positions.close();
      await geo.services.close();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      messenger.setMockMethodCallHandler(
        const MethodChannel('runtrail/background'),
        null,
      );
    });
  });
}
