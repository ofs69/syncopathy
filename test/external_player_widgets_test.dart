import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_media_resolver.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/external_player/external_player_settings.dart';
import 'package:syncopathy/external_player/playing_from_button.dart';
import 'package:syncopathy/heresphere/heresphere_controller.dart';
import 'package:syncopathy/external_player/library/published_library.dart';
import 'package:syncopathy/heresphere/heresphere_mode.dart';
import 'package:syncopathy/heresphere/heresphere_setup.dart';
import 'package:syncopathy/heresphere/heresphere_status.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/media_library/media_item.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/headset_player.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';
import 'package:syncopathy/videoframevr/videoframevr_setup.dart';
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

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    PlayerModel? playerModel,
  }) async {
    // As narrow as the settings page gets, so an overflow fails the test.
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider.value(value: settings),
          if (playerModel != null) Provider.value(value: playerModel),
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

  /// The settings card with both players to choose from.
  Future<HereSphereController> showSettings(WidgetTester tester) async {
    final hereSphere = await setUpHereSphere(tester);
    await show(
      tester,
      ExternalPlayerSettings(
        choice: settings.headsetPlayer,
        players: {
          HeadsetPlayer.hereSphere: HereSphereSetup(hereSphere, settings),
          HeadsetPlayer.videoFrameVr: VideoFrameVrSetup(controller, settings),
        },
      ),
    );
    return hereSphere;
  }

  /// Picks [name] from the list on the settings card.
  Future<void> choose(WidgetTester tester, String name) async {
    await tester.tap(find.byType(DropdownMenu<HeadsetPlayer>));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, name).last);
    // The list reports the choice with the next frame. That starts a server,
    // which must not end up waiting on the test's own clock.
    await tester.runAsync(tester.pump);
    await tester.pumpAndSettle();
  }

  Future<void> closeSetup(WidgetTester tester) async {
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  }

  testWidgets('from choosing a headset player to following it', (tester) async {
    await setUpHeadset(tester);
    final hereSphere = await showSettings(tester);
    expect(find.text('Set up'), findsNothing);

    // Chosen for the first time, it opens on what there is to do.
    await choose(tester, 'VideoFrameVR');
    expect(settings.headsetPlayer.value, HeadsetPlayer.videoFrameVr);
    await until(tester, () => controller.server.isRunning, 'serving');
    expect(find.text('Set up VideoFrameVR'), findsOneWidget);
    expect(find.textContaining('Settings → General'), findsOneWidget);
    expect(
      find.textContaining('turn on "Let other apps control playback"'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Turn off "Play funscripts on a device"'),
      findsOneWidget,
    );
    expect(find.text(controller.urlFor('127.0.0.1')), findsOneWidget);
    expect(find.textContaining('None has yet.'), findsOneWidget);

    // The setup says how it is going, so it can stay open meanwhile.
    Finder inSetup(String text) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(text),
    );
    expect(
      inSetup('Waiting for a headset to open the library'),
      findsOneWidget,
    );
    await openLibrary(tester);
    expect(inSetup('Connected. Nothing is playing yet.'), findsOneWidget);
    expect(find.textContaining('Using 127.0.0.1'), findsOneWidget);

    final control = find.text('Let Syncopathy control VideoFrameVR');
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    expect(controller.session.supports(PlaybackCapability.seek), isTrue);

    // Afterwards the card is down to the choice and the status.
    await closeSetup(tester);
    expect(find.text('Connected. Nothing is playing yet.'), findsOneWidget);
    expect(find.byTooltip('Copy'), findsNothing);

    headset.open('/videos/clip.mp4');
    await until(
      tester,
      () => controller.session.loadedPath.value.isNotEmpty,
      'told what is playing',
    );
    expect(find.textContaining('Could not match the video'), findsOneWidget);
    expect(
      find.textContaining('full path matches the library'),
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

    await tester.tap(find.text('Set up'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Copy'), findsOneWidget);
    await closeSetup(tester);

    await tearDownHeadset(tester);
    await tester.runAsync(hereSphere.dispose);
  });

  testWidgets('library cards can send a video only when control is available', (
    tester,
  ) async {
    await setUpHeadset(tester);
    final folder = Directory.systemTemp.createTempSync('vfvr_card');
    final previous = dataDirOverride;
    dataDirOverride = folder.path;
    addTearDown(() {
      dataDirOverride = previous;
      folder.deleteSync(recursive: true);
    });
    clip.thumbnailGenerationFailed = true;
    final playerModel = PlayerModel(
      settings,
      TimesourceModel.fromSession(active.session),
      active.session,
      BatteryModel(),
    );
    addTearDown(playerModel.dispose);
    await show(
      tester,
      Provider.value(
        value: controller.session,
        child: SizedBox(
          width: 320,
          height: 180,
          child: MediaItem(
            media: clip,
            isSelected: false,
            badges: const [],
            showTitle: true,
            onLongPress: () {},
            onTap: () => fail('Started local playback'),
            toggleFavorite: () {},
            toggleDislike: () {},
            onDelete: () {},
          ),
        ),
      ),
      playerModel: playerModel,
    );
    const label = 'Play in VideoFrameVR';
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(MediaItem)));
    // The thumbnail can still be loading and the playback clock ticking.
    await tester.pump();
    expect(find.byTooltip(label), findsNothing);
    await tester.runAsync(() async {
      settings.headsetPlayer.value = HeadsetPlayer.videoFrameVr;
    });
    await openLibrary(tester);
    expect(find.byTooltip(label), findsNothing);
    settings.videoFrameVrAllowRemoteControl.value = true;
    await tester.pump();
    expect(find.byTooltip(label), findsOneWidget);
    await tester.tap(find.byType(MediaItem), buttons: kSecondaryMouseButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text(label));
    await until(
      tester,
      () => controller.externalPlaybackActive.value,
      'playing',
    );
    expect(controller.session.currentMedia.value, clip);
    expect(headset.requests.single, contains('path'));
    settings.videoFrameVrAllowRemoteControl.value = false;
    await tester.pump();
    expect(find.byTooltip(label), findsNothing);
    await tearDownHeadset(tester);
  });

  testWidgets('choosing one headset player lets go of the other', (
    tester,
  ) async {
    await setUpHeadset(tester);
    final hereSphere = await showSettings(tester);

    // HereSphere still needs a password, so it opens on that.
    await choose(tester, 'HereSphere');
    expect(find.text('Set up HereSphere'), findsOneWidget);
    await closeSetup(tester);
    await until(tester, () => hereSphere.server.isRunning, 'serving');
    hereSphere.session.setChannelHealthy(true);
    hereSphere.session.reportOpened(id: 'clip');
    expect(coordinator.isActive(hereSphere.session), isTrue);

    await choose(tester, 'VideoFrameVR');
    await closeSetup(tester);
    await until(
      tester,
      () => !hereSphere.server.isRunning && controller.server.isRunning,
      'only VideoFrameVR served',
    );
    expect(coordinator.isActive(active.local), isTrue);
    await until(
      tester,
      () => hereSphere.session.currentMedia.value == null,
      'closed the video it had open',
    );

    await choose(tester, 'None');
    await until(tester, () => !controller.server.isRunning, 'nobody served');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Set up'), findsNothing);

    // It has its address by now, so there is nothing to open on.
    await choose(tester, 'VideoFrameVR');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Set up'), findsOneWidget);

    await tearDownHeadset(tester);
    await tester.runAsync(hereSphere.dispose);
  });

  testWidgets('copying the address is confirmed where it happens', (
    tester,
  ) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    await setUpHeadset(tester);
    final hereSphere = await showSettings(tester);
    await choose(tester, 'VideoFrameVR');
    await until(tester, () => controller.server.isRunning, 'serving');

    await tester.tap(find.byTooltip('Copy'));
    await tester.pump();
    expect(copied, [controller.urlFor('127.0.0.1')]);
    expect(find.byTooltip('Copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byTooltip('Copied'), findsNothing);
    expect(find.byTooltip('Copy'), findsOneWidget);

    await tearDownHeadset(tester);
    await tester.runAsync(hereSphere.dispose);
  });

  testWidgets(
    'the scrollbar of the setup keeps clear of its content',
    (tester) async {
      await setUpHeadset(tester);
      final hereSphere = await showSettings(tester);
      await choose(tester, 'VideoFrameVR');
      await until(tester, () => controller.server.isRunning, 'serving');

      Finder inSetup(Type type) => find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(type),
      );
      final scrollbar = tester.getRect(inSetup(Scrollbar));
      final content = tester.getRect(
        find
            .descendant(
              of: inSetup(SingleChildScrollView),
              matching: find.byType(Column),
            )
            .first,
      );
      // Its widest, with the pointer on it, and the gap to the edge.
      expect(content.right, lessThanOrEqualTo(scrollbar.right - 12 - 2));
      // The room for it is not taken from one side of the content only.
      final dialog = tester.getRect(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(content.left - dialog.left, dialog.right - content.right);

      await tearDownHeadset(tester);
      await tester.runAsync(hereSphere.dispose);
    },
    // Only a desktop shows a scrollbar by itself.
    variant: TargetPlatformVariant.desktop(),
  );

  testWidgets('a new address is only made when it is meant', (tester) async {
    await setUpHeadset(tester);
    final hereSphere = await showSettings(tester);
    await choose(tester, 'VideoFrameVR');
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
            of: find.byType(AlertDialog).last,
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
    await tester.runAsync(hereSphere.dispose);
  });

  testWidgets('both players are set up in the same order', (tester) async {
    await setUpHeadset(tester);
    final playerModel = PlayerModel(
      settings,
      TimesourceModel.fromSession(active.session),
      active.session,
      BatteryModel(),
    );
    final hereSphere = await showSettings(tester);

    for (final name in ['HereSphere', 'VideoFrameVR']) {
      await choose(tester, name);
      final found = [
        for (final text in [
          'Set up $name',
          'In $name',
          'Playback connection',
          'Let Syncopathy control $name',
          'Browse your library in the headset',
          'Share on',
        ])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(found, [...found]..sort(), reason: name);
      await closeSetup(tester);
    }

    // HereSphere may drive the device itself. There is nothing to connect to
    // or control then, but the library is still served.
    await show(
      tester,
      ExternalPlayerSettings(
        choice: settings.headsetPlayer,
        players: {
          HeadsetPlayer.hereSphere: HereSphereSetup(hereSphere, settings),
        },
      ),
      playerModel: playerModel,
    );
    settings.hereSphereDeviceOwner.value = HereSphereDeviceOwner.hereSphere;
    await choose(tester, 'HereSphere');
    expect(find.text('Playback connection'), findsNothing);
    expect(find.text('Let Syncopathy control HereSphere'), findsNothing);
    expect(find.text('Browse your library in the headset'), findsOneWidget);
    await closeSetup(tester);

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
      () async => settings.headsetPlayer.value = HeadsetPlayer.videoFrameVr,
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

  testWidgets('the app bar speaks for the chosen player only', (tester) async {
    await setUpHeadset(tester);
    final hereSphere = await setUpHereSphere(tester);
    await tester.runAsync(() async {
      settings.headsetPlayer.value = HeadsetPlayer.hereSphere;
    });
    await show(tester, playingFrom(hereSphere));
    await until(tester, () => hereSphere.server.isRunning, 'serving');

    expect(find.text('!'), findsOneWidget);
    await toggleMenu(tester);
    expect(listed(tester), [('the player', true), ('HereSphere', false)]);
    expect(
      find.text('No password set, so no headset can sign in'),
      findsOneWidget,
    );
    expect(find.text('0 signed-in devices'), findsOneWidget);
    await toggleMenu(tester);

    settings.hereSpherePasswordHash.value = 'set';
    await tester.pump();
    expect(find.text('!'), findsNothing);
    expect(
      find.byTooltip(RegExp('HereSphere: Waiting for a headset to sign in')),
      findsOneWidget,
    );
    hereSphere.session.reportOpened(id: 'other');
    await tester.pump();
    expect(
      find.byTooltip(
        RegExp('HereSphere: Has a video open, but its position is not'),
      ),
      findsOneWidget,
    );
    hereSphere.session.setChannelHealthy(true);
    await tester.pump();
    expect(
      find.byTooltip('Playing from HereSphere\nHereSphere: Paused'),
      findsOneWidget,
    );

    await tester.runAsync(() async {
      settings.headsetPlayer.value = HeadsetPlayer.videoFrameVr;
    });
    await until(tester, () => controller.server.isRunning, 'serving');
    expect(find.byTooltip(RegExp('HereSphere')), findsNothing);
    expect(find.byTooltip(RegExp('VideoFrameVR: Waiting')), findsOneWidget);

    await tearDownHeadset(tester);
    await tester.runAsync(hereSphere.dispose);
  });
}
