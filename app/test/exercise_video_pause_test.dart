import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrail/widgets/exercise_video.dart';
// The video plugin exposes its test backend through its platform interface.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _VideoBackend extends VideoPlayerPlatform {
  final calls = <String>[];
  final events = StreamController<VideoEvent>();

  @override
  Future<void> init() async {}
  @override
  Future<int> create(DataSource dataSource) async => 1;
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    events.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 10),
        size: const Size(20, 20),
      ),
    );
    return events.stream;
  }

  @override
  Future<void> play(int playerId) async => calls.add('play');
  @override
  Future<void> pause(int playerId) async => calls.add('pause');
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<Duration> getPosition(int playerId) async =>
      const Duration(milliseconds: 200);
  @override
  Future<void> dispose(int playerId) async {
    calls.add('dispose');
    await events.close();
  }

  @override
  Widget buildView(int playerId) => const SizedBox(key: Key('decoded-video'));
}

void main() {
  testWidgets(
    'pausing while loading holds the still; resume plays and pause freezes the decoded frame',
    (tester) async {
      final platform = VideoPlayerPlatform.instance;
      final backend = _VideoBackend();
      VideoPlayerPlatform.instance = backend;
      addTearDown(() => VideoPlayerPlatform.instance = platform);
      Widget video(bool paused) => MaterialApp(
        home: ExerciseVideo(
          anim: ExerciseAnim.jogInPlace,
          paused: paused,
          fallbackImage: const Text('still'),
        ),
      );

      await tester.pumpWidget(video(true));
      await tester.pump(const Duration(seconds: 10));
      expect(backend.calls, isNot(contains('play')));
      expect(find.text('still'), findsOneWidget);
      await tester.pumpWidget(video(false));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(backend.calls, contains('play'));
      expect(find.byKey(const Key('decoded-video')), findsOneWidget);
      final plays = backend.calls.where((call) => call == 'play').length;
      await tester.pumpWidget(video(true));
      await tester.pump(const Duration(seconds: 10));
      expect(backend.calls.last, 'pause');
      expect(backend.calls.where((call) => call == 'play').length, plays);
      expect(find.byKey(const Key('decoded-video')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      // The platform stream's cancellation crosses the widget test's fake zone.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(backend.calls.last, 'dispose');
    },
  );
}
