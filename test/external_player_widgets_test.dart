import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_media_resolver.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/heresphere/heresphere_controller.dart';
import 'package:syncopathy/heresphere/heresphere_library.dart';
import 'package:syncopathy/heresphere/heresphere_status_button.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';
import 'package:syncopathy/videoframevr/videoframevr_settings_card.dart';
import 'package:syncopathy/videoframevr/videoframevr_status_button.dart';

import 'support/fake_playback_session.dart';
import 'support/fake_videoframevr.dart';

class _EmptyLibrary extends Fake implements HereSphereLibrary {
  @override
  List<HereSphereEntry> allEntries() => const [];
}

void main() {
  late FakeVideoFrameVr headset;
  late SettingsModel settings;
  late ExternalPlayerCoordinator coordinator;
  late VideoFrameVrController controller;

  /// Everything here talks over a real socket, which the fake clock of a widget
  /// test would leave hanging.
  Future<void> setUpHeadset(WidgetTester tester) async {
    settings = SettingsModel();
    coordinator = ExternalPlayerCoordinator(
      ActivePlaybackSession(FakePlaybackSession()),
    );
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

  testWidgets('the app bar says what VideoFrameVR is doing', (tester) async {
    await setUpHeadset(tester);
    await show(tester, const VideoFrameVrStatusButton());
    expect(find.byType(IconButton), findsNothing);

    settings.videoFrameVrEnabled.value = true;
    await tester.pump();
    expect(find.byTooltip('VideoFrameVR has no address set'), findsOneWidget);

    await tester.runAsync(() async {
      settings.videoFrameVrHost.value = '127.0.0.1';
    });
    await until(tester, () => controller.remote.healthy.value, 'connected');
    expect(
      find.byTooltip('VideoFrameVR is connected. Nothing is playing yet.'),
      findsOneWidget,
    );

    headset.open('/videos/clip.mp4', playing: false);
    await until(
      tester,
      () => controller.externalPlaybackActive.value,
      'following',
    );
    await tester.tap(find.byTooltip('VideoFrameVR is paused'));
    await tester.pump();
    expect(find.text('Clip'), findsOneWidget);
    expect(find.text('00:00 / 10:00'), findsOneWidget);

    await tester.tap(find.text('Use this PC instead'));
    await tester.pumpAndSettle();
    expect(controller.externalPlaybackActive.value, isFalse);
    await tester.tap(find.byTooltip(RegExp('you chose this PC instead')));
    await tester.pump();
    await tester.tap(find.text('Follow VideoFrameVR'));
    await tester.pumpAndSettle();

    headset.open('/videos/clip.mp4');
    await until(
      tester,
      () => !controller.session.paused.value,
      'told that it plays',
    );
    expect(
      find.byTooltip('VideoFrameVR is playing and driving the device'),
      findsOneWidget,
    );

    await tester.runAsync(headset.stop);
    await until(tester, () => !controller.remote.healthy.value, 'lost');
    expect(
      find.byTooltip('VideoFrameVR stopped responding — the device is stopped'),
      findsOneWidget,
    );
    await tearDownHeadset(tester);
  });

  testWidgets('the app bar still reports on HereSphere', (tester) async {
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
    });
    getIt.registerSingleton<HereSphereController>(hereSphere);
    addTearDown(() => getIt.unregister<HereSphereController>());

    await show(tester, const HereSphereStatusButton());
    expect(find.byType(IconButton), findsNothing);

    await tester.runAsync(() async => settings.hereSphereEnabled.value = true);
    await until(tester, () => hereSphere.server.isRunning, 'serving');
    await tester.tap(find.byTooltip(RegExp('has no password set')));
    await tester.pump();
    expect(find.text('0 signed-in devices'), findsOneWidget);

    // With both on, each has to speak for itself.
    settings.hereSpherePasswordHash.value = 'set';
    settings.videoFrameVrEnabled.value = true;
    await tester.runAsync(() async {
      settings.videoFrameVrHost.value = '127.0.0.1';
    });
    headset.open('/videos/clip.mp4');
    await until(
      tester,
      () => controller.externalPlaybackActive.value,
      'following',
    );
    hereSphere.session.reportOpened(id: 'other');
    await show(
      tester,
      const Row(
        children: [HereSphereStatusButton(), VideoFrameVrStatusButton()],
      ),
    );
    expect(
      find.byTooltip(RegExp('HereSphere has a video open, but another player')),
      findsOneWidget,
    );
    final icons = tester.widgetList<Icon>(find.byType(Icon));
    expect({for (final icon in icons) icon.icon}, hasLength(2));

    await tearDownHeadset(tester);
    await tester.runAsync(hereSphere.dispose);
  });
}
