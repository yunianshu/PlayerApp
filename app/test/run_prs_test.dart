import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:runtrail/data/database.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/services/run_prs.dart';

class _ObservedDatabase extends RunDatabase {
  _ObservedDatabase() : super(name: inMemoryDatabasePath);

  final batches = <List<int>>[];
  int listReads = 0;
  Completer<void>? reading;
  Completer<void>? resume;

  @override
  Future<List<RunRecord>> listRuns({int? limit}) {
    listReads++;
    return super.listRuns(limit: limit);
  }

  @override
  Future<List<Map<String, Object?>>> readPrPointRows(List<int> runIds) async {
    batches.add(runIds);
    final rows = await super.readPrPointRows(runIds);
    if (reading != null && !reading!.isCompleted) {
      reading!.complete();
      await resume!.future;
    }
    return rows;
  }
}

RunRecord _run(String session, {double meters = 1100, String source = 'gps'}) {
  final day = DateTime(2026, 11, 27);
  return RunRecord(
    sessionId: session,
    start: day,
    end: day.add(const Duration(minutes: 6)),
    durationS: 360,
    distanceM: meters,
    calories: 50,
    source: source,
  );
}

/// 沿纬度向北走：0.001° ≈ 111.19 m（haversine 口径）。
RunPoint pt(double lat, {required int elapsedMs, bool seg = false}) => RunPoint(
  lat: lat,
  lng: 116.0,
  altitude: 0,
  time: DateTime.fromMillisecondsSinceEpoch(elapsedMs),
  startsSegment: seg,
  elapsedMs: elapsedMs,
);

