import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/custom_app_bar.dart';
import 'package:syncopathy/global_shortcuts.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/manual_controls.dart';
import 'package:syncopathy/manual_page.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/playlist_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/scrolling_graph.dart';
import 'package:syncopathy/simple/file_status.dart';
import 'package:syncopathy/video_player_page.dart';

import 'support/fake_hsp_device.dart';
import 'support/fake_playback_session.dart';
import 'support/hsp_rig.dart' show mediaNamed;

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
  Widget buildVideoSurface() => const SizedBox.expand();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The shell of the app around one page, with a connected device.
class _App {
  _App() {
    getIt.registerSingleton<VideoPlayer>(player);
    active = ActivePlaybackSession(player);
    model = PlayerModel(
      settings,
      TimesourceModel.fromSession(active.session),
      active.session,
      battery,
    );
  }

  final player = _Player();
  final settings = SettingsModel()..embeddedVideoPlayer.value = true;
  final battery = BatteryModel();
  late final ActivePlaybackSession active;
  late final PlayerModel model;
  late FakeHspBackend backend;

  ManualControl get manual => settings.manual;

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(1280, 800),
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
        child: GlobalShortcuts(
          child: MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            builder: (context, child) => ManualShortcuts(child: child!),
            home: Scaffold(
              appBar: const CustomAppBar(widgetTitle: 'Syncopathy'),
              body: page,
            ),
          ),
        ),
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
    model.playerBackend.value = backend;
    await tester.pump(const Duration(milliseconds: 600));
  }
}

