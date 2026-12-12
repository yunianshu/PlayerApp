import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:runtrail/core/calendar.dart';
import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/data/database.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/pages/detail_page.dart';
import 'package:runtrail/pages/home_page.dart';
import 'package:runtrail/pages/summary_page.dart';
import 'package:runtrail/services/run_draft.dart';

RunPoint _pt(double meters, int seconds, {DateTime? start}) => RunPoint(
  lat: meters / 6371000 * 180 / math.pi,
  lng: 0,
  altitude: 0,
  time: (start ?? DateTime(2026, 9, 25, 8)).add(Duration(seconds: seconds)),
);

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

Widget _app(Widget page) => MultiProvider(
  providers: [
    ChangeNotifierProvider(create: (_) => ThemeController()),
    ChangeNotifierProvider.value(value: LocaleController.instance),
  ],
  child: MaterialApp(home: page),
);

Future<void> _waitForText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  for (var i = 0; i < 200 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
  expect(finder, findsOneWidget);
}

void main() {
  test('不足两个点返回空', () {
    expect(splitsOf(const []), isEmpty);
    expect(splitsOf([_pt(0, 0)]), isEmpty);
  });

  test('跨多个整公里后，尾段按实际距离换算速度与配速', () {
    final splits = splitsOf([_pt(0, 0), _pt(2000, 720), _pt(2400, 840)]);
    expect(splits.map((s) => s.kmIndex), [1, 2, 3]);
    expect(splits.take(2).map((s) => s.distanceM), [1000, 1000]);
    final tail = splits.last;
    expect(tail.distanceM, closeTo(400, 1e-6));
    expect(tail.seconds, closeTo(120, 1e-6));
    expect(tail.speedKmh, closeTo(12, 1e-6));
    expect(tail.paceSecPerKm, closeTo(300, 1e-6));
    expect(RunSplit.fastestFullKmPace(splits), closeTo(360, 1e-6));
  });

  test('全程不足一公里也有分段，恰好整公里没有多余尾段', () {
    final short = splitsOf([_pt(0, 0), _pt(400, 120)]);
    expect(short.single.distanceM, closeTo(400, 1e-6));
    expect(RunSplit.fastestFullKmPace(short), isNull);
    final exact = splitsOf([_pt(0, 0), _pt(1000, 360)]);
    expect(exact.single.isFullKm, isTrue);
    expect(exact.single.speedKmh, closeTo(10, 1e-6));
  });

  test('零距离或零用时不产生分段', () {
    expect(splitsOf([_pt(0, 0), _pt(0, 600), _pt(400, 600)]), isEmpty);
  });

  testWidgets('中断的短跑在保存前后均显示速度和里程，全程平均速度取记录总量', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1000);
    addTearDown(tester.view.reset);
    final start = Calendar.day(DateTime.now());
    // 两分钟跑完 400 米，运动计时在第三分钟结束。
    final draft = RunDraft(
      start: start,
      end: start.add(const Duration(minutes: 3)),
      distanceM: 400,
      elapsedMs: const Duration(minutes: 3).inMilliseconds,
      climbM: 0,
      points: [
        _pt(0, 0, start: start),
        _pt(400, 120, start: start),
      ],
    );
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({'voice_announce_enabled': false});
    final db = RunDatabase.instance;
    final dir = (await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('runtrail-short-run-');
      PathProviderPlatform.instance = _TestPaths(dir.path);
      await databaseFactory.setDatabasesPath(dir.path);
      await RunDraft.save(draft);
      return dir;
    }))!;
    addTearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });

    await tester.pumpWidget(_app(const HomePage()));
    await _waitForText(tester, '平均速度 8.0 km/h');
    expect(find.text('0.40 km · 03:00'), findsOneWidget);
    expect(find.text('0.0'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _waitForText(tester, '0.4');
    expect(find.text('有一次未保存的跑步'), findsNothing);
    final saved = await tester.runAsync(
      () async => (await db.listRuns()).single,
    );
    for (final page in [
      SummaryPage.fromTracker(draft.record, draft.points, alreadySaved: true),
      DetailPage(record: saved!),
    ]) {
      await tester.pumpWidget(_app(page));
      await _waitForText(tester, '末段 400 m');
      expect(find.text('12.0 km/h'), findsOneWidget);
      expect(find.text("5'00\"/km"), findsOneWidget);
      expect(find.text("7'30\""), findsOneWidget);
      if (page is DetailPage) expect(find.text('8.0 km/h'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
