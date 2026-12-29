import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/player/player_backend.dart';
import 'package:syncopathy/player/player_backend_type.dart';

import '../support/fake_playback_session.dart';
import '../support/hsp_rig.dart' show mediaNamed, strokes;

abstract class _StrokerBase extends PlayerBackend
    implements ICommandBackendBase {
  _StrokerBase({
    required super.timesource,
    required super.currentlyOpen,
    required super.settingsModel,
  }) : super(
         batteryModel: BatteryModel(),
         backendType: PlayerBackendType.buttplugStrokerCommand,
       );
}

/// A device that takes one move at a time, as Buttplug strokers do, and glides
/// evenly from wherever it is.
class _Stroker extends _StrokerBase with CommandPacketBackend {
  _Stroker({
    required super.timesource,
    required super.currentlyOpen,
    required super.settingsModel,
  }) {
    effectAdd(commandEffects(timesource, settingsModel, currentActions));
  }

  final List<({int at, int pos, int ms})> moves = [];
  int nowMs = 0;
  double position = 50;
  double _from = 50, _to = 50;
  int _movedAt = 0, _moveMs = 1;

  void tick(int ms) {
    nowMs += ms;
    final t = ((nowMs - _movedAt) / _moveMs).clamp(0.0, 1.0);
    position = _from + (_to - _from) * t;
  }

  @override
  void positionWithDuration(double relPos, int moveOverTimeMs) {
    moves.add((at: nowMs, pos: (relPos * 100).round(), ms: moveOverTimeMs));
    _from = position;
    _to = relPos * 100;
    _movedAt = nowMs;
    _moveMs = moveOverTimeMs;
  }

  @override
  void updateCommand(CommandPacket cmd) =>
      sendCommand(cmd, moveToPos: cmd.logicalMoveToPos, shouldSend: true);

  @override
  final Signal<bool> connected = signal(true);
  @override
  final Signal<bool> isConnecting = signal(false);
  @override
  bool get isBluetooth => false;
  @override
  Widget settingsWidget(BuildContext context) => const SizedBox();
  @override
  Future<void> tryConnect() async {}
}

class _Rig {
  _Rig() {
    device = _Stroker(
      timesource: TimesourceModel.fromSession(signal(session)),
      currentlyOpen: open,
      settingsModel: settings,
    );
  }

  final session = FakePlaybackSession();
  final settings = SettingsModel();
  final Signal<MediaFunscript?> open = signal(null);
  late final _Stroker device;
  final List<double> path = [];

  ManualControl get manual => settings.manual;

  void run(FakeAsync async, int ms) {
    for (var t = 0; t < ms; t += 10) {
      async.elapse(const Duration(milliseconds: 10));
      if (!session.paused.value) session.rawPosition.value += 0.01;
      device.tick(10);
      path.add(device.position);
    }
  }

  void playScript(FakeAsync async, List<FunscriptAction> actions) {
    final script = Funscript(
      json: FunscriptJson(actions: actions),
      filePath: 'a.funscript',
    )..processedActions.value = actions;
    open.value = MediaFunscript(media: _media, funscript: script);
    session.rawPosition.value = 10;
    session.paused.value = false;
    run(async, 3000);
  }

  void swap(MotionSource source, {required bool running}) => batch(() {
    manual.running.value = running;
    manual.source.value = source;
  });

  double topSpeedSince(int sample) {
    var top = 0.0;
    for (var i = sample + 5; i < path.length; i++) {
      final speed = (path[i] - path[i - 5]).abs() / 0.05;
      if (speed > top) top = speed;
    }
    return top;
  }
}

final _media = mediaNamed('video');

