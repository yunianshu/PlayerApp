import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/prefs.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/pages/course_page.dart';
import 'package:runtrail/pages/courses_page.dart';
import 'package:runtrail/main.dart';
import 'package:runtrail/widgets/settings_sheets.dart';
import 'package:runtrail/services/tts_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.instance.load();
  });

  Widget wrap(Widget page) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ThemeController()),
      ChangeNotifierProvider.value(value: LocaleController.instance),
    ],
    child: MaterialApp(home: page),
  );

  testWidgets(
    'tab arrival preserves the page and stops hidden tickers, including reduced motion',
    (tester) async {
      final reduced = ValueNotifier(false);
      addTearDown(reduced.dispose);
      await tester.pumpWidget(
        wrap(
          ValueListenableBuilder<bool>(
            valueListenable: reduced,
            builder: (context, disabled, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(disableAnimations: disabled),
              child: child!,
            ),
            child: const HomeShell(),
          ),
        ),
      );
      expect(find.bySemanticsLabel('开始跑步'), findsOneWidget);
      await tester.tap(find.text('课程'));
      await tester.pump();
      final page = tester.element(find.byType(CoursesPage));
      final fade = find
          .ancestor(
            of: find.byType(CoursesPage),
            matching: find.byType(FadeTransition),
          )
          .first;
      expect(tester.widget<FadeTransition>(fade).opacity.value, lessThan(1));
      await tester.pump(const Duration(milliseconds: 220));
      expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
      await tester.tap(find.text('首页'));
      await tester.pump();
      // The shared application also supports HarmonyOS Flutter 3.22.
      // ignore: deprecated_member_use
      expect(TickerMode.of(page), isFalse);
      reduced.value = true;
      await tester.pump();
      await tester.tap(find.text('课程'));
      await tester.pump();
      expect(tester.element(find.byType(CoursesPage)), same(page));
      // ignore: deprecated_member_use
      expect(TickerMode.of(page), isTrue);
      expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'both course cards report exact duration and accept an edge tap',
    (tester) async {
      await tester.pumpWidget(wrap(const CoursesPage()));
      expect(find.text('6 个动作 · 03:20'), findsOneWidget);
      expect(find.text('10 个动作 · 04:00'), findsOneWidget);
      final card = tester.getRect(find.byKey(const ValueKey('跑前热身')));
      await tester.tapAt(Offset(card.left + 4, card.center.dy));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(CoursePage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 15));
    },
  );

  testWidgets(
    'voice settings can be saved on a short display and reopened with the new values',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(540, 340);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showVoiceSettingsDialog(context),
                child: const Text('settings'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('启用语音播报'));
      await tester.tap(find.text('启用语音播报'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(Prefs.instance.voiceEnabled, isFalse);
      await tester.tap(find.text('settings'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'closing a cold voice preview cancels speech and ignores repeated taps',
    (tester) async {
      const channel = MethodChannel('runtrail/tts');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final init = Completer<bool>();
      final calls = <String>[];
      TtsService.resetForTest();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'init') return init.future;
        return call.method == 'speak' ? true : null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        TtsService.resetForTest();
      });
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showVoiceSettingsDialog(context),
                child: const Text('settings'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('settings'));
      await tester.pumpAndSettle();
      final preview = find.text('试听');
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pump();
      await tester.tap(preview);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      init.complete(true);
      await tester.pump();
      expect(calls, ['init', 'stop']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pace settings validate input, save the target and can turn it off',
    (tester) async {
      Prefs.instance.voiceEnabled = false;
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showPaceTargetDialog(context),
                child: const Text('settings'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'bad');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('格式无效，请输入如 5:30'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '5:30');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(Prefs.instance.paceTargetSecPerKm, 330);
      await tester.tap(find.text('settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(Prefs.instance.paceTargetSecPerKm, 0);
    },
  );
}
