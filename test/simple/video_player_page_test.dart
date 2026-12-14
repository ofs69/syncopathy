import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/custom_app_bar.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/playlist_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/platform/playback_media/playback_media.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/video_player_page.dart';
import 'package:syncopathy/web/player_layout.dart';

import '../support/fake_playback_session.dart';

class _Player extends FakePlaybackSession implements VideoPlayer {
  @override
  final Signal<PlaylistModel> currentPlaylist = signal(PlaylistModel([]));
  @override
  final Signal<double> volume = signal(50.0);
  @override
  bool get embeddedPlayer => true;
  @override
  bool get ownsPlayback => true;
  @override
  Widget buildVideoSurface() => const SizedBox(key: ValueKey('surface'));
  @override
  void setVolume(double volume) => this.volume.value = volume;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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
      final player = _Player();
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
      final battery = BatteryModel()..hasBattery.value = true;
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
        'Toggle fullscreen',
        if (kIsWeb) ...['Notifications', 'Fullscreen'],
      ]) {
        final control = find.byTooltip(label);
        expect(control.hitTestable(), findsOneWidget, reason: label);
        expect(tester.getRect(control).right, lessThanOrEqualTo(width));
      }
      if (kIsWeb) {
        expect(
          find.byIcon(Icons.open_in_browser).hitTestable(),
          findsOneWidget,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('a video without a script is playable in Simple Mode', (
    tester,
  ) async {
    syncopathySimpleMode = true;
    addTearDown(() => syncopathySimpleMode = false);
    final player = _Player();
    getIt.registerSingleton<VideoPlayer>(player);
    addTearDown(() => getIt.unregister<VideoPlayer>());
    final active = ActivePlaybackSession(player);
    final settings = SettingsModel();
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
        child: const MaterialApp(home: VideoPlayerPage()),
      ),
    );
    expect(find.text('Nothing playing'), findsOneWidget);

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
    expect(find.text('Nothing playing'), findsNothing);
    expect(find.text('Loading next…'), findsNothing);
    expect(tester.element(surface), same(original));
    expect(tester.getSize(surface).aspectRatio, closeTo(16 / 9, 0.001));
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(player.paused.value, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