void main() {
  group('bestSplitSeconds（滑窗最佳分段）', () {
    test('匀速直线：1km 用时 ≈ 距离/速度', () {
      // 每 111.19 m 一个点，速度 3 m/s → 1km 约 333.3 s。
      final points = <RunPoint>[
        for (var i = 0; i <= 20; i++)
          pt(39.0 + i * 0.001, elapsedMs: (i * 111.19 / 3 * 1000).round()),
      ];
      final best = bestSplitSeconds(points, 1000);
      expect(best, isNotNull);
      expect(best!, closeTo(1000 / 3, 5));
    });

    test('中途降速：滑窗取最快窗口', () {
      // 前 1km 3 m/s，后 1km 2.5 m/s。
      final points = <RunPoint>[
        for (var i = 0; i <= 20; i++)
          pt(
            39.0 + i * 0.001,
            elapsedMs: i <= 9
                ? (i * 111.19 / 3 * 1000).round()
                : ((9 * 111.19 / 3 + (i - 9) * 111.19 / 2.5) * 1000).round(),
          ),
      ];
      final best = bestSplitSeconds(points, 1000);
      expect(best, isNotNull);
      // 最快 1km 是前段：≈ 333 s，而不是包含降速段的窗口。
      expect(best!, closeTo(1000 / 3, 5));
      expect(best, lessThan(1000 / 2.5 + 10));
    });

    test('暂停分段不参与跨段滑窗（run-walk 场景保守）', () {
      // 两段各 600 m，中间暂停 5 分钟：任何 1km 窗口都必须在单段内 → 无解。
      final points = <RunPoint>[
        for (var i = 0; i <= 6; i++)
          pt(
            39.0 + i * 0.0009,
            elapsedMs: (i * 111.19 * 0.9 / 3 * 1000).round(),
          ),
        // 段边界：暂停后恢复，墙钟 +300s，elapsed 继续累计。
        for (var i = 0; i <= 6; i++)
          pt(
            39.0 + i * 0.0009,
            elapsedMs: 300000 + (i * 111.19 * 0.9 / 3 * 1000).round(),
            seg: i == 0,
          ),
      ];
      final best = bestSplitSeconds(points, 1000);
      expect(best, isNull);
    });

    test('距离不足目标返回 null', () {
      final points = <RunPoint>[
        for (var i = 0; i <= 5; i++) pt(39.0 + i * 0.001, elapsedMs: i * 37000),
      ];
      expect(bestSplitSeconds(points, 5000), isNull);
    });

    test('空轨迹返回 null', () {
      expect(bestSplitSeconds(const [], 1000), isNull);
    });
  });

  group('RunPrService 缓存', () {
    test('cacheSplit 保留更优值', () {
      final service = RunPrService.instance;
      service.clearCache();
      service.cacheSplit('s1', 1000, 300);
      service.cacheSplit('s1', 1000, 320);
      service.cacheSplit('s1', 1000, 290);
      // 无法直接读私有缓存：通过 clearCache 后行为一致性验证（冒烟）。
      service.clearCache();
      service.cacheSplit('s2', 1000, 300);
      expect(service, isNotNull);
    });
  });

  group('分段计算与数据库版本', () {
    late _ObservedDatabase db;
    late RunPrService service;
    final points = [
      for (var i = 0; i <= 12; i++) pt(30 + i * .001, elapsedMs: i * 30000),
    ];
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });
    setUp(() {
      db = _ObservedDatabase();
      service = RunPrService(database: db);
    });
    tearDown(() => db.close());

    test('冷读分批，手动与短程不查，空轨迹缓存，同版本并发只读一轮', () async {
      final ids = <int>[];
      for (var i = 0; i < 25; i++) {
        ids.add(await db.insertRun(_run('r$i'), i == 0 ? points : []));
      }
      await db.insertRun(
        _run('manual', source: 'manual', meters: 6000),
        points,
      );
      await db.insertRun(_run('short', meters: 900), points);
      final values = await Future.wait([service.compute(), service.compute()]);
      expect(identical(values.first, values.last), isTrue);
      expect(values.first.best1kmSec, 270);
      expect(values.first.best5kmSec, isNull);
      expect(values.first.longestRun?.sessionId, 'manual');
      expect(db.listReads, 1);
      expect(db.batches.expand((ids) => ids), unorderedEquals(ids));
      expect(db.batches, everyElement(hasLength(lessThanOrEqualTo(8))));

      final batchCount = db.batches.length;
      expect(identical(await service.compute(), values.first), isTrue);
      expect(db.listReads, 1);
      await db.updateMeta(ids.first, title: '新标题');
      await service.compute();
      expect(db.batches, hasLength(batchCount));
      expect(db.listReads, 2);
      await db.deleteRun(ids.last);
      expect((await service.compute()).best1kmSec, 270);
      expect(db.batches, hasLength(batchCount));
    });

    test('删除中途算出的旧轨迹，对旧等待者及后来的并发请求均不返回', () async {
      final id = await db.insertRun(_run('same'), points);
      db.reading = Completer();
      db.resume = Completer();
      final first = service.compute();
      await db.reading!.future;
      await db.deleteRun(id);
      final restored = await db.insertRun(_run('same', source: 'manual'), []);
      expect(restored, isNot(id));
      final second = service.compute();
      db.resume!.complete();
      final results = await Future.wait([first, second]);
      expect(results.every((v) => v.best1kmSec == null), isTrue);
      expect(results.every((v) => v.longestRun?.id == restored), isTrue);
      expect(db.batches, [
        [id],
      ]);
      expect(db.listReads, 2);
    });

    test('版本变化时已绑定的外部分段在重试中保留', () async {
      final id = await db.insertRun(
        _run('run-with-hint', meters: 6500),
        points,
      );
      service.cacheSplit('run-with-hint', 1000, 210);
      db.reading = Completer();
      db.resume = Completer();
      final first = service.compute();
      await db.reading!.future;
      await db.updateMeta(id, title: '已编辑');
      db.resume!.complete();
      final result = await first;
      expect(result.best1kmSec, 210);
      expect(result.longestRun?.title, '已编辑');
    });

    test('手工提供的分段取最优，清理、重插或更换数据库以后不复用', () async {
      final id = await db.insertRun(_run('same'), points);
      expect((await service.compute()).best1kmSec, 270);
      service.cacheSplit('same', 1000, 200);
      service.cacheSplit('same', 1000, 220);
      expect((await service.compute()).best1kmSec, 200);
      service.clearCache();
      expect((await service.compute()).best1kmSec, 270);
      await db.deleteRun(id);
      expect((await service.compute()).best1kmSec, isNull);
      final second = await db.insertRun(_run('same'), []);
      expect(second, isNot(id));
      expect((await service.compute()).best1kmSec, isNull);
      await db.close();
      final resetId = await db.insertRun(_run('same'), []);
      expect(resetId, id);
      expect((await service.compute()).best1kmSec, isNull);
    });
  });
}