void main() {
  void withRig(void Function(FakeAsync async, _Rig rig) body) =>
      fakeAsync((async) {
        final rig = _Rig();
        body(async, rig);
        rig.device.dispose();
        async.elapse(const Duration(seconds: 1));
        expect(async.pendingTimers, isEmpty);
      });

  test('strokes between the ends of the zone, one move at a time', () {
    withRig((async, rig) {
      rig.manual
        ..setZone(20, 80)
        ..matchSpeed(200);
      rig.swap(MotionSource.manual, running: true);
      rig.run(async, 5000);
      // First to the low end, wherever the device was, then stroke by stroke.
      expect(rig.device.moves.first.pos, 20);
      expect(rig.device.moves.first.ms, 800);
      final strokes = rig.device.moves.skip(1).toList();
      expect(strokes.map((m) => m.pos).take(4), [80, 20, 80, 20]);
      expect(strokes.length, closeTo(4200 / 300, 1));
      expect(rig.topSpeedSince(100), closeTo(200, 25));
    });
  });

  test('smooth reversals send intermediate moves and reach both ends', () {
    withRig((async, rig) {
      rig.manual
        ..setZone(10, 90)
        ..smoothReversals.value = true
        ..setSpeedPercent(100);
      rig.settings.slewMaxRateOfChange.value = 300;
      rig.swap(MotionSource.manual, running: true);
      rig.run(async, 3000);
      final moves = rig.device.moves.skip(1);
      expect(moves.first.pos, inExclusiveRange(10, 50));
      expect(moves.map((move) => move.pos), containsAllInOrder([90, 10, 90]));
      expect(moves.every((move) => move.ms >= 20), isTrue);
    });
  });

  test('is scaled into the stroke range instead of cut off by it', () {
    withRig((async, rig) {
      rig.settings.min.value = 20;
      rig.settings.max.value = 60;
      rig.swap(MotionSource.manual, running: true);
      rig.run(async, 5000);
      expect(rig.device.moves.map((m) => m.pos).toSet(), {20, 60});
      rig.manual.setZone(50, 100);
      rig.run(async, 3000);
      expect(rig.device.moves.last.pos, isIn([40, 60]));
      expect(rig.path.skip(650).every((p) => p >= 39 && p <= 61), isTrue);
    });
  });

  test('takes over from a script and hands back without a jolt', () {
    for (var offset = 0; offset < 1000; offset += 70) {
      withRig((async, rig) {
        rig.playScript(async, strokes(step: 500, lo: 0, hi: 100));
        rig.run(async, offset);
        rig.manual.matchSpeed(200);
        final from = rig.path.length;
        rig.swap(MotionSource.manual, running: true);
        rig.run(async, 3000);
        expect(rig.topSpeedSince(from), lessThan(260), reason: '$offset');

        rig.swap(MotionSource.script, running: false);
        rig.run(async, 1500);
        final time = (rig.session.rawPosition.value * 1000).round();
        final phase = time % 1000;
        final expected = phase < 500 ? phase / 5 : (1000 - phase) / 5;
        expect(rig.device.position, closeTo(expected, 12), reason: '$offset');
      });
    }
  });

  test('pausing brings the device to rest and nothing starts it again', () {
    withRig((async, rig) {
      rig.playScript(async, strokes(step: 500, lo: 0, hi: 100));
      rig.swap(MotionSource.manual, running: true);
      rig.run(async, 2130);
      final at = rig.device.position;
      rig.manual.running.value = false;
      rig.run(async, 200);
      expect(rig.device.position, closeTo(at, 6));
      final sent = rig.device.moves.length;
      rig.run(async, 5000);
      rig.manual.setSpeedPercent(80);
      rig.run(async, 1000);
      expect(rig.device.moves, hasLength(sent));
    });
  });

  test('a device that connects is not taken to be where the script was', () {
    withRig((async, rig) {
      rig.device.connected.value = false;
      rig.playScript(async, strokes(step: 500, lo: 0, hi: 100));
      rig.swap(MotionSource.manual, running: false);
      rig.run(async, 200);
      final sent = rig.device.moves.length;
      rig.device.connected.value = true;
      rig.run(async, 1000);
      expect(rig.device.moves, hasLength(sent), reason: 'waits to be started');
      rig.manual.running.value = true;
      // First to the low end, with time to get there.
      expect(rig.device.moves[sent].pos, 0);
      expect(rig.device.moves[sent].ms, greaterThan(500));
    });
  });

  test('a new speed applies to the stroke under way', () {
    withRig((async, rig) {
      rig.manual.setSpeedPercent(0);
      rig.swap(MotionSource.manual, running: true);
      rig.run(async, 1500); // Inside a stroke that takes over three seconds.
      final sent = rig.device.moves.length;
      rig.manual.setSpeedPercent(50);
      rig.run(async, 110);
      expect(rig.device.moves.length, greaterThan(sent));
      expect(rig.device.moves.last.ms, lessThan(500));
    });
  });

  test('Home Mode parks the device over manual control', () {
    withRig((async, rig) {
      rig.swap(MotionSource.manual, running: true);
      rig.run(async, 2000);
      rig.settings.homeDeviceEnabled.value = true;
      rig.run(async, 1000);
      expect(rig.device.position, 0);
      final sent = rig.device.moves.length;
      rig.run(async, 3000);
      expect(rig.device.moves, hasLength(sent));
      rig.settings.homeDeviceEnabled.value = false;
      rig.run(async, 3000);
      expect(rig.device.moves.length, greaterThan(sent));
    });
  });
}
