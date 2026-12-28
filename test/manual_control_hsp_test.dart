import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/player/handy_native_hsp_mixin.dart';

import 'support/hsp_rig.dart';

void main() {
  final script = strokes(step: 500, lo: 0, hi: 100); // 200 positions/s

  void withRig(int seed, void Function(FakeAsync async, HspRig rig) body) {
    fakeAsync((async) {
      final rig = HspRig(seed);
      body(async, rig);
      rig.dispose(async);
    });
  }

  test(
    'smooth short strokes stay buffered and switch back to straight strokes',
    () {
      withRig(1, (async, rig) {
        rig.playScript(async, script);
        rig.manual
          ..setZone(40, 50)
          ..setSpeedPercent(100)
          ..smoothReversals.value = true;
        rig.takeOver();
        rig.run(async, 6000);
        final upcoming = rig.device.points.where(
          (p) => p.at > rig.device.currentTime,
        );
        expect(upcoming.any((p) => p.pos > 40 && p.pos < 50), isTrue);
        expect(upcoming.every((p) => p.pos >= 40 && p.pos <= 50), isTrue);
        expect(
          rig.device.points.last.at - rig.device.currentTime,
          greaterThan(500),
        );
        rig.manual.smoothReversals.value = false;
        rig.run(async, 3000);
        expect(rig.manualProblem(), isNull);
      });
    },
  );

  test('taking over a playing script never stops the device', () {
    for (var seed = 0; seed < 40; seed++) {
      withRig(seed, (async, rig) {
        rig.playScript(async, script);
        rig.run(async, seed * 37);
        rig.manual
          ..setZone(10, 60)
          ..matchSpeed(200);
        final mark = rig.device.log.length;
        final from = rig.path.length;

        rig.takeOver();
        rig.run(async, 6000);

        expect(rig.manualProblem(), isNull, reason: rig.device.log.join('\n'));
        final motion = rig.motionSince(from);
        expect(motion.stopped, isFalse);
        expect(motion.topSpeed, lessThan(260), reason: 'seed $seed');
        // Same stream, same mode: strokes are all it takes.
        expect(rig.sentSince(mark).toSet(), {'add', 'play'});
      });
    }
  });

  test('handing back meets the script without stopping the device', () {
    for (var seed = 0; seed < 40; seed++) {
      withRig(seed, (async, rig) {
        rig.playScript(async, script);
        rig.manual.setZone(10, 60);
        rig.takeOver();
        rig.run(async, 3000 + seed * 37);
        final mark = rig.device.log.length;
        final from = rig.path.length;

        rig.handBack();
        rig.run(async, 900);
        expect(
          rig.scriptProblem(script),
          isNull,
          reason: 'seed $seed\n${rig.device.log.skip(mark).join('\n')}',
        );
        rig.run(async, 5000);
        expect(rig.scriptProblem(script), isNull);

        final motion = rig.motionSince(from);
        expect(motion.stopped, isFalse);
        // 300 is what the way back is held to.
        expect(motion.topSpeed, lessThan(360), reason: 'seed $seed');
        final sent = rig.sentSince(mark).toSet();
        expect(sent, isNot(contains('setup')));
        expect(sent, isNot(contains('stop')));
        expect(sent, isNot(contains('pause')));
      });
    }
  });

  test('handing back after the video moved on puts the clock right', () {
    for (final jumpTo in [3.0, 80.0]) {
      withRig(5, (async, rig) {
        rig.playScript(async, script);
        rig.takeOver();
        rig.run(async, 2000);
        rig.session.seeking.value = true;
        rig.session.rawPosition.value = jumpTo;
        rig.session.seeking.value = false;
        rig.run(async, 2000);
        expect(rig.manualProblem(), isNull, reason: 'seeking is not a stop');
        final from = rig.path.length;

        rig.handBack();
        rig.run(async, 1000);
        expect(rig.scriptProblem(script), isNull, reason: 'to $jumpTo');
        expect(rig.motionSince(from).stopped, isFalse);
        rig.run(async, 5000);
        expect(rig.scriptProblem(script), isNull);
      });
    }
  });

  test('seeking back to before the hand-over refills the device', () {
    withRig(5, (async, rig) {
      rig.playScript(async, script);
      rig.takeOver();
      rig.run(async, 1500);
      rig.handBack();
      rig.run(async, 1500);
      rig.session.seeking.value = true;
      // Inside the actions the hand-over was cut from, but before the cut.
      rig.session.rawPosition.value -= 5;
      rig.session.seeking.value = false;
      rig.run(async, 3000);
      expect(
        rig.scriptProblem(script),
        isNull,
        reason: rig.device.log.join('\n'),
      );
    });
  });

  test('a paused video leaves manual control alone, and is honoured after', () {
    withRig(3, (async, rig) {
      rig.playScript(async, script);
      rig.takeOver();
      rig.run(async, 1000);
      rig.session.paused.value = true;
      final from = rig.path.length;
      rig.run(async, 5000);
      expect(rig.manualProblem(), isNull);
      expect(rig.motionSince(from).stopped, isFalse);

      rig.handBack();
      rig.run(async, 1500);
      expect(rig.playing, isFalse);
      rig.session.paused.value = false;
      rig.run(async, 2500);
      expect(rig.scriptProblem(script), isNull);
    });
  });

  test('works with nothing open, and pauses and starts again', () {
    withRig(9, (async, rig) {
      rig.run(async, 500);
      rig.manual.setZone(30, 70);
      rig.takeOver();
      rig.run(async, 4000);
      expect(rig.manualProblem(), isNull, reason: rig.device.log.join('\n'));

      rig.manual.running.value = false;
      rig.run(async, 500);
      expect(rig.playing, isFalse);
      final rested = rig.position;

      rig.run(async, 10000);
      expect(rig.playing, isFalse, reason: 'nothing may start it but the user');

      rig.manual.running.value = true;
      rig.run(async, 200);
      expect(rig.position, closeTo(rested, 25), reason: 'starts where it was');
      rig.run(async, 3000);
      expect(rig.manualProblem(), isNull);

      rig.handBack();
      rig.run(async, 1000);
      expect(rig.playing, isFalse);
    });
  });

  test('changes reach the device at once, and not once per pixel', () {
    withRig(4, (async, rig) {
      rig.playScript(async, script);
      rig.takeOver();
      rig.run(async, 1000);
      final mark = rig.device.log.length;
      final from = rig.path.length;
      // Two seconds of dragging the speed slider, a new value every 10 ms.
      for (var i = 0; i < 200; i++) {
        rig.manual.setSpeedPercent(20 + i ~/ 5);
        rig.run(async, 10);
      }
      expect(
        rig.sentSince(mark).where((command) => command == 'add').length,
        lessThan(20),
      );
      rig.manual.setZone(40, 60);
      rig.run(async, 1500);
      expect(rig.manualProblem(), isNull, reason: rig.device.log.join('\n'));
      expect(rig.motionSince(from).stopped, isFalse);
      expect(rig.motionSince(from).topSpeed, lessThan(400));
    });
  });

  test('keeps to the rate of the stream it took over', () {
    withRig(6, (async, rig) {
      rig.playScript(async, script, speed: 0.75);
      rig.manual
        ..setZone(0, 100)
        ..matchSpeed(200);
      rig.takeOver();
      rig.run(async, 2000);
      final from = rig.path.length;
      rig.run(async, 4000);
      expect(rig.manualProblem(), isNull);
      expect(rig.motionSince(from).topSpeed, closeTo(200, 15));
      rig.handBack();
      rig.run(async, 1500);
      expect(rig.scriptProblem(script), isNull);
    });
  });

  test('a looping video neither loops the strokes nor stops looping', () {
    withRig(8, (async, rig) {
      rig.session.loopFile.value = true;
      rig.playScript(async, script);
      expect(rig.device.loop, isTrue);
      rig.takeOver();
      rig.run(async, 2000);
      expect(rig.manualProblem(), isNull);
      rig.handBack();
      rig.run(async, 2000);
      expect(rig.device.loop, isTrue);
      expect(rig.scriptProblem(script), isNull);
    });
  });

  test('a start on a slow link is not sent over and over', () {
    fakeAsync((async) {
      final rig = HspRig(3, minLatencyMs: 300, maxLatencyMs: 900);
      rig.run(async, 2000);
      final setups = rig.device.setupsSent.length;
      rig.takeOver();
      rig.run(async, 10000);
      expect(rig.manualProblem(), isNull, reason: rig.device.log.join('\n'));
      expect(rig.device.setupsSent.length - setups, 1);
      rig.dispose(async);
    });
  });

  test('stopping the Handy at the device pauses manual control', () {
    withRig(2, (async, rig) {
      rig.playScript(async, script);
      rig.takeOver();
      rig.run(async, 2000);
      rig.device.playState = HspStateAdapterPlayState.hspStateStopped;
      rig.device.reported.value = rig.device.snapshot();
      rig.run(async, 5000);
      expect(rig.manual.running.value, isFalse);
      expect(rig.playing, isFalse);
      rig.manual.running.value = true;
      rig.run(async, 3000);
      expect(rig.manualProblem(), isNull);
    });
  });

  test('Home Mode parks over manual control and gives it back', () {
    withRig(1, (async, rig) {
      rig.playScript(async, script);
      rig.takeOver();
      rig.run(async, 2000);
      rig.settings.homeDeviceEnabled.value = true;
      rig.run(async, 1000);
      expect(rig.device.streamId, 0, reason: 'parked outside HSP');
      final mark = rig.device.log.length;
      rig.run(async, 3000);
      expect(rig.sentSince(mark), isEmpty, reason: 'no strokes while parked');
      rig.settings.homeDeviceEnabled.value = false;
      rig.run(async, 3000);
      expect(rig.manualProblem(), isNull, reason: rig.device.log.join('\n'));
    });
  });

  test('a lost link or a disposed backend sends no more strokes', () {
    for (final lose in <void Function(HspRig)>[
      (rig) => rig.backend.connected.value = false,
      (rig) => rig.backend.dispose(),
    ]) {
      withRig(1, (async, rig) {
        rig.playScript(async, script);
        rig.takeOver();
        rig.run(async, 1000);
        lose(rig);
        final mark = rig.device.log.length;
        rig.manual.setSpeedPercent(90);
        async.elapse(const Duration(seconds: 10));
        expect(rig.sentSince(mark), isEmpty);
      });
    }
  });

  test('the script picks up as before when it changed in the meantime', () {
    final other = strokes(step: 400, lo: 20, hi: 80);
    withRig(7, (async, rig) {
      rig.playScript(async, script);
      rig.takeOver();
      rig.run(async, 1000);
      rig.open(<FunscriptAction>[...other]);
      rig.session.rawPosition.value = 2;
      rig.run(async, 2000);
      expect(
        rig.manualProblem(),
        isNull,
        reason: 'a new video changes nothing',
      );
      rig.handBack();
      rig.run(async, 1500);
      expect(rig.scriptProblem(other), isNull);
    });
  });
}