void main() {
  late _App app;

  setUp(() {
    syncopathySimpleMode = true;
    activePageIndex.value = playerPageIndex;
    app = _App();
  });

  tearDown(() async {
    app.model.dispose();
    await getIt.reset();
    syncopathySimpleMode = false;
    activePageIndex.value = mediaPageIndex;
  });

  Future<void> close(WidgetTester tester) async {
    app.model.pauseManual();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('is reachable without any media', (tester) async {
    await app.show(tester, const VideoPlayerPage());
    await tester.tap(find.text('Control manually'));
    await tester.pumpAndSettle();
    expect(find.byType(SimpleEmptyPlayer), findsNothing);
    expect(find.byType(ManualPanel).hitTestable(), findsOneWidget);
    expect(app.manual.running.value, isFalse, reason: 'waits to be started');

    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(app.manual.running.value, isTrue);
    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(app.manual.running.value, isFalse);

    // Without a video there is nothing to clear the view of.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Start').hitTestable(), findsOneWidget);

    await tester.tap(find.byType(ManualChip));
    await tester.pumpAndSettle();
    expect(app.manual.active.value, isFalse);
    expect(find.byType(ManualPanel), findsNothing);
    expect(find.byType(SimpleEmptyPlayer), findsOneWidget);
    await close(tester);
  });

  testWidgets('the switch swaps sources and the panel sets the strokes', (
    tester,
  ) async {
    app.player.currentMedia.value = mediaNamed('clip');
    app.player.duration.value = 60;
    await app.show(tester, const VideoPlayerPage());
    await tester.tap(find.byTooltip('Take manual control (M)'));
    await tester.pumpAndSettle();
    expect(app.manual.source.value, MotionSource.manual);

    // Upright sliders: up is more.
    final before = app.manual.speedPercent.value;
    final speed = find.descendant(
      of: find.byType(ManualPanel),
      matching: find.byType(Slider),
    );
    await tester.dragFrom(
      tester.getCenter(speed) + const Offset(0, 40),
      const Offset(0, -80),
    );
    await tester.pump();
    expect(app.manual.speedPercent.value, greaterThan(before));

    final zone = tester.getRect(
      find.descendant(
        of: find.byType(ManualPanel),
        matching: find.byType(RangeSlider),
      ),
    );
    await tester.dragFrom(
      zone.topCenter + const Offset(0, 24),
      const Offset(0, 60),
    );
    await tester.pump();
    expect(app.manual.zone.value.low, 0);
    expect(app.manual.zone.value.high, lessThan(80));

    await tester.tap(find.byTooltip('Return to the script (M)'));
    await tester.pumpAndSettle();
    expect(app.manual.source.value, MotionSource.script);
    await close(tester);
  });

  testWidgets('a tap on the panel is not a tap on the video', (tester) async {
    app.player.currentMedia.value = mediaNamed('clip');
    app.player.duration.value = 60;
    await app.show(tester, const VideoPlayerPage());
    app.model.takeManualControl();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('Depth'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Depth').hitTestable(), findsOneWidget);

    // It leaves with the other controls, and a shortcut brings it back.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Depth').hitTestable(), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Depth').hitTestable(), findsOneWidget);
    await close(tester);
  });

  testWidgets('keys steer manual control, and only then', (tester) async {
    await app.show(tester, const VideoPlayerPage());
    final manual = app.manual..setZone(20, 60);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }

    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.keyS);
    expect(manual.speedPercent.value, ManualControl.defaultSpeedPercent);
    expect(manual.running.value, isFalse);

    await press(LogicalKeyboardKey.keyM);
    expect(manual.active.value, isTrue);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowDown);
    expect(manual.speedPercent.value, ManualControl.defaultSpeedPercent + 5);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(manual.zone.value, (low: 25, high: 65));
    await press(LogicalKeyboardKey.keyS);
    expect(manual.running.value, isTrue);
    await press(LogicalKeyboardKey.keyS);
    expect(manual.running.value, isFalse);

    // On other pages the arrows are the app's own again; M works everywhere.
    activePageIndex.value = manualPageIndex + 1;
    await tester.pump();
    await press(LogicalKeyboardKey.arrowUp);
    expect(manual.speedPercent.value, ManualControl.defaultSpeedPercent + 5);

    // Holding M is one press.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyM);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyM);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyM);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyM);
    expect(manual.active.value, isFalse);
    await close(tester);
  });

  testWidgets('the graph shows the strokes while they are in control', (
    tester,
  ) async {
    app.settings.funscriptGraphEnabled.value = true;
    app.player.currentMedia.value = mediaNamed('clip');
    app.player.duration.value = 60;
    await app.show(tester, const VideoPlayerPage());
    expect(find.byType(ScrollingGraph), findsOneWidget);
    expect(find.byType(ManualGraph), findsNothing);

    app.model.takeManualControl();
    await tester.pump();
    expect(find.byType(ScrollingGraph), findsNothing);
    expect(find.byType(ManualGraph), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse, reason: 'stands still');
    app.model.startManual();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isTrue);
    app.model.pauseManual();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    app.model.returnToScript();
    await tester.pump();
    expect(find.byType(ScrollingGraph), findsOneWidget);
    await close(tester);
  });

  testWidgets('the strokes before a hand-over leave the script\'s graph', (
    tester,
  ) async {
    app.settings.funscriptGraphEnabled.value = true;
    app.player.currentMedia.value = mediaNamed('clip');
    app.player.duration.value = 60;
    app.player.rawPosition.value = 20;
    await app.show(tester, const VideoPlayerPage());
    final handover = app.manual.trace.handover;
    handover.value = (at: 20000, path: const [], resumeAfter: 20000);
    app.player.rawPosition.value = 23;
    await tester.pump(const Duration(milliseconds: 100));
    expect(handover.value, isNotNull);
    app.player.rawPosition.value = 27;
    await tester.pump(const Duration(milliseconds: 100));
    expect(handover.value, isNull);
    await close(tester);
  });

  testWidgets('can be started without a device', (tester) async {
    await app.show(tester, const ManualPage());
    app.backend.connected.value = false;
    app.model.takeManualControl();
    await tester.pumpAndSettle();
    expect(find.text('No device connected'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('Running without a device'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);
    expect(app.manual.running.value, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(find.text('Start'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(app.manual.rehearsing.value, isTrue);
    app.backend.connected.value = true;
    await tester.pump();
    expect(find.text('Manual control is ready'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the panel edits the shared range without changing depth', (
    tester,
  ) async {
    app.settings.min.value = 20;
    app.settings.max.value = 80;
    app.model.takeManualControl();
    await app.show(tester, const VideoPlayerPage());
    await tester.tap(find.text('Device travel 20–80%'));
    await tester.pumpAndSettle();
    final dialog = find.widgetWithText(AlertDialog, 'Device limits');
    expect(dialog, findsOneWidget);
    for (final title in ['Stroke Range', 'Slew Rate Limit', 'Invert']) {
      expect(
        find.descendant(of: dialog, matching: find.text(title)),
        findsOneWidget,
      );
    }
    await tester.enterText(
      find.descendant(
        of: dialog,
        matching: find.widgetWithText(TextField, 'Max'),
      ),
      '60',
    );
    await tester.tap(find.descendant(of: dialog, matching: find.text('Done')));
    await tester.pumpAndSettle();
    expect(app.settings.max.value, 60);
    expect(app.manual.zone.value, (low: 0, high: 100));
    expect(find.text('Device travel 20–60%'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the Manual tab edits the shared slew limit and inversion', (
    tester,
  ) async {
    app.manual
      ..setZone(0, 60)
      ..setSpeedPercent(100);
    await app.show(tester, const ManualPage(), size: const Size(1280, 1100));
    expect(find.textContaining('Device travel'), findsNothing);
    expect(find.textContaining('Motor limit'), findsOneWidget);
    await tester.tap(find.text('Device limits'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Slew Rate Limit'));
    await tester.pumpAndSettle();
    expect(app.settings.manualStroke.value.speed, 400);
    await tester.enterText(find.widgetWithText(TextField, '%/s'), '250');
    await tester.pump();
    await tester.tap(find.text('Invert'));
    await tester.pumpAndSettle();
    expect(app.settings.slewMaxRateOfChange.value, 250);
    expect(app.settings.invert.value, isTrue);
    expect(app.settings.manualStroke.value.speed, 250);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Device travel 40–100%'), findsOneWidget);
    expect(find.textContaining('Slew limit'), findsOneWidget);
    expect(app.manual.zone.value, (low: 0, high: 60));
    expect(app.manual.speedPercent.value, 100);

    await tester.tap(find.text('Device limits'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Slew Rate Limit'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '%/s'), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    app.settings.invert.value = false;
    await tester.pump();
    expect(find.textContaining('Slew limit'), findsNothing);
    expect(find.textContaining('Device travel'), findsNothing);
    expect(app.settings.manualStroke.value.speed, 600);
    await close(tester);
  });

  testWidgets('shared settings fit a narrow player with the limit on', (
    tester,
  ) async {
    // Measure wrapping with the same proportional typeface as the app.
    await tester.runAsync(() async {
      final loader = FontLoader('Roboto')
        ..addFont(rootBundle.load('assets/fonts/Roboto.ttf'));
      await loader.load();
    });
    app.settings.slewMaxRateOfChange.value = 1000;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider.value(value: app.settings),
          Provider.value(value: app.model),
        ],
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto'),
          home: const Scaffold(
            body: Center(child: ManualMotionSettingsButton()),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Device limits'));
    await tester.pumpAndSettle();
    expect(find.text('Invert').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Invert'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(app.settings.invert.value, isTrue);
    await close(tester);
  });

  testWidgets('manual travel tracks depth, range and inversion', (
    tester,
  ) async {
    await app.show(tester, const ManualPage());
    expect(find.textContaining('Device travel'), findsNothing);
    app.settings.min.value = 20;
    app.settings.max.value = 80;
    app.manual.setZone(0, 50);
    await tester.pump();
    expect(find.textContaining('Stroke range'), findsNothing);
    expect(find.text('Device travel 20–50%'), findsOneWidget);
    app.settings.invert.value = true;
    await tester.pump();
    expect(find.text('Device travel 50–80%'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Pause stays accessible while editing a limit', (tester) async {
    app.settings.slewMaxRateOfChange.value = 400;
    app.model.takeManualControl();
    await app.show(tester, const VideoPlayerPage(), size: const Size(800, 600));
    app.model.startManual();
    await tester.pump();
    await tester.tap(find.byType(ManualMotionSettingsButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final dialog = find.byType(AlertDialog);
    await tester.tap(
      find.descendant(
        of: dialog,
        matching: find.widgetWithText(TextField, '%/s'),
      ),
    );
    await tester.pump();
    expect(app.manual.running.value, isTrue);
    await tester.tap(find.descendant(of: dialog, matching: find.text('Pause')));
    await tester.pump();
    expect(app.manual.running.value, isFalse);
    expect(dialog, findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(app.manual.running.value, isFalse);
    await close(tester);
  });

  testWidgets('the overlay explains the speed plateau only when limited', (
    tester,
  ) async {
    app.settings.slewMaxRateOfChange.value = 400;
    app.model.takeManualControl();
    await app.show(tester, const VideoPlayerPage());
    expect(find.text('43 strokes/min'), findsOneWidget);
    for (final speed in [65, 100]) {
      app.manual.setSpeedPercent(speed);
      await tester.pump();
      expect(find.text('120/min · Slew limit'), findsOneWidget);
    }
    app.settings.slewMaxRateOfChange.value = -1;
    await tester.pump();
    expect(find.text('124/min · Motor limit'), findsOneWidget);
    await close(tester);
  });

  testWidgets(
    'smooth reversals and boosted variation reset and recall together',
    (tester) async {
      await app.show(tester, const ManualPage(), size: const Size(1920, 1300));
      expect(app.settings.manualStroke.value.smoothReversals, isFalse);
      await tester.tap(find.text('Smooth reversals'));
      await tester.pump();
      expect(app.settings.manualStroke.value.smoothReversals, isTrue);
      final sliders = tester
          .widgetList<Slider>(find.byType(Slider))
          .where((slider) => slider.max == 150);
      expect(sliders, hasLength(4));
      for (final slider in sliders) {
        slider.onChanged!(150);
      }
      await tester.pump();
      final stroke = app.settings.manualStroke.value;
      expect(stroke.lengthVariation, 1.5);
      expect(stroke.paceVariation, 1.5);
      expect(stroke.balanceVariation, 1.5);
      expect(stroke.holdVariation, 1.5);
      expect(find.text('Up to 90% shorter.'), findsOneWidget);
      app.manual.presets.add('Smooth');
      app.manual.resetShape();
      app.manual.resetVariation();
      expect(app.manual.presets.modified.value, isTrue);
      expect(app.settings.manualStroke.value.smoothReversals, isFalse);
      app.manual.presets.choose(app.manual.presets.all.value.single);
      expect(app.settings.manualStroke.value, stroke);
      await close(tester);
    },
  );

  testWidgets('the tab and the panel show the same settings', (tester) async {
    await app.show(tester, const ManualPage());
    app.manual.setSpeedPercent(64);
    await tester.pump();
    expect(find.widgetWithText(TextField, '64'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Max'), '70');
    await tester.enterText(find.widgetWithText(TextField, 'Min'), '65');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(app.manual.zone.value, (low: 60, high: 70));
    expect(find.widgetWithText(TextField, '60'), findsOneWidget);

    app.manual.lengthVariation.value = 40;
    app.manual.paceVariation.value = 40;
    app.manual.balance.value = 30;
    await tester.pump();
    expect(find.textContaining('65% of the time'), findsOneWidget);
    expect(find.text('Reset'), findsNWidgets(2));
    app.manual
      ..resetShape()
      ..resetVariation();
    await tester.pump();
    expect(app.manual.lengthVariation.value, 0);
    expect(app.manual.paceVariation.value, 0);
    expect(app.manual.balance.value, 0);
    expect(app.manual.speedPercent.value, 64);
    await close(tester);
  });

  testWidgets('presets are saved, swapped and deleted', (tester) async {
    await app.show(tester, const ManualPage(), size: const Size(1280, 1400));
    app.model.takeManualControl();
    final presets = app.manual.presets;
    Future<void> save(String name) async {
      await tester.tap(find.text('Save as new'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Preset name'),
        name,
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    app.manual.setSpeedPercent(10);
    await save('Slow');
    app.manual
      ..setSpeedPercent(70)
      ..holdVariation.value = 50;
    await tester.pump();
    expect(find.text('Slow (modified)'), findsOneWidget);
    await save('Fast');
    expect(presets.modified.value, isFalse);

    await tester.tap(find.text('Slow'));
    await tester.pump();
    expect(app.manual.speedPercent.value, 10);
    expect(app.manual.holdVariation.value, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    expect(presets.active.value?.name, 'Fast');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    expect(presets.active.value?.name, 'Slow');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    expect(app.manual.speedPercent.value, 70);
    await tester.pump();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete preset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(presets.all.value.map((p) => p.name), ['Slow']);
    expect(app.manual.speedPercent.value, 70, reason: 'left as it is');
    await close(tester);
  });

  testWidgets('arrow keys stay with a text field that has the focus', (
    tester,
  ) async {
    activePageIndex.value = manualPageIndex;
    await app.show(tester, const ManualPage());
    app.model.takeManualControl();
    await tester.pump();
    await tester.tap(find.widgetWithText(TextField, 'Max'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(app.manual.zone.value, (low: 0, high: 100));
    expect(app.manual.active.value, isTrue);
    await close(tester);
  });

  // From the smallest the desktop window can be. Phones only get the web
  // version, which has its own test of the controls.
  for (final size in const [
    Size(1920, 1080),
    Size(1280, 720),
    Size(800, 600),
  ]) {
    testWidgets('fits a window of $size', (tester) async {
      app.player.currentMedia.value = mediaNamed('clip');
      app.player.duration.value = 60;
      app.model.takeManualControl();
      await app.show(tester, const VideoPlayerPage(), size: size);
      expect(tester.takeException(), isNull);
      final start = tester.getRect(find.byType(ManualRunButton));
      expect((Offset.zero & size).contains(start.topLeft), isTrue);
      expect((Offset.zero & size).contains(start.bottomRight), isTrue);
      expect(find.text('Start').hitTestable(), findsOneWidget);

      await app.show(tester, const ManualPage(), size: size);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('hovering over manual controls leaves the video clear', (
    tester,
  ) async {
    app.player.currentMedia.value = mediaNamed('clip');
    app.player.duration.value = 60;
    app.manual.presets.add('Slow');
    app.model.takeManualControl();
    await app.show(tester, const VideoPlayerPage());
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer();

    Future<void> hover(Finder control) async {
      await mouse.moveTo(tester.getCenter(control));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 250));
    }

    for (final (control, hint) in [
      (find.text('Slow'), 'Choose a preset'),
      (
        find.text('Device limits'),
        'Edit stroke range, slew rate limit and direction',
      ),
      (find.text('Start'), 'Start moving the device (S)'),
      (find.byIcon(Icons.arrow_forward), 'More manual settings'),
    ]) {
      await hover(control);
      expect(find.text(hint, findRichText: true), findsNothing);
    }
    const shortcut = 'Return to the script (M)';
    await hover(find.byTooltip(shortcut));
    expect(find.text(shortcut, findRichText: true), findsOneWidget);
    await close(tester);
  });

  testWidgets('moving the mouse over the panel keeps it up', (tester) async {
    app.player.currentMedia.value = mediaNamed('clip');
    app.player.duration.value = 60;
    await app.show(tester, const VideoPlayerPage());
    app.model.takeManualControl();
    await tester.pump(const Duration(milliseconds: 300));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    final centre = tester.getCenter(find.byType(ManualPanel));
    await mouse.addPointer(location: centre);
    for (var i = 0; i < 8; i++) {
      await mouse.moveTo(centre + Offset(i.isEven ? 3 : 0, 0));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Depth').hitTestable(), findsOneWidget);
    await close(tester);
  });
}
