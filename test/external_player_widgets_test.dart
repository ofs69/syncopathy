import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_media_resolver.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/external_player/playing_from_button.dart';
import 'package:syncopathy/heresphere/heresphere_controller.dart';
import 'package:syncopathy/heresphere/heresphere_library.dart';
import 'package:syncopathy/heresphere/heresphere_status.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';
import 'package:syncopathy/videoframevr/videoframevr_settings_card.dart';
import 'package:syncopathy/videoframevr/videoframevr_status.dart';

import 'support/fake_playback_session.dart';
import 'support/fake_videoframevr.dart';

class _EmptyLibrary extends Fake implements HereSphereLibrary {
  @override
  List<HereSphereEntry> allEntries() => const [];
}

void main() {
  late FakeVideoFrameVr headset;
  late SettingsModel settings;
  late ActivePlaybackSession active;
  late ExternalPlayerCoordinator coordinator;
  late VideoFrameVrController controller;

  /// Everything here talks over a real socket, which the fake clock of a widget
  /// test would leave hanging.
  Future<void> setUpHeadset(WidgetTester tester) async {
    settings = SettingsModel();
    active = ActivePlaybackSession(FakePlaybackSession());
    coordinator = ExternalPlayerCoordinator(active);
    final clip = MediaFile(
      name: 'Clip',
      mediaPath: r'Q:\media\clip.mp4',
      fileHash: 'clip',
      playCount: 0,
      fileNotFound: false,
    );
    await tester.runAsync(() async {
      headset = await FakeVideoFrameVr.start();
      controller = VideoFrameVrController(
        settings,
        coordinator: coordinator,
        resolveMedia: ExternalMediaResolver(
          byHash: (_) => null,
          allMedia: () => [clip],
        ).byResource,
        library: signal([clip]),
        port: headset.port,
      );
    });
    getIt.registerSingleton<VideoFrameVrController>(controller);
    addTearDown(() => getIt.unregister<VideoFrameVrController>());
  }

  Future<void> tearDownHeadset(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await controller.dispose();
      await headset.stop();
    });
  }

  Future<void> show(WidgetTester tester, Widget child) async {
    // As narrow as the settings page gets, so an overflow fails the test.
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider.value(value: settings),
          Provider.value(value: controller),
        ],
        child: MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
  }

  Future<void> until(
    WidgetTester tester,
    bool Function() condition,
    String what,
  ) async {
    await tester.runAsync(() => eventually(condition, what));
    await tester.pump();
  }

  testWidgets('the settings card goes from off to following', (tester) async {
    await setUpHeadset(tester);
    await show(tester, const VideoFrameVrSettingsBody());
    expect(find.byType(TextFormField), findsNothing);

    await tester.tap(find.text('Follow VideoFrameVR'));
    await tester.pump();
    expect(settings.videoFrameVrEnabled.value, isTrue);
    expect(find.textContaining('Play funscripts on a device'), findsOneWidget);

    headset.open('/videos/unknown.mp4');
    await tester.runAsync(() async {
      await tester.enterText(find.byType(TextFormField), '127.0.0.1');
    });
    await until(
      tester,
      () => controller.session.loadedPath.value.isNotEmpty,
      'told what is playing',
    );
    expect(find.textContaining('"unknown.mp4" matches no'), findsOneWidget);

    headset.open('/videos/clip.mp4');
    await until(
      tester,
      () => controller.externalPlaybackActive.value,
      'following',
    );
    expect(find.text("Following VideoFrameVR's clock."), findsOneWidget);

    await tester.tap(find.text('Let Syncopathy control VideoFrameVR'));
    expect(controller.session.supports(PlaybackCapability.seek), isTrue);
    await tearDownHeadset(tester);
  });

  Widget playingFrom([HereSphereController? hereSphere]) => PlayingFromButton(
    activeSession: active,
    coordinator: coordinator,
    players: [
      if (hereSphere != null) hereSphereEntry(hereSphere, settings),
      videoFrameVrEntry(controller, settings),
    ],
  );

  /// The players on the open menu, in order, and which of them is in charge.
  List<(String, bool)> listed(WidgetTester tester) => [
    for (final row in tester.widgetList<RadioMenuButton<PlaybackSession>>(
      find.byType(RadioMenuButton<PlaybackSession>),
    ))
      (row.value.sessionName, row.value == row.groupValue),
  ];

  Future<void> toggleMenu(WidgetTester tester) async {
    await tester.tap(find.byType(IconButton));
    // Not until it settles: with a video playing, the position on the menu
    // never does.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('the app bar says what is playing, and switches', (tester) async {
    await setUpHeadset(tester);
    await show(tester, playingFrom());
    // Nothing to choose from while no headset is switched on.
    expect(find.byType(IconButton), findsNothing);

    settings.videoFrameVrEnabled.value = true;
    await tester.pump();
    expect(
      find.byTooltip('Playing from this PC\nVideoFrameVR: No address set'),
      findsOneWidget,
    );
    expect(find.text('!'), findsOneWidget);

    await tester.runAsync(() async {
      settings.videoFrameVrHost.value = '127.0.0.1';
    });
    await until(tester, () => controller.remote.healthy.value, 'connected');
    expect(find.text('!'), findsNothing);
    await toggleMenu(tester);
    expect(listed(tester), [('the player', true), ('VideoFrameVR', false)]);
    expect(find.text('Connected. Nothing is playing yet.'), findsOneWidget);
    // Nothing is open there, so there is nothing to switch to.
    await tester.tap(find.text('VideoFrameVR'));
    await tester.pumpAndSettle();
    expect(listed(tester), hasLength(2));
    await toggleMenu(tester);

    headset.open('/videos/clip.mp4', playing: false);
    await until(
      tester,
      () => controller.externalPlaybackActive.value,
      'following',
    );
    expect(
      find.byTooltip('Playing from VideoFrameVR\nVideoFrameVR: Paused'),
      findsOneWidget,
    );
    await toggleMenu(tester);
    expect(listed(tester), [('the player', false), ('VideoFrameVR', true)]);
    expect(find.text('Clip'), findsOneWidget);
    expect(find.text('00:00 / 10:00'), findsOneWidget);

    await tester.tap(find.text('This PC'));
    await tester.pumpAndSettle();
    expect(controller.externalPlaybackActive.value, isFalse);
    expect(find.byType(RadioMenuButton<PlaybackSession>), findsNothing);
    await toggleMenu(tester);
    expect(find.text('Has a video open'), findsOneWidget);
    await tester.tap(find.text('VideoFrameVR'));
    await tester.pumpAndSettle();
    expect(controller.externalPlaybackActive.value, isTrue);

    headset.open('/videos/clip.mp4');
    await until(
      tester,
      () => !controller.session.paused.value,
      'told that it plays',
    );
    expect(
      find.byTooltip(RegExp('VideoFrameVR: Playing and driving the device')),
      findsOneWidget,
    );

    await tester.runAsync(headset.stop);
    await until(tester, () => !controller.remote.healthy.value, 'lost');
    expect(
      find.byTooltip(RegExp('Stopped responding — the device is stopped')),
      findsOneWidget,
    );
    expect(find.text('!'), findsOneWidget);
    await tearDownHeadset(tester);
  });

  testWidgets('with two headsets on, each speaks for itself', (tester) async {
    await setUpHeadset(tester);
    settings.hereSphereBindAddress.value = '127.0.0.1';
    settings.hereSpherePort.value = 0;
    late HereSphereController hereSphere;
    await tester.runAsync(() async {
      hereSphere = HereSphereController(
        settings,
        _EmptyLibrary(),
        coordinator: coordinator,
        resolveMedia: (id, _) => id == null
            ? null
            : MediaFile(
                name: id,
                mediaPath: '/media/$id.mp4',
                fileHash: id,
                playCount: 0,
                fileNotFound: false,
              ),
      );
      settings.hereSphereEnabled.value = true;
      settings.videoFrameVrEnabled.value = true;
      settings.videoFrameVrHost.value = '127.0.0.1';
    });
    headset.open('/videos/clip.mp4');
    await show(tester, playingFrom(hereSphere));
    await until(
      tester,
      () =>
          hereSphere.server.isRunning &&
          controller.externalPlaybackActive.value &&
          !controller.session.paused.value,
      'following, and serving',
    );

    // HereSphere's fault gets the mark, though VideoFrameVR is doing fine.
    expect(find.text('!'), findsOneWidget);
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: find.byType(IconButton),
              matching: find.byType(Icon),
            ),
          )
          .icon,
      Icons.filter_frames,
    );
    await toggleMenu(tester);
    expect(listed(tester), [
      ('the player', false),
      ('HereSphere', false),
      ('VideoFrameVR', true),
    ]);
    expect(
      find.text('No password set, so no headset can sign in'),
      findsOneWidget,
    );
    expect(find.text('0 signed-in devices'), findsOneWidget);
    await toggleMenu(tester);

    settings.hereSpherePasswordHash.value = 'set';
    hereSphere.session.reportOpened(id: 'other');
    await tester.pump();
    expect(
      find.byTooltip(RegExp('HereSphere: Has a video open, but its position')),
      findsOneWidget,
    );
    hereSphere.session.setChannelHealthy(true);
    await tester.pump();
    expect(
      find.byTooltip(RegExp(r'HereSphere: Has a video open$', multiLine: true)),
      findsOneWidget,
    );

    await tearDownHeadset(tester);
    await tester.runAsync(hereSphere.dispose);
  });
}
