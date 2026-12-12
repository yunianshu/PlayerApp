import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/widgets/run_start_confirmation.dart';

const reviewStatePages = {
  'weekly-goal': 'profile',
  'voice-settings': 'profile',
  'pace-reminder': 'profile',
  'language-menu': 'profile',
  'diagnostic-log': 'profile',
  'weight-editor': 'weight',
  'record-editor': 'detail',
  'delete-confirmation': 'detail',
  'poster-preview': 'detail',
  'invalid-manual-entry': 'manual',
  'empty-month': 'history',
  'screen-lock': 'running',
  'warmup-confirmation': 'home',
};

Future<void> openReviewState(WidgetTester tester, String scene) async {
  final row = {
    'weekly-goal': '每周目标',
    'voice-settings': '语音播报',
    'pace-reminder': '配速提醒',
    'language-menu': '语言',
    'diagnostic-log': '诊断日志',
    'record-editor': '编辑标题与备注',
    'delete-confirmation': '删除这条记录',
    'invalid-manual-entry': '保存',
  }[scene];
  if (row != null) {
    final control = find.text(row.tr).hitTestable();
    final scroll = find.byType(ListView).last;
    for (var i = 0; i < 30 && control.evaluate().isEmpty; i++) {
      await tester.drag(scroll, const Offset(0, -230));
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(control, findsWidgets, reason: scene);
    await tester.tap(control.first);
  } else {
    switch (scene) {
      case 'weight-editor':
        final add = find.byKey(const Key('weight-add'));
        await tester.scrollUntilVisible(add, 180, scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(add);
        await tester.pump();
        await tester.tap(add.hitTestable());
      case 'poster-preview':
        await tester.tap(find.byTooltip('分享成绩海报'.tr));
      case 'empty-month':
        await tester.tap(find.byTooltip('上个月'.tr));
      case 'screen-lock':
        await tester.tap(find.byIcon(Icons.lock_open_rounded));
      case 'warmup-confirmation':
        unawaited(
          showRunStartConfirmation(tester.element(find.byType(Scaffold).last)),
        );
      default:
        throw ArgumentError.value(scene);
    }
  }
  // Give SQLite and platform-channel futures a real event loop, while allowing
  // the live course/record timers to continue under the widget test clock.
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 35)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  switch (scene) {
    case 'screen-lock':
      expect(find.text('长按解锁'.tr), findsOneWidget);
    case 'poster-preview':
      expect(find.text('分享图片'.tr), findsOneWidget);
    case 'invalid-manual-entry':
      expect(find.text('请输入有效时长，如 30:00 或 90'.tr), findsOneWidget);
    case 'empty-month':
      expect(
        find.textContaining(
          LocaleController.instance.isEnglish ? 'No runs in' : '没有跑步记录',
        ),
        findsOneWidget,
      );
    default:
      expect(find.byType(AlertDialog), findsOneWidget);
  }
}
