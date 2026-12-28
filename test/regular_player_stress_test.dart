import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncopathy/fullscreen_video_page.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/manual_controls.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/persistence/entities/funscript_file.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';

import 'support/hsp_rig.dart' show mediaNamed;
import 'support/player_harness.dart';
import 'support/widget_stress.dart';

MediaFile _video(String name) {
  final file = FunscriptFile(
    path: '$name.funscript',
    averageSpeed: 100,
    averageMin: 10,
    averageMax: 90,
    isScriptToken: false,
    fileNotFound: false,
    funscriptHash: name,
  );
  return mediaNamed(name)..funscripts.add(file);
}

Funscript _script(String path) => Funscript(
  filePath: path,
  json: FunscriptJson(
    actions: [
      FunscriptAction(at: 0, pos: 10),
      FunscriptAction(at: 500, pos: 90),
      FunscriptAction(at: 1000, pos: 10),
    ],
  ),
);

void main() {
  final surface = find.byKey(const ValueKey('surface'));
  final loading = find.text('Loading next…');
  final empty = find.text('Nothing playing');

  stressWidgets('regular playlist survives interrupted switches', (run) async {
    final tester = run.tester;
    final app = PlayerHarness(loadFunscript: (path) async => _script(path));
    final player = app.player;
    final videos = [_video('First'), _video('Second'), _video('Third')];
    await app.showApp(tester);
    final original = tester.element(surface);
    expect(empty, findsOneWidget);

    await run.step(
      'open',
      () => player.openMultipleVideos(videos),
      waitMs: 550,
    );
    expect(loading, findsOneWidget);
    expect(empty, findsNothing);
    var index = 0;
    for (var i = 0; i < 10; i++) {
      // Start with two overlapping round trips before varying the timing.
      final next = run.random.nextBool();
      final button = next ? 'Next' : 'Previous';
      await run.step('duration ready', () {
        player.duration.value = 120;
      }, waitMs: i < 2 ? 30 : run.nextDelay(500));
      expect(app.model.currentlyOpen.value?.media, same(videos[index]));
      expect(
        app.model.currentlyOpen.value?.funscript.filePath,
        '${videos[index].name}.funscript',
      );
      expect(find.text(videos[index].name), findsWidgets);
      if (i > 1 && run.random.nextBool()) {
        await run.step(
          'manual',
          app.model.takeManualControl,
          waitMs: run.nextDelay(200),
        );
        expect(find.byType(ManualPanel), findsOneWidget);
        await run.step(
          'script',
          app.model.returnToScript,
          waitMs: run.nextDelay(200),
        );
        expect(find.byType(ManualPanel), findsNothing);
      }
      await run.step(
        button,
        () => tester.tap(find.byTooltip(button)),
        waitMs: i < 2 ? 60 : run.nextDelay(500),
      );
      index = (index + (next ? 1 : -1)) % videos.length;
      expect(find.text('${index + 1} / 3'), findsOneWidget);
      expect(app.model.currentlyOpen.value, isNull);
      expect(loading, findsWidgets);
      expect(empty, findsNothing);
      expect(tester.element(surface), same(original));
    }

    await run.step('finish', () {
      player.duration.value = 120;
    }, waitMs: 550);
    expect(loading, findsNothing);
    expect(find.text(videos[index].name), findsOneWidget);
    await run.step(
      'close',
      () => tester.tap(find.byTooltip('Close Playlist')),
      waitMs: 550,
    );
    expect(empty, findsOneWidget);
    expect(loading, findsNothing);
    expect(find.byTooltip('Next'), findsNothing);
    expect(tester.element(surface), same(original));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('late scripts cannot reopen skipped or closed videos', (
    tester,
  ) async {
    final pending = <String, Completer<Funscript>>{};
    final app = PlayerHarness(
      loadFunscript: (path) {
        final load = Completer<Funscript>();
        pending[path] = load;
        return load.future;
      },
    );
    await app.showApp(tester);
    await app.player.openMultipleVideos([
      _video('First'),
      _video('Second'),
      _video('Third'),
    ]);
    app.player.duration.value = 120;
    await tester.pump();
    await tester.tap(find.byTooltip('Next'));
    app.player.duration.value = 120;
    pending['Second.funscript']!.complete(_script('Second.funscript'));
    await tester.pump();
    pending['First.funscript']!.complete(_script('First.funscript'));
    await tester.pump(const Duration(milliseconds: 550));
    expect(app.model.currentlyOpen.value?.media.name, 'Second');
    expect(find.text('Second'), findsOneWidget);
    expect(loading, findsNothing);

    await tester.tap(find.byTooltip('Next'));
    app.player.duration.value = 120;
    await tester.pump();
    expect(loading, findsOneWidget);
    await app.player.closeMedia();
    await tester.pump();
    pending['Third.funscript']!.complete(_script('Third.funscript'));
    await tester.pump(const Duration(milliseconds: 550));
    expect(app.model.currentlyOpen.value, isNull);
    expect(empty, findsOneWidget);
    expect(loading, findsNothing);
    expect(find.text('Third'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tabs and fullscreen can change during loading', (tester) async {
    final fullscreen = <bool>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('window_manager'),
      (call) async {
        if (call.method == 'setFullScreen') {
          fullscreen.add(call.arguments['isFullScreen'] as bool);
        }
        return null;
      },
    );
    final app = PlayerHarness(loadFunscript: (path) async => _script(path));
    await app.showApp(tester);
    final original = tester.element(surface);
    await app.player.openMultipleVideos([_video('First'), _video('Second')]);
    await tester.pump();
    await tester.tap(find.text('Manual'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byTooltip('Next'));
    await tester.pump();
    await tester.tap(find.text('Video Player'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(activePageIndex.value, playerPageIndex);
    expect(loading, findsOneWidget);
    await tester.tap(find.byTooltip('Toggle fullscreen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byType(FullscreenVideoPage), findsOneWidget);
    app.player.duration.value = 120;
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(fullscreen, [true, false]);
    expect(find.byType(FullscreenVideoPage), findsNothing);
    expect(loading, findsNothing);
    expect(find.text('Second'), findsOneWidget);
    expect(tester.element(surface), same(original));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
