import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/player/playback_session.dart';

import 'support/fake_hsp_device.dart';
import 'support/fake_playback_session.dart';
import 'support/hsp_rig.dart' show mediaNamed, strokes;

/// The rules for when manual control moves the device, as the switch, the panel
/// and the shortcuts use them.
void main() {
  late SettingsModel settings;
  late FakePlaybackSession session;
  late PlayerModel model;
  late FakeHspBackend backend;

  setUp(() async {
    syncopathySimpleMode = true;
    settings = SettingsModel();
    session = FakePlaybackSession()..duration.value = 120;
    final active = ActivePlaybackSession(session);
    model = PlayerModel(
      settings,
      TimesourceModel.fromSession(active.session),
      active.session,
      BatteryModel(),
    );
    // Let the model create its own, unconnected, backend before replacing it.
    await Future<void>.delayed(Duration.zero);
    backend = FakeHspBackend(
      device: FakeHspDevice(random: Random(1)),
      timesource: model.timeSource,
      currentlyOpen: model.currentlyOpen,
      settingsModel: settings,
    );
    model.playerBackend.value = backend;
  });

  tearDown(() {
    model.dispose();
    syncopathySimpleMode = false;
  });

  Future<void> play(List<FunscriptAction> actions, {double at = 10}) async {
    model.simpleModeFunscript.value = Funscript(
      json: FunscriptJson(actions: actions),
      filePath: 'a.funscript',
    );
    session.currentMedia.value = mediaNamed('a');
    await Future<void>.delayed(Duration.zero);
    model.currentlyOpen.value!.funscript.processedActions.value = actions;
    session.rawPosition.value = at;
    session.paused.value = false;
  }

  test('takes over at the speed the script was moving at', () async {
    await play(strokes(step: 400, lo: 0, hi: 100));
    settings.manual.setSpeedPercent(5);
    model.takeManualControl();
    expect(settings.deviceDriver.value, DeviceDriver.manual);
    expect(settings.manual.running.value, isTrue);
    expect(settings.manualStroke.value.speed, closeTo(250, 5));

    model.toggleManualControl();
    expect(settings.deviceDriver.value, DeviceDriver.script);
    expect(settings.manual.running.value, isFalse);
  });

  test('keeps the speed that is set when told to', () async {
    await play(strokes(step: 400, lo: 0, hi: 100));
    settings.manual
      ..setSpeedPercent(5)
      ..matchScriptSpeed.value = false;
    model.takeManualControl();
    expect(settings.manual.running.value, isTrue);
    expect(settings.manual.speedPercent.value, 5);
  });

  test('another video returns to the script only when told to', () async {
    await play(strokes(step: 400, lo: 0, hi: 100));
    model.takeManualControl();
    session.currentMedia.value = mediaNamed('b');
    expect(settings.manual.active.value, isTrue);
    settings.manual.returnOnNewMedia.value = true;
    expect(settings.manual.active.value, isTrue);
    session.currentMedia.value = mediaNamed('c');
    expect(settings.manual.active.value, isFalse);
    expect(settings.manual.running.value, isFalse);
  });

  test('an idle device waits to be started', () async {
    void expectWaiting() {
      model.takeManualControl();
      expect(settings.manual.active.value, isTrue);
      expect(settings.manual.running.value, isFalse);
      expect(settings.manual.speedPercent.value, 20, reason: 'left as it was');
      model.returnToScript();
    }

    expectWaiting(); // Nothing open.
    await play(strokes(step: 400, lo: 0, hi: 100));
    session.paused.value = true;
    expectWaiting();
    session.paused.value = false;
    session.rawPosition.value = 0.01; // Before the first strokes.
    expectWaiting();
    settings.homeDeviceEnabled.value = true;
    session.rawPosition.value = 10;
    expectWaiting();
  });

  test('starting releases Home Mode', () {
    settings.homeDeviceEnabled.value = true;
    model.takeManualControl();
    expect(settings.deviceDriver.value, DeviceDriver.home);
    model.startManual();
    expect(settings.deviceDriver.value, DeviceDriver.manual);
    expect(settings.manual.running.value, isTrue);
  });

  test('without a device the strokes only show in the graph', () async {
    backend.connected.value = false;
    final trace = settings.manual.trace;
    model.takeManualControl();
    expect(settings.manual.moving.value, isFalse);
    model.startManual();
    expect(settings.manual.moving.value, isTrue);
    expect(settings.manual.running.value, isFalse);
    expect(trace.running.value, isTrue);
    expect(trace.points.value.length, greaterThan(1));

    model.startOrPauseManual();
    expect(settings.manual.moving.value, isFalse);
    expect(trace.running.value, isFalse);
    model.startOrPauseManual();
    expect(trace.running.value, isTrue);
    model.returnToScript();
    expect(settings.manual.moving.value, isFalse);
    expect(trace.running.value, isFalse);
  });

  test('without a device it takes over from a playing script too', () async {
    backend.connected.value = false;
    await play(strokes(step: 400, lo: 0, hi: 100));
    final trace = settings.manual.trace;
    model.takeManualControl();
    expect(settings.manual.rehearsing.value, isTrue);
    expect(settings.manualStroke.value.speed, closeTo(250, 5));
    // The script's last seconds lead up to the strokes.
    expect(trace.points.value.first.at, lessThan(-5000));
    expect(trace.points.value.last.at, greaterThan(0));
    model.returnToScript();
    expect(trace.handover.value?.at, closeTo(10000, 100));
  });

  test('a device that connects does not join in', () async {
    backend.connected.value = false;
    await play(strokes(step: 400, lo: 0, hi: 100));
    model.takeManualControl();
    expect(settings.manual.rehearsing.value, isTrue);
    final log = backend.device.log.length;
    backend.connected.value = true;
    expect(settings.manual.moving.value, isFalse);
    expect(settings.manual.active.value, isTrue);
    expect(settings.manual.trace.running.value, isFalse);
    expect(settings.manual.trace.points.value, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final sent = backend.device.log.skip(log).join('\n').toLowerCase();
    expect(sent, isNot(contains('play')));
    expect(sent, isNot(contains('add')));

    model.startManual();
    expect(settings.manual.running.value, isTrue);
    expect(settings.manual.rehearsing.value, isFalse);
  });

  test('a device that comes back does not start by itself', () {
    model
      ..takeManualControl()
      ..startManual();
    expect(settings.manual.running.value, isTrue);
    backend.connected.value = false;
    expect(settings.manual.running.value, isFalse);
    backend.connected.value = true;
    expect(settings.manual.running.value, isFalse);
    expect(settings.manual.active.value, isTrue);
  });

  test('home on pause leaves manual control alone', () async {
    settings.autoHomeOnPause.value = true;
    await play(strokes(step: 400, lo: 0, hi: 100));
    model.takeManualControl();
    session.paused.value = true;
    expect(settings.deviceDriver.value, DeviceDriver.manual);
    // The device goes back to standing still with the video, so it is parked.
    model.returnToScript();
    expect(settings.deviceDriver.value, DeviceDriver.home);
    // Taking over again releases a park the user did not ask for.
    model.takeManualControl();
    expect(settings.deviceDriver.value, DeviceDriver.manual);
    expect(settings.manual.running.value, isFalse);
  });
}
