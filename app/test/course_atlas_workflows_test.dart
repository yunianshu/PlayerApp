import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:runtrail/core/i18n.dart';
import 'package:runtrail/core/prefs.dart';
import 'package:runtrail/core/theme_controller.dart';
import 'package:runtrail/pages/course_page.dart';
import 'package:runtrail/pages/courses_page.dart';
import 'package:runtrail/services/courses.dart';
import 'package:runtrail/widgets/exercise_video.dart';

import 'theme_catalog_workflows_test.dart'
    show loadCatalogFonts, openThemePage, tapVisible;

const _sourcePhotos = {
  '跑前热身': [
    'assets/exercises/course_jog_in_place.webp',
    'assets/exercises/course_jumping_jack.webp',
    'assets/exercises/course_lunge_twist.webp',
  ],
  '跑后拉伸': [
    'assets/exercises/bend_left_hamstring_stretch.png',
    'assets/exercises/left_quad_stretch.png',
    'assets/exercises/wall_left_glute_stretch.png',
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadCatalogFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Prefs.instance.voiceEnabled = false;
    LocaleController.instance.pref = AppLanguage.zh;
  });
  tearDown(() => LocaleController.instance.pref = AppLanguage.system);

  test(
    'all six demonstration previews decode from the packaged assets',
    () async {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      for (final name in _sourcePhotos.values.expand((names) => names)) {
        expect(manifest.listAssets(), contains(name));
        final bytes = await rootBundle.load(name);
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        final image = (await codec.getNextFrame()).image;
        expect(image.width, greaterThanOrEqualTo(100), reason: name);
        expect(image.height, greaterThanOrEqualTo(100), reason: name);
        image.dispose();
        codec.dispose();
      }
    },
  );

  testWidgets(
    'all six warm-up moves retain the framing of their source clip on a narrow screen',
    (tester) async {
      await openThemePage(tester, AppThemeStyle.alpine, const CoursesPage());
      await tapVisible(tester, find.text(warmupCourse.title));
      await tapVisible(tester, find.text('暂停'));
      final stage = find.byKey(const Key('course-atlas-stage'));
      for (var index = 0; index < warmupCourse.steps.length; index++) {
        final step = warmupCourse.steps[index];
        expect(find.text(step.name), findsOneWidget);
        final video = tester.widget<ExerciseVideo>(
          find.descendant(of: stage, matching: find.byType(ExerciseVideo)),
        );
        final poster = video.fallbackImage as Image;
        final asset = (poster.image as AssetImage).assetName;
        expect(asset, step.anim!.warmupPhoto);
        expect(poster.fit, BoxFit.contain);
        expect((await rootBundle.load(asset)).lengthInBytes, greaterThan(0));
        await tapVisible(
          tester,
          find.byTooltip(
            index + 1 == warmupCourse.steps.length ? '完成' : '下一个动作',
          ),
        );
      }
      expect(find.text('热身完成！'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final style in AppThemeStyle.values) {
    if (style.index >= AppThemeStyle.alpine.index) {
      testWidgets(
        '${style.name} shows at least 144dp of the English demonstration at 320dp / 200%',
        (tester) async {
          LocaleController.instance.pref = AppLanguage.en;
          tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
          await openThemePage(tester, style, const CoursesPage());
          await tapVisible(tester, find.text(stretchCourse.title.tr));
          final stage = find.byKey(const Key('course-atlas-stage'));
          final raw = find.descendant(
            of: stage,
            matching: find.byType(RawImage),
          );
          for (var attempt = 0; attempt < 20; attempt++) {
            if (raw.evaluate().isNotEmpty &&
                tester.renderObject<RenderImage>(raw).image != null) {
              break;
            }
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump();
          }
          final render = tester.renderObject<RenderImage>(raw);
          final source = render.image!;
          final intrinsic = Size(
            source.width.toDouble(),
            source.height.toDouble(),
          );
          expect(render.fit, BoxFit.contain);
          final fitted = applyBoxFit(render.fit!, intrinsic, render.size);
          expect(fitted.source, intrinsic);
          final destination = Alignment.center.inscribe(
            fitted.destination,
            tester.getRect(raw),
          );
          final scroll = find
              .ancestor(of: raw, matching: find.byType(SingleChildScrollView))
              .first;
          final visible = destination
              .intersect(tester.getRect(scroll))
              .intersect(const Rect.fromLTRB(0, 24, 320, 592));
          debugPrint(
            'English 320dp ${style.name} visible photograph: ${visible.height.toStringAsFixed(1)}dp; photo=$destination scroll=${tester.getRect(scroll)} visible=$visible',
          );
          expect(visible.height, greaterThanOrEqualTo(144));
          expect(visible.height, closeTo(destination.height, .01));
          expect(visible.width, closeTo(destination.width, .01));
          expect(find.text('Pause').hitTestable(), findsOneWidget);
          expect(find.text('Left'), findsOneWidget);
          expect(find.bySemanticsLabel('Left side'), findsOneWidget);
          await tapVisible(tester, find.text('Pause'));
          expect(find.text('Resume').hitTestable(), findsOneWidget);
          final nextMove = find.bySemanticsLabel('Next move');
          expect(
            tester
                .getSemantics(nextMove)
                .getSemanticsData()
                .hasAction(ui.SemanticsAction.tap),
            isTrue,
          );
          await tapVisible(tester, nextMove);
          expect(find.text('Right'), findsOneWidget);
          expect(find.bySemanticsLabel('Right side'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
    for (final viewport in [const Size(320, 640), const Size(390, 844)]) {
      final atlas = style.index >= AppThemeStyle.alpine.index;
      final width = viewport.width.toInt();
      testWidgets('${style.name} catalog and playback at ${width}dp', (
        tester,
      ) async {
        await openThemePage(
          tester,
          style,
          const CoursesPage(),
          viewport: viewport,
          textScale: width == 320 ? 2 : 1,
        );
        for (final course in [warmupCourse, stretchCourse]) {
          final card = find.byKey(ValueKey(course.title));
          final label = course == warmupCourse
              ? '6 个动作 · 03:20'
              : '10 个动作 · 04:00';
          expect(
            find.descendant(of: card, matching: find.text(course.title)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: card, matching: find.text(label)),
            findsOneWidget,
          );
          final strip = find.descendant(
            of: card,
            matching: find.byKey(ValueKey('course-atlas-${course.title}')),
          );
          final photos = find.descendant(
            of: card,
            matching: find.byType(Image),
          );
          if (atlas) {
            expect(strip, findsOneWidget);
            final images = find.descendant(
              of: strip,
              matching: find.byType(Image),
            );
            expect(images, findsNWidgets(3));
            final shown = tester.widgetList<Image>(images);
            expect(
              shown.map((image) => (image.image as AssetImage).assetName),
              orderedEquals(_sourcePhotos[course.title]!),
            );
            expect(shown.every((image) => image.fit == BoxFit.contain), isTrue);
            final boxes = List.generate(
              3,
              (index) => tester.getRect(images.at(index)),
            );
            expect(boxes[0].top, closeTo(boxes[2].top, .5));
            expect(boxes[0].right, lessThanOrEqualTo(boxes[1].left));
            expect(boxes[1].right, lessThanOrEqualTo(boxes[2].left));
            await tester.ensureVisible(find.text(course.title));
            final node = tester.getSemantics(card);
            expect(node.label, contains(course.title));
            expect(node.label, contains(label));
            expect(node.hint, contains('开始课程'));
            expect(
              node.getSemanticsData().hasAction(ui.SemanticsAction.tap),
              isTrue,
            );
          } else {
            expect(strip, findsNothing);
            expect(photos, findsOneWidget);
            expect(tester.widget<Image>(photos).fit, BoxFit.cover);
          }
        }

        await tapVisible(tester, find.text(stretchCourse.title));
        expect(find.byType(CoursePage), findsOneWidget);
        final stage = find.byKey(const Key('course-atlas-stage'));
        if (atlas) {
          expect(stage, findsOneWidget);
          expect(
            find.byKey(const Key('course-atlas-position')),
            findsOneWidget,
          );
          expect(find.text('暂停').hitTestable(), findsOneWidget);
          final position = find.byKey(const Key('course-atlas-position'));
          final heading = tester.widget<Text>(position).data!;
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: position, matching: find.byType(RichText)),
          );
          final spans = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: heading.length),
            boxHeightStyle: ui.BoxHeightStyle.max,
          );
          expect(spans.map((box) => box.top).toSet(), hasLength(1));
          final remaining = find.byKey(const Key('course-remaining'));
          int seconds() => int.parse(tester.widget<Text>(remaining).data!);
          int start = seconds();
          await tester.pump(const Duration(seconds: 2));
          expect(seconds(), lessThan(start));
          await tapVisible(tester, find.text('暂停'));
          final pausedAt = seconds();
          await tester.pump(const Duration(seconds: 5));
          expect(seconds(), pausedAt);
          expect(find.text('继续'), findsOneWidget);

          void expectStep(int index) {
            final step = stretchCourse.steps[index];
            expect(
              tester
                  .widget<Text>(find.byKey(const Key('course-step-heading')))
                  .data,
              contains(step.name),
            );
            final video = tester.widget<ExerciseVideo>(
              find.descendant(of: stage, matching: find.byType(ExerciseVideo)),
            );
            expect(video.anim, step.anim);
            expect(video.paused, isTrue);
            final image = tester.widget<Image>(
              find.descendant(
                of: stage,
                matching: find.byWidgetPredicate(
                  (w) =>
                      w is Image &&
                      w.image is AssetImage &&
                      (w.image as AssetImage).assetName == step.anim!.assetName,
                ),
              ),
            );
            expect(image.fit, BoxFit.contain);
            expect(tester.getSize(stage).shortestSide, greaterThan(100));
            expect(find.text(index == 0 ? '左侧动作' : '右侧动作'), findsOneWidget);
          }

          expectStep(0);
          await tapVisible(tester, find.byTooltip('下一个动作'));
          expectStep(1);
          await tapVisible(tester, find.byTooltip('上一个动作'));
          expectStep(0);
          await tapVisible(tester, find.text('继续'));
          final resumedAt = seconds();
          await tester.pump(const Duration(seconds: 2));
          expect(seconds(), lessThan(resumedAt));
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          final dialog = find.byType(AlertDialog);
          expect(dialog, findsOneWidget);
          await tapVisible(
            tester,
            find.descendant(of: dialog, matching: find.text('继续课程')),
          );
          expect(find.byType(CoursePage), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tapVisible(
            tester,
            find.descendant(of: dialog, matching: find.text('结束')),
          );
          await tester.pumpAndSettle();
          expect(find.byType(CoursesPage), findsOneWidget);
          expect(find.byType(CoursePage), findsNothing);
        } else {
          expect(stage, findsNothing);
          expect(
            find.byKey(const Key('course-countdown-ring')),
            findsOneWidget,
          );
          expect(find.byTooltip('暂停'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      });
    }
  }
}
