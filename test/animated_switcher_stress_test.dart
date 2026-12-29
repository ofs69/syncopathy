import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/media_library/media_thumbnail.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/syncopathy.dart';

import 'support/fake_video_player.dart';
import 'support/player_harness.dart';
import 'support/widget_stress.dart';

Future<MediaThumbnailController> showThumbnail(
  WidgetTester tester,
  FakeVideoPlayer player,
) async {
  getIt.registerSingleton<VideoPlayer>(player);
  addTearDown(() => getIt.unregister<VideoPlayer>());
  final controller = MediaThumbnailController();
  addTearDown(controller.dispose);
  // An empty hash skips the disk cache. A previous failure skips FFmpeg.
  final media = MediaFile(
    name: 'clip',
    mediaPath: 'clip.mp4',
    fileHash: '',
    fileNotFound: false,
    playCount: 0,
    thumbnailGenerationFailed: true,
  );
  await tester.pumpWidget(
    MaterialApp(
      home: MediaThumbnail(controller: controller, media: media),
    ),
  );
  await tester.pump();
  expect(find.byIcon(Icons.movie), findsOneWidget);
  return controller;
}

void main() {
  stressWidgets('connection changes during toolbar fades', (run) async {
    final app = PlayerHarness();
    await app.show(run.tester, const SizedBox());
    expect(find.text('Connected'), findsOneWidget);
    for (var i = 0; i < 10; i++) {
      final success = run.random.nextBool();
      await run.step('scan', () {
        app.backend.connected.value = false;
        app.backend.isConnecting.value = true;
      }, waitMs: i < 2 ? 40 : run.nextDelay(200));
      expect(find.text('Scanning…'), findsWidgets);
      await run.step('scan result $success', () {
        app.backend.isConnecting.value = false;
        app.backend.connected.value = success;
      }, waitMs: i < 2 ? 20 : run.nextDelay(200));
      expect(find.text(success ? 'Connected' : 'Disconnected'), findsWidgets);
    }
    await run.tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Scanning…'), findsNothing);
    expect(
      find
          .text(app.backend.connected.value ? 'Connected' : 'Disconnected')
          .hitTestable(),
      findsOneWidget,
    );
    await run.tester.pumpWidget(const SizedBox.shrink());
  });

  stressWidgets('thumbnail queue alternates between busy and idle', (
    run,
  ) async {
    final count = ValueNotifier(0);
    addTearDown(count.dispose);
    await run.tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<int>(
          valueListenable: count,
          builder: (_, value, _) => ThumbnailStatus(count: value),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      final jobs = 1 + run.random.nextInt(50);
      await run.step(
        'enqueue $jobs',
        () {
          count.value = jobs;
        },
        waitMs: i == 0
            ? 150
            : i == 1
            ? 30
            : run.nextDelay(300),
      );
      expect(find.text('$jobs'), findsWidgets);
      await run.step('drain', () {
        count.value = 0;
      }, waitMs: i < 2 ? 20 : run.nextDelay(300));
    }
    await run.tester.pump(const Duration(milliseconds: 350));
    expect(find.byTooltip('Generating thumbnails…'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  stressWidgets('thumbnail retries overlap the previous fade', (run) async {
    final player = FakeVideoPlayer();
    final controller = await showThumbnail(run.tester, player);
    for (var i = 0; i < 6; i++) {
      final shot = Completer<Uint8List?>();
      player.capture = () => shot.future;
      // Loading becomes visible only after a 200ms grace period.
      await run.step(
        'capture',
        controller.currentFrameAsThumbnail,
        waitMs: 201,
      );
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      await run.elapse(i < 2 ? 40 : run.nextDelay(500));
      await run.step(
        'no frame',
        () => shot.complete(null),
        waitMs: i < 2 ? 20 : run.nextDelay(500),
      );
    }
    await run.tester.pump(const Duration(milliseconds: 550));
    expect(find.byIcon(Icons.movie), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a late capture cannot cancel a newer loading indicator', (
    tester,
  ) async {
    final player = FakeVideoPlayer();
    final controller = await showThumbnail(tester, player);
    final old = Completer<Uint8List?>();
    final latest = Completer<Uint8List?>();
    player.capture = () => old.future;
    controller.currentFrameAsThumbnail();
    await tester.pump();
    player.capture = () => latest.future;
    controller.currentFrameAsThumbnail();
    await tester.pump();
    old.complete(null);
    await tester.pump(const Duration(milliseconds: 201));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    latest.complete(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a late capture cannot replace a newer thumbnail', (
    tester,
  ) async {
    final player = FakeVideoPlayer();
    final controller = await showThumbnail(tester, player);
    final old = Completer<Uint8List?>();
    player.capture = () => old.future;
    controller.currentFrameAsThumbnail();
    await tester.pump();
    final pixel = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    player.capture = () async => pixel;
    controller.currentFrameAsThumbnail();
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    old.complete(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.movie), findsNothing);
  });
}
