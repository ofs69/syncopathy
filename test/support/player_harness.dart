import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/custom_app_bar.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/global_shortcuts.dart';
import 'package:syncopathy/heresphere/heresphere_controller.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/syncopathy.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';

import 'fake_hsp_device.dart';
import 'fake_library.dart';
import 'fake_video_player.dart';

/// Real player model, app bar and controls with no decoder, files or device.
/// Use [show] to isolate a page or [showApp] for the full navigation shell.
class PlayerHarness {
  PlayerHarness({
    bool simpleMode = false,
    Future<Funscript?> Function(String path)? loadFunscript,
  }) {
    final oldMode = syncopathySimpleMode;
    final oldPage = activePageIndex.value;
    syncopathySimpleMode = simpleMode;
    activePageIndex.value = playerPageIndex;
    addTearDown(() {
      syncopathySimpleMode = oldMode;
      activePageIndex.value = oldPage;
    });
    getIt.pushNewScope();
    addTearDown(getIt.popScope);
    getIt.registerSingleton<VideoPlayer>(player);
    active = ActivePlaybackSession(player);
    if (!simpleMode) _registerHeadsetPlayers();
    model = PlayerModel(
      settings,
      TimesourceModel.fromSession(active.session),
      active.session,
      battery,
      loadFunscript: loadFunscript ?? (_) async => null,
    );
    addTearDown(model.dispose);
  }

  final player = FakeVideoPlayer();
  final settings = SettingsModel()..embeddedVideoPlayer.value = true;
  final battery = BatteryModel();
  late final ActivePlaybackSession active;
  late final PlayerModel model;
  late FakeHspBackend backend;

  ManualControl get manual => settings.manual;

  // The regular toolbar looks up both players even when neither is enabled.
  void _registerHeadsetPlayers() {
    final coordinator = ExternalPlayerCoordinator(active);
    final library = FakeLibrary({});
    getIt.registerSingleton(settings);
    getIt.registerSingleton(active);
    getIt.registerSingleton(
      HereSphereController(
        settings,
        library,
        coordinator: coordinator,
        resolveMedia: (_, _) => null,
      ),
      dispose: (controller) => controller.dispose(),
    );
    getIt.registerSingleton(
      VideoFrameVrController(
        settings,
        library,
        coordinator: coordinator,
        resolveMedia: (_) => null,
        media: signal([]),
      ),
      dispose: (controller) => controller.dispose(),
    );
  }

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(1280, 800),
  }) => showApp(
    tester,
    size: size,
    child: MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      builder: (context, child) => ManualShortcuts(child: child!),
      home: Scaffold(
        appBar: const CustomAppBar(widgetTitle: 'Syncopathy'),
        body: page,
      ),
    ),
  );

  Future<void> showApp(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
    Widget child = const Syncopathy(),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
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
        child: GlobalShortcuts(child: child),
      ),
    );
    await tester.pump();
    // In place of the unconnected backend the model has made for itself.
    backend = FakeHspBackend(
      device: FakeHspDevice(random: Random(1)),
      timesource: model.timeSource,
      currentlyOpen: model.currentlyOpen,
      settingsModel: settings,
    );
    await model.playerBackend.value?.dispose();
    model.playerBackend.value = backend;
    await tester.pump(const Duration(milliseconds: 600));
  }
}
