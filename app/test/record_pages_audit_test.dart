import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:runtrail/core/calendar.dart';
import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/launcher_icon_controller.dart';
import 'package:runtrail/core/prefs.dart';
import 'package:runtrail/core/theme.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/data/database.dart';
import 'package:runtrail/models/run_record.dart';
import 'package:runtrail/main.dart' show HomeShell;
import 'package:runtrail/pages/body_weight_page.dart';
import 'package:runtrail/pages/detail_page.dart';
import 'package:runtrail/pages/history_page.dart';
import 'package:runtrail/pages/home_page.dart';
import 'package:runtrail/pages/manual_entry_page.dart';
import 'package:runtrail/pages/profile_page.dart';
import 'package:runtrail/pages/stats_page.dart';
import 'package:runtrail/pages/summary_page.dart';
import 'package:runtrail/services/badges.dart';
import 'package:runtrail/services/app_data.dart';
import 'package:runtrail/widgets/common.dart';
import 'package:runtrail/widgets/load_error_page.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

RunRecord _record(DateTime day, double km) => RunRecord(
  start: day,
  end: day.add(const Duration(minutes: 27)),
  distanceM: km * 1000,
  durationS: 1620,
  calories: 238,
  title: '沿湖慢跑',
);

Widget _app(Widget page, {double textScale = 1, bool reducedMotion = false}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => ThemeController()..mode = AppThemeMode.light,
        ),
        ChangeNotifierProvider.value(value: LocaleController.instance),
        ChangeNotifierProvider(
          create: (context) =>
              LauncherIconController(context.read<ThemeController>()),
        ),
      ],
      child: MaterialApp(
        theme: buildTheme(AppThemeStyle.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reducedMotion,
          ),
          child: child!,
        ),
        home: page,
      ),
    );

