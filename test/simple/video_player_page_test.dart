import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:syncopathy/custom_app_bar.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/manual_controls.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/playlist_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/simple/file_status.dart';
import 'package:syncopathy/simple/simple_mode/simple_file_loader.dart';
import 'package:syncopathy/simple/simple_mode/simple_mode.dart';
import 'package:syncopathy/video_player_page.dart';
import 'package:syncopathy/web/player_layout.dart';

import '../support/fake_video_player.dart';

void main() {
  testWidgets('web fullscreen keeps one player through Escape and Back', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WebPlayerLayout(
          builder: (context, fullscreen) => Scaffold(
            appBar: fullscreen ? null : AppBar(title: const Text('Player')),
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    const TogglePlayerFullscreen().dispatch(context),
                child: const Text('Toggle'),
              ),
            ),
          ),
        ),
      ),
    );
    final toggle = find.text('Toggle');
    final original = tester.element(toggle);
    for (final exit in ['button', 'escape', 'back']) {
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('Player'), findsNothing);
      expect(tester.element(toggle), same(original));
      switch (exit) {
        case 'button':
          await tester.tap(toggle);
        case 'escape':
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        case 'back':
          await tester.binding.handlePopRoute();
      }
      await tester.pumpAndSettle();
      expect(find.text('Player'), findsOneWidget);
      expect(tester.element(toggle), same(original));
    }
  });

  for (final width in [320.0, 375.0, 600.0]) {
    testWidgets('player controls fit at width $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 785));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      syncopathySimpleMode = true;
      addTearDown(() => syncopathySimpleMode = false);
      final player = FakeVideoPlayer();
      player.currentMedia.value = buildSimpleModeMediaFile(
        'a long title.webm',
        'clip',
      );
      player.duration.value = 7200;
      player.capabilities.value = {PlaybackCapability.playPause};
      getIt.registerSingleton<VideoPlayer>(player);
      addTearDown(() => getIt.unregister<VideoPlayer>());
      final active = ActivePlaybackSession(player);
      final settings = SettingsModel();
      final battery = BatteryModel()
        ..power.value = (
          level: 100,
          charging: false,
          warning: false,
          details: 'Battery 100%',
        );
      final model = PlayerModel(
        settings,
        TimesourceModel.fromSession(active.session),
        active.session,
        battery,
      );
      addTearDown(model.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<VideoPlayer>.value(value: player),
            Provider.value(value: active),
            Provider.value(value: settings),
            Provider.value(value: model),
            Provider.value(value: battery),
            ChangeNotifierProvider(create: (_) => AlertManager()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              appBar: kIsWeb ? CustomAppBar(widgetTitle: 'Player') : null,
              body: VideoPlayerPage(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull);
      for (final label in [
        'Play',
        'Mute',
        'Show settings',
        kIsWeb ? 'Expand video' : 'Toggle fullscreen',
        if (kIsWeb) ...['File actions', 'Notifications', 'Browser fullscreen'],
      ]) {
        final control = find.byTooltip(label);
        expect(control.hitTestable(), findsOneWidget, reason: label);
        expect(tester.getRect(control).right, lessThanOrEqualTo(width));
      }
      if (width == 600) {
        expect(
          tester.getCenter(find.byTooltip('Play')).dy,
          tester.getCenter(find.byTooltip('Mute')).dy,
        );
      }
      // Manual control adds a panel, a switch and a chip to all of this.
      model.takeManualControl();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull);
      final start = find.byType(ManualRunButton);
      expect(start.hitTestable(), findsOneWidget);
      expect(tester.getRect(start).left, greaterThanOrEqualTo(0));
      expect(tester.getRect(start).right, lessThanOrEqualTo(width));
      model.returnToScript();
      await tester.pump(const Duration(milliseconds: 350));
      if (kIsWeb) {
        expect(
          find.byIcon(Icons.open_in_browser).hitTestable(),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('File actions'));
        await tester.pumpAndSettle();
        final item = tester.getRect(
          find.widgetWithText(MenuItemButton, 'Close media'),
        );
        expect(item.top, greaterThan(kToolbarHeight));
        expect(item.left, greaterThanOrEqualTo(8));
        expect(item.right, lessThanOrEqualTo(width - 8));
        expect(item.height, greaterThanOrEqualTo(48));
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('a video without a script is playable in Simple Mode', (
    tester,
  ) async {
    syncopathySimpleMode = true;
    addTearDown(() => syncopathySimpleMode = false);
    final player = FakeVideoPlayer();
    getIt.registerSingleton<VideoPlayer>(player);
    addTearDown(() => getIt.unregister<VideoPlayer>());
    final active = ActivePlaybackSession(player);
    final settings = SettingsModel()..embeddedVideoPlayer.value = true;
    final model = PlayerModel(
      settings,
      TimesourceModel.fromSession(active.session),
      active.session,
      BatteryModel(),
    );
    addTearDown(model.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<VideoPlayer>.value(value: player),
          Provider.value(value: active),
          Provider.value(value: settings),
          Provider.value(value: model),
        ],
        child: MaterialApp(
          home: WebPlayerLayout(
            builder: (_, expanded) => Scaffold(
              appBar: expanded
                  ? null
                  : AppBar(actions: const [SimpleFileMenu()]),
              body: const VideoPlayerPage(),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Open your media'), findsOneWidget);

    expect(
      find
          .descendant(
            of: find.byType(SimpleEmptyPlayer),
            matching: find.text('Open files'),
          )
          .hitTestable(),
      findsOneWidget,
    );
    final script = SimpleFile(
      'track.funscript',
      'blob:opaque',
      null,
      () async => '{"actions":[{"at":0,"pos":20},{"at":500,"pos":90}]}',
    );
    await SimpleMode.loader.openFiles(model, [script]);
    await tester.pump();
    expect(find.text('Waiting for media'), findsOneWidget);
    expect(find.text('track.funscript'), findsOneWidget);
    await tester.tap(find.text('Unload script'));
    await tester.pump();
    expect(model.simpleModeFunscript.value, isNull);
    final surface = find.byKey(const ValueKey('surface'));
    final original = tester.element(surface);
    player.currentPlaylist.value = PlaylistModel([
      PlaylistItem(0, 'clip.webm', true),
    ]);
    player.currentMedia.value = buildSimpleModeMediaFile(
      'clip.webm',
      'clip.webm',
    );
    player.duration.value = 12;
    player.videoWidth.value = 480;
    player.videoHeight.value = 270;
    player.capabilities.value = {PlaybackCapability.playPause};
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Open your media'), findsNothing);
    expect(find.text('Loading next…'), findsNothing);
    expect(tester.element(surface), same(original));
    // File actions belong to the app bar, even while controls are visible.
    final bounds = tester.getRect(surface);
    expect(bounds.size, const Size(800, 450));
    final menu = find.byTooltip('File actions');
    expect(tester.getRect(menu).bottom, lessThanOrEqualTo(bounds.top));
    expect(find.text('No script loaded'), findsNothing);
    expect(find.text('clip.webm'), findsNothing);
    expect(player.paused.value, isTrue);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 250));
    expect(menu.hitTestable(), findsOneWidget);
    expect(tester.getRect(surface), bounds);
    await tester.tapAt(bounds.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('clip.webm'), findsNothing);
    expect(tester.getRect(surface), bounds);
    await SimpleMode.loader.openFiles(model, [script]);
    await tester.pump();
    expect(find.text('track.funscript'), findsNothing);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('track.funscript'), findsOneWidget);
    expect(find.text('clip.webm'), findsOneWidget);
    final first = tester.getRect(
      find.widgetWithText(MenuItemButton, 'Unload script'),
    );
    final second = tester.getRect(
      find.widgetWithText(MenuItemButton, 'Close media'),
    );
    expect(
      first.right,
      closeTo(tester.getRect(find.byType(SimpleFileMenu)).right - 12, 1),
    );
    expect(first.left, second.left);
    expect(second.top, greaterThanOrEqualTo(first.bottom));
    expect(
      tester.getRect(find.text('clip.webm')).right,
      lessThanOrEqualTo(second.right - 12),
    );
    await tester.tap(find.text('Unload script'));
    await tester.pumpAndSettle();
    expect(model.currentlyOpen.value, isNull);
    expect(player.currentMedia.value?.name, 'clip.webm');
    expect(find.text('No script loaded'), findsNothing);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(player.paused.value, isFalse);
    if (kIsWeb) {
      await tester.tap(find.byTooltip('Expand video'));
      await tester.pump();
      expect(find.byTooltip('Exit expanded view'), findsOneWidget);
      expect(menu, findsNothing);
      await player.closeMedia();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byTooltip('Exit expanded view'));
      await tester.pump();
      expect(find.byTooltip('Exit expanded view'), findsNothing);
      player.currentMedia.value = buildSimpleModeMediaFile(
        'clip.webm',
        'clip.webm',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Unload script'), findsNothing);
    await tester.tap(find.text('Close media'));
    await tester.pumpAndSettle();
    expect(player.currentMedia.value, isNull);
    expect(find.text('Open your media'), findsOneWidget);
    expect(menu, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  Future<FakeVideoPlayer> showPlayingVideo(WidgetTester tester) async {
    syncopathySimpleMode = true;
    addTearDown(() => syncopathySimpleMode = false);
    final player = FakeVideoPlayer();
    player.currentMedia.value = buildSimpleModeMediaFile('clip.webm', 'clip');
    player.duration.value = 12;
    player.capabilities.value = {PlaybackCapability.playPause};
    getIt.registerSingleton<VideoPlayer>(player);
    addTearDown(() => getIt.unregister<VideoPlayer>());
    final active = ActivePlaybackSession(player);
    final settings = SettingsModel()..embeddedVideoPlayer.value = true;
    final model = PlayerModel(
      settings,
      TimesourceModel.fromSession(active.session),
      active.session,
      BatteryModel(),
    );
    addTearDown(model.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<VideoPlayer>.value(value: player),
          Provider.value(value: active),
          Provider.value(value: settings),
          Provider.value(value: model),
        ],
        child: const MaterialApp(home: Scaffold(body: VideoPlayerPage())),
      ),
    );
    return player;
  }

  testWidgets('rapid video switches can overlap overlay fades', (tester) async {
    final player = await showPlayingVideo(tester);
    final surface = find.byKey(const ValueKey('surface'));
    final original = tester.element(surface);

    // Start the next switch while both previous states are still fading out.
    for (final (name, delay) in [('second.webm', 150), ('third.webm', 50)]) {
      await player.closeMedia();
      await tester.pump();
      await tester.pump(Duration(milliseconds: delay));
      expect(find.byType(SimpleEmptyPlayer), findsWidgets);

      player.currentMedia.value = buildSimpleModeMediaFile(name, name);
      player.duration.value = 12;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
    }

    await tester.pumpAndSettle();
    expect(find.byType(SimpleEmptyPlayer), findsNothing);
    expect(tester.element(surface), same(original));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('hidden controls stay usable by screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    final player = await showPlayingVideo(tester);
    final play = find.byTooltip('Play');
    Future<void> waitOutHideDelay() async {
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 250));
    }

    await waitOutHideDelay();
    // Out of sight and out of the mouse's way...
    expect(play.hitTestable(), findsNothing);
    // ...but a screen reader still reaches the controls and can press them.
    final node = tester.getSemantics(play);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(tester.getSemantics(find.bySemanticsLabel('Volume')), isNotNull);
    expect(player.paused.value, isTrue);
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pump();
    expect(player.paused.value, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    handle.dispose();
  });
}
