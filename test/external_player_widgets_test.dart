import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_media_resolver.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/external_player/playing_from_button.dart';
import 'package:syncopathy/heresphere/heresphere_controller.dart';
import 'package:syncopathy/external_player/library/published_library.dart';
import 'package:syncopathy/heresphere/heresphere_mode.dart';
import 'package:syncopathy/heresphere/heresphere_settings_card.dart';
import 'package:syncopathy/heresphere/heresphere_status.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';
import 'package:syncopathy/videoframevr/videoframevr_settings_card.dart';
import 'package:syncopathy/videoframevr/videoframevr_status.dart';

import 'support/fake_library.dart';
import 'support/fake_library_browser.dart';
import 'support/fake_playback_session.dart';
import 'support/fake_videoframevr.dart';

void main() {
  late FakeVideoFrameVr headset;
  late MediaFile clip;
  late SettingsModel settings;
  late ActivePlaybackSession active;
  late ExternalPlayerCoordinator coordinator;
  late VideoFrameVrController controller;

  /// Everything here talks over a real socket, which the fake clock of a widget
  /// test would leave hanging.
  Future<void> setUpHeadset(WidgetTester tester) async {
    settings = SettingsModel()
      ..videoFrameVrBindAddress.value = '127.0.0.1'
      ..videoFrameVrPort.value = 0;
    active = ActivePlaybackSession(FakePlaybackSession());
    coordinator = ExternalPlayerCoordinator(active);
    clip = MediaFile(
      name: 'Clip',
      mediaPath: p.absolute('clip.mp4'),
      fileHash: 'clip',
      playCount: 0,
      fileNotFound: false,
    );
    await tester.runAsync(() async {
      headset = await FakeVideoFrameVr.start();
      controller = VideoFrameVrController(
        settings,
        FakeLibrary({
          'clip': LibraryEntry(
            id: 'clip',
            title: 'Clip',
            mediaPath: clip.mediaPath,
          ),
        }),
        coordinator: coordinator,
        resolveMedia: ExternalMediaResolver(
          byHash: (_) => null,
          allMedia: () => [clip],
        ).byPath,
        media: signal([clip]),
        remotePort: headset.port,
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

  /// The user opens the library in VideoFrameVR.
  Future<void> openLibrary(WidgetTester tester) async {
    await until(tester, () => controller.server.isRunning, 'serving');
    await tester.runAsync(() async {
      final browser = FakeLibraryBrowser(controller.urlFor('127.0.0.1'));
      await browser.sync();
      browser.close();
    });
    await until(tester, () => controller.remote.healthy.value, 'connected');
  }

  /// A HereSphere server of its own, on a port nobody else is using.
  Future<HereSphereController> setUpHereSphere(WidgetTester tester) async {
    settings.hereSphereBindAddress.value = '127.0.0.1';
    settings.hereSpherePort.value = 0;
    late HereSphereController hereSphere;
    await tester.runAsync(() async {
      hereSphere = HereSphereController(
        settings,
        FakeLibrary({}),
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
    });
    return hereSphere;
  }

  testWidgets('the settings card goes from off to following', (tester) async {
    await setUpHeadset(tester);
    await show(tester, const VideoFrameVrSettingsBody());
    expect(find.byTooltip('Copy'), findsNothing);

    // Switched on for the first time, it opens on what there is to do.
    await tester.runAsync(() => tester.tap(find.text('Use VideoFrameVR')));
    await tester.pump();
    expect(settings.videoFrameVrEnabled.value, isTrue);
    await until(tester, () => controller.server.isRunning, 'serving');
    expect(
      find.text('Waiting for a headset to open the library'),
      findsOneWidget,
    );
    expect(find.textContaining('Play funscripts on a device'), findsOneWidget);
    expect(find.text(controller.urlFor('127.0.0.1')), findsOneWidget);
    expect(find.textContaining('None has yet.'), findsOneWidget);

    await openLibrary(tester);
    expect(find.text('Connected. Nothing is playing yet.'), findsOneWidget);
    expect(find.textContaining('Using 127.0.0.1'), findsOneWidget);

    headset.open('/videos/clip.mp4');
    await until(
      tester,
      () => controller.session.loadedPath.value.isNotEmpty,
      'told what is playing',
    );
    expect(find.textContaining('is not from this library'), findsOneWidget);
    expect(
      find.textContaining('opened from the Syncopathy library'),
      findsOneWidget,
    );

    headset.open(clip.mediaPath);
    await until(
      tester,
      () =>
          controller.externalPlaybackActive.value &&
          !controller.session.paused.value,
      'following',
    );
    expect(find.text('Playing and driving the device'), findsOneWidget);

    final control = find.text('Let Syncopathy control VideoFrameVR');
    await tester.ensureVisible(control);
    // A list takes no taps while it scrolls.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(control);
    expect(controller.session.supports(PlaybackCapability.seek), isTrue);

    // Once set up, only the status is left in sight.
    await show(tester, const SizedBox.shrink());
    await show(tester, const VideoFrameVrSettingsBody());
    expect(find.byTooltip('Copy'), findsNothing);
    expect(find.text('Playing and driving the device'), findsOneWidget);
    await tester.tap(find.text('Show setup'));
    await tester.pump();
    expect(find.byTooltip('Copy'), findsOneWidget);
    await tearDownHeadset(tester);
  });

  testWidgets('a new address is only made when it is meant', (tester) async {
    await setUpHeadset(tester);
    await show(tester, const VideoFrameVrSettingsBody());
    await tester.runAsync(() => tester.tap(find.text('Use VideoFrameVR')));
    await until(tester, () => controller.server.isRunning, 'serving');
    final before = settings.videoFrameVrAccessCode.value;

    Future<void> answer(String choice) async {
      // Not on the test's own clock, which what follows would be left on.
      await tester.runAsync(() => tester.tap(find.text('Make a new address')));
      await tester.pumpAndSettle();
      expect(find.textContaining('stops working at once'), findsOneWidget);
      await tester.runAsync(
        () => tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(choice),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await answer('Cancel');
    expect(settings.videoFrameVrAccessCode.value, before);
    await answer('Make a new address');
    final after = settings.videoFrameVrAccessCode.value;
    await until(tester, () => controller.server.isRunning, 'serving again');
    expect(after, isNot(before));
    expect(find.textContaining('/$after'), findsOneWidget);
    expect(find.textContaining('/$before'), findsNothing);
    await tearDownHeadset(tester);
  });

  testWidgets('both players are set up in the same order', (tester) async {
    await setUpHeadset(tester);
    final hereSphere = await setUpHereSphere(tester);
    await tester.runAsync(() async => settings.hereSphereEnabled.value = true);
    await tester.runAsync(
      () async => settings.videoFrameVrEnabled.value = true,
    );
    await until(
      tester,
      () => hereSphere.server.isRunning && controller.server.isRunning,
      'serving',
    );

    /// How far down the page each part of [name]'s setup is.
    Future<List<double>> parts(String name, Widget body) async {
      await show(tester, Provider.value(value: hereSphere, child: body));
      final folded = find.text('Show setup');
      if (folded.evaluate().isNotEmpty) await tester.tap(folded);
      await tester.pump();
      return [
        for (final text in [
          'Use $name',
          'In $name',
          'Playback connection',
          'Let Syncopathy control $name',
          'Browse your library in the headset',
          'Share on',
        ])
          tester.getTopLeft(find.text(text)).dy,
      ];
    }

    for (final (name, body) in [
      ('HereSphere', const HereSphereSettingsBody()),
      ('VideoFrameVR', const VideoFrameVrSettingsBody()),
    ]) {
      final found = await parts(name, body);
      expect(found, [...found]..sort(), reason: name);
    }

    // HereSphere may drive the device itself. There is nothing to connect to
    // or control then, but the library is still served.
    final playerModel = PlayerModel(
      settings,
      TimesourceModel.fromSession(active.session),
      active.session,
      BatteryModel(),
    );
    await show(
      tester,
      MultiProvider(
        providers: [
          Provider.value(value: hereSphere),
          Provider.value(value: playerModel),
        ],
        child: const HereSphereSettingsBody(),
      ),
    );
    settings.hereSphereDeviceOwner.value = HereSphereDeviceOwner.hereSphere;
    await tester.pump();
    expect(find.text('Playback connection'), findsNothing);
    expect(find.text('Let Syncopathy control HereSphere'), findsNothing);
    expect(find.text('Browse your library in the headset'), findsOneWidget);

    await tearDownHeadset(tester);
    playerModel.dispose();
    await tester.runAsync(hereSphere.dispose);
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

    await tester.runAsync(
      () async => settings.videoFrameVrEnabled.value = true,
    );
    await until(tester, () => controller.server.isRunning, 'serving');
    expect(
      find.byTooltip(
        'Playing from this PC\n'
        'VideoFrameVR: Waiting for a headset to open the library',
      ),
      findsOneWidget,
    );
    expect(find.text('!'), findsNothing);

    await openLibrary(tester);
    await toggleMenu(tester);
    expect(listed(tester), [('the player', true), ('VideoFrameVR', false)]);
    expect(find.text('Connected. Nothing is playing yet.'), findsOneWidget);
    // Nothing is open there, so there is nothing to switch to.
    await tester.tap(find.text('VideoFrameVR'));
    await tester.pumpAndSettle();
    expect(listed(tester), hasLength(2));
    await toggleMenu(tester);

    headset.open(clip.mediaPath, playing: false);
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

    headset.open(clip.mediaPath);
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
    final hereSphere = await setUpHereSphere(tester);
    await tester.runAsync(() async {
      settings.hereSphereEnabled.value = true;
      settings.videoFrameVrEnabled.value = true;
    });
    headset.open(clip.mediaPath);
    await show(tester, playingFrom(hereSphere));
    await openLibrary(tester);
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
    await tester.pump();
    expect(
      find.byTooltip(RegExp('HereSphere: Waiting for a headset to sign in')),
      findsOneWidget,
    );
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