Future<void> _load(WidgetTester tester, {Finder? until}) async {
  // SQLite runs outside the widget test's simulated clock.
  final attempts = until == null ? 10 : 400;
  for (var i = 0; i < attempts; i++) {
    if (until != null && until.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  final db = RunDatabase.instance;
  setUpAll(() async {
    final font = FontLoader('Noto Sans SC')
      ..addFont(rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf'));
    await font.load();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('runtrail-record-pages-');
    await databaseFactory.setDatabasesPath(dir.path);
    PathProviderPlatform.instance = _TestPaths(dir.path);
    SharedPreferences.setMockInitialValues({
      'unlocked_badges': [for (final badge in badgeDefs) badge.id],
      'voice_announce_enabled': false,
    });
    Prefs.instance.voiceEnabled = false;
    await LocaleController.instance.set(AppLanguage.zh);
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  testWidgets('a failed refresh retains loaded pages and can retry', (
    tester,
  ) async {
    Future<void> waitFor(Finder finder, Widget page) async {
      await _load(tester, until: finder);
      expect(
        finder,
        findsWidgets,
        reason:
            '${page.runtimeType} — ${tester.widgetList<Text>(find.byType(Text)).map((w) => w.data).take(8)}',
      );
    }

    await tester.runAsync(() => db.insertRun(_record(DateTime.now(), 3), []));
    for (final page in <Widget>[
      const HistoryPage(),
      const HomePage(),
      const StatsPage(),
      const ProfilePage(),
    ]) {
      await tester.pumpWidget(_app(page));
      await waitFor(
        page is ProfilePage ? find.text('3.0') : find.byType(HeroCard),
        page,
      );
      expect(
        find.byType(LoadErrorPage),
        findsNothing,
        reason: 'Initial load failed for ${page.runtimeType}',
      );
      await tester.runAsync(() async {
        await (await db.db).execute('ALTER TABLE runs RENAME TO unavailable');
      });
      AppData.instance.bump();
      await waitFor(find.byType(RefreshErrorNotice), page);
      expect(
        find.byType(RefreshErrorNotice),
        findsOneWidget,
        reason: page.runtimeType.toString(),
      );
      expect(find.byType(LoadErrorPage), findsNothing);
      await tester.runAsync(() async {
        await (await db.db).execute('ALTER TABLE unavailable RENAME TO runs');
      });
      await tester.tap(find.text('重试'));
      await _load(tester);
      expect(find.byType(RefreshErrorNotice), findsNothing);
      expect(find.byType(LoadErrorPage), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('English records heading and weight action fit at 320dp and 2x', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await LocaleController.instance.set(AppLanguage.en);
    await tester.pumpWidget(_app(const HomePage(), textScale: 2));
    await _load(tester);
    final heading = find.text('Stats');
    final action = find.bySemanticsLabel('Log weight');
    final titleRect = tester.getRect(heading);
    final actionRect = tester.getRect(action);
    expect(titleRect.height, lessThan(90));
    expect(titleRect.overlaps(actionRect), isFalse);
    expect(actionRect.width, greaterThanOrEqualTo(48));
    await tester.tap(action);
    await _load(tester);
    expect(find.byType(BodyWeightPage), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'home shows statistics and the records tab opens today’s weight editor',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(const HomeShell()));
      // 首页 tab 渲染 StatsPage：问候语与品牌名。记录体重入口在统计 tab。
      final homeHeading = find.text('跑迹 RunTrail').hitTestable();
      await _load(tester, until: homeHeading);
      expect(homeHeading, findsOneWidget);
      await tester.tap(find.text('统计').last);
      final statsHeading = find.text('数据统计').hitTestable();
      await _load(tester, until: statsHeading);
      expect(statsHeading, findsOneWidget);
      await tester.tap(find.text('记录体重').hitTestable());
      await _load(tester);
      expect(find.byType(BodyWeightPage), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(TextField).hitTestable(), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a failed track query can be retried without hiding the statistics',
    (tester) async {
      final day = Calendar.day(DateTime.now());
      await tester.runAsync(() async {
        await db.insertRun(_record(day, 2), []);
        await (await db.db).execute(
          'ALTER TABLE points RENAME TO unavailable_points',
        );
      });
      await tester.pumpWidget(_app(const StatsPage()));
      await _load(tester);
      expect(find.text('跑迹 RunTrail').hitTestable(), findsOneWidget);
      final retry = find.text('重新加载个人纪录');
      await tester.scrollUntilVisible(
        retry.hitTestable(),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.runAsync(() async {
        await (await db.db).execute(
          'ALTER TABLE unavailable_points RENAME TO points',
        );
      });
      await tester.tap(retry.hitTestable());
      await _load(tester);
      expect(retry, findsNothing);
      expect(find.text('2.00 km'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('week, month and year switch the displayed mileage and count', (
    tester,
  ) async {
    final today = Calendar.day(DateTime.now());
    final runs = [
      _record(today, 7.5),
      _record(Calendar.addDays(today, -12), 3.0),
      _record(DateTime(today.year, today.month - 1, 3), 11.0),
    ];
    await tester.runAsync(() async {
      for (final run in runs) {
        await db.insertRun(run, []);
      }
    });
    await tester.pumpWidget(_app(const StatsPage()));
    await _load(tester);
    for (final (label, start) in [
      ('周', Calendar.monday(today)),
      ('月', DateTime(today.year, today.month)),
      ('年', DateTime(today.year)),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      final expected = runs.where((run) => !run.start.isBefore(start));
      final km = expected.fold(0.0, (sum, run) => sum + run.distanceKm);
      final hero = find.byType(AnimatedSwitcher).first;
      expect(
        find.descendant(of: hero, matching: find.text(km.toStringAsFixed(1))),
        findsOneWidget,
      );
      expect(
        find.descendant(of: hero, matching: find.text('${expected.length}')),
        findsOneWidget,
      );
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('history mounts visible rows and reaches the oldest entry', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final start = DateTime(now.year, now.month);
    const count = 180;
    await tester.runAsync(() async {
      final batch = (await db.db).batch();
      for (var i = 0; i < count; i++) {
        final row = _record(start.add(Duration(minutes: i)), 1).toMap();
        row['title'] = '样本跑步 $i';
        batch.insert('runs', row);
      }
      await batch.commit(noResult: true);
    });
    await tester.pumpWidget(_app(const HistoryPage()));
    await _load(tester);
    final entries = find.textContaining('样本跑步 ');
    final mounted = entries.evaluate().length;
    // Same seed, viewport and engine on both revisions.
    debugPrint('History mounted rows at first viewport: $mounted / $count');
    expect(mounted, greaterThan(0));
    expect(mounted, lessThan(35));
    await tester.dragUntilVisible(
      find.text('样本跑步 0').hitTestable(),
      find.byType(Scrollable).first,
      const Offset(0, -700),
      maxIteration: 40,
    );
    expect(find.text('样本跑步 0').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('manual date navigation, calendar selection and validation', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const ManualEntryPage()));
    await tester.tap(find.byTooltip('上一天'));
    await tester.pump();
    expect(find.widgetWithText(TextButton, '昨天'), findsOneWidget);
    await tester.tap(find.text('昨天'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('下一天'));
    await tester.pump();
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField).at(0), '23:59');
    await tester.enterText(find.byType(TextField).at(1), '30:00');
    await tester.enterText(find.byType(TextField).at(2), '5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.dragUntilVisible(
      find.text('保存'),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.tap(find.text('保存'));
    await tester.pump();
    final now = DateTime.now();
    if (now.hour != 23 || now.minute != 59) {
      expect(find.text('开始时间不能晚于现在'), findsOneWidget);
    }
  });

  testWidgets(
    'saved overnight run shows its start date, an empty route and a working exit',
    (tester) async {
      final record = _record(
        Calendar.addDays(
          DateTime.now(),
          -1,
        ).add(const Duration(hours: 23, minutes: 55)),
        .8,
      );
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      SummaryPage.fromTracker(record, [], alreadySaved: true),
                ),
              ),
              child: const Text('open'),
            ),
          ),
          reducedMotion: true,
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('昨天 23:55'), findsOneWidget);
      expect(find.text('暂无可显示的轨迹'), findsOneWidget);
      expect(find.byType(ConfettiBurst), findsNothing);
      await tester.dragUntilVisible(
        find.text('完成'),
        find.byType(ListView),
        const Offset(0, -300),
      );
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    },
  );

  testWidgets(
    'history opens the selected month, edits the run and returns via the visible back button',
    (tester) async {
      final today = DateTime.now();
      final archived = _record(DateTime(today.year, today.month - 1, 12), 5.7);
      final id = await tester.runAsync(() => db.insertRun(archived, []));
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const HistoryPage()),
              ),
              child: const Text('open history'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open history'));
      await _load(tester);
      expect(find.text('沿湖慢跑'), findsNothing);
      await tester.tap(find.byTooltip('上个月'));
      await _load(tester);
      await tester.tap(find.text('沿湖慢跑'));
      await _load(tester);
      expect(find.text('暂无可显示的轨迹'), findsOneWidget);
      expect(find.text('导出 GPX'), findsNothing);
      await tester.dragUntilVisible(
        find.text('编辑标题与备注'),
        find.byType(ListView),
        const Offset(0, -250),
      );
      await tester.tap(find.text('编辑标题与备注'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '恢复跑');
      await tester.tap(find.text('保存修改'));
      await _load(tester);
      expect((await tester.runAsync(() => db.getRun(id!)))?.title, '恢复跑');
      await tester.binding.handlePopRoute();
      await _load(tester);
      expect(find.text('恢复跑'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('open history'), findsOneWidget);
    },
  );

  testWidgets('a deleted record cannot be edited, exported or deleted again', (
    tester,
  ) async {
    final stale = _record(DateTime(2025, 1), 4.2).copyWith(id: 875);
    await tester.pumpWidget(_app(DetailPage(record: stale)));
    final missing = find.text('这条记录已不存在');
    await _load(tester, until: missing);
    expect(missing, findsOneWidget);
    expect(find.text('编辑标题与备注'), findsNothing);
    expect(find.text('删除这条记录'), findsNothing);
    expect(find.text('导出 GPX'), findsNothing);
  });

  testWidgets(
    'badges appear once on returning home from a run and wait on other tabs',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() => db.db);
      // Publish the committed record change that the shell receives after a run.
      Future<void> recordRun(RunRecord run) async {
        await tester.runAsync(() => db.insertRun(run, []));
        AppData.instance.bump();
        await _load(tester);
      }

      await tester.pumpWidget(
        _app(
          ChangeNotifierProvider(
            create: (context) =>
                LauncherIconController(context.read<ThemeController>()),
            child: const HomeShell(),
          ),
        ),
      );
      await _load(tester);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      final today = Calendar.day(DateTime.now());
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('active run')),
        ),
      );
      await _load(tester);
      final firstRun = _record(today, .9);
      await recordRun(firstRun);
      expect(find.text('active run'), findsOneWidget);
      expect(find.text('恭喜解锁新徽章'), findsNothing);
      expect(await loadStoredUnlocked(), isEmpty);
      nav.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              SummaryPage.fromTracker(firstRun, [], alreadySaved: true),
        ),
      );
      await _load(tester);
      expect(find.byType(SummaryPage), findsOneWidget);
      expect(find.text('恭喜解锁新徽章'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('完成').hitTestable(),
        300,
        scrollable: find
            .descendant(
              of: find.byType(SummaryPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('完成').hitTestable());
      await _load(tester);
      expect(find.text('首跑完成'), findsOneWidget);
      await tester.tap(find.text('收下勋章'));
      await _load(tester);
      // 回到首页 tab（StatsPage）：品牌名可见，徽章弹窗已关闭。
      expect(find.text('跑迹 RunTrail').hitTestable(), findsOneWidget);
      expect(find.text('恭喜解锁新徽章'), findsNothing);
      await tester.tap(find.text('课程').last);
      await _load(tester);
      await recordRun(_record(today.add(const Duration(hours: 2)), 5.1));
      expect(find.text('跑步课程'), findsOneWidget);
      expect(find.text('恭喜解锁新徽章'), findsNothing);
      expect(await loadStoredUnlocked(), isNot(contains('single_5')));
      await tester.tap(find.text('我的').last);
      await _load(tester);
      expect(find.text('恭喜解锁新徽章'), findsNothing);
      expect(await loadStoredUnlocked(), isNot(contains('single_5')));
      await tester.tap(find.text('统计').last);
      await _load(tester);
      expect(find.text('首个 5 公里'), findsOneWidget);
      expect(
        await loadStoredUnlocked(),
        containsAll(['first_run', 'single_5']),
      );
      await tester.tap(find.text('收下勋章'));
      await _load(tester);
      expect(nav.canPop(), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'six record screens scroll without overflow on a narrow large-text display',
    (tester) async {
      tester.view.physicalSize = const Size(320, 650);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final run = _record(Calendar.day(DateTime.now()), .9);
      final id = await tester.runAsync(() => db.insertRun(run, []));
      final layoutErrors = <String>[];
      for (final language in [AppLanguage.zh, AppLanguage.en]) {
        await LocaleController.instance.set(language);
        for (final page in <Widget>[
          const HomePage(),
          const HistoryPage(),
          const StatsPage(),
          DetailPage(record: run.copyWith(id: id)),
          SummaryPage.fromTracker(run, [], alreadySaved: true),
          const ManualEntryPage(),
        ]) {
          await tester.pumpWidget(
            _app(page, textScale: 1.6, reducedMotion: true),
          );
          await _load(tester);
          final viewport = page is HistoryPage
              ? find.byType(CustomScrollView)
              : find.byType(ListView);
          expect(
            viewport,
            findsOneWidget,
            reason: '${page.runtimeType}/$language',
          );
          final scroll = tester
              .state<ScrollableState>(
                find
                    .descendant(of: viewport, matching: find.byType(Scrollable))
                    .first,
              )
              .position;
          for (
            var i = 0;
            i < 12 && scroll.pixels < scroll.maxScrollExtent;
            i++
          ) {
            scroll.jumpTo(
              (scroll.pixels + 420).clamp(0, scroll.maxScrollExtent),
            );
            await tester.pump();
          }
          final error = tester.takeException();
          if (error != null) {
            layoutErrors.add('${page.runtimeType}/$language: $error');
          }
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }
      expect(layoutErrors, isEmpty);
    },
  );
}
