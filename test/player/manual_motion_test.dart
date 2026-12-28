import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/funscript_algo.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/manual_drift.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/player/manual_motion.dart';

FunscriptAction _a(int at, int pos) => FunscriptAction(at: at, pos: pos);

/// Fastest move between any two neighbouring points, in positions per second.
double _topSpeed(List<FunscriptAction> points, {double rate = 1}) {
  var top = 0.0;
  for (var i = 1; i < points.length; i++) {
    final ms = (points[i].at - points[i - 1].at) / rate;
    expect(ms, greaterThan(0), reason: 'points out of order: $points');
    final speed = (points[i].pos - points[i - 1].pos).abs() / ms * 1000;
    if (speed > top) top = speed;
  }
  return top;
}

void main() {
  const stroke = ManualStroke(low: 20, high: 80, speed: 200);

  group('ManualMotion', () {
    test('smooth legs ease at both ends and count as one stroke per leg', () {
      const smooth = ManualStroke(
        low: 10,
        high: 90,
        speed: 160,
        smoothReversals: true,
        holdHighMs: 200,
        holdLowMs: 100,
      );
      final motion = ManualMotion()..start(10);
      final up = motion.extendTo(1, smooth);
      expect(up, motion.points.skip(1));
      expect(up.length, greaterThan(3));
      expect(up.last, _a(700, 90));
      expect(up[up.length - 2], _a(500, 90));
      expect(ManualMotion.positionAt(up, 125), lessThan(30));
      expect(ManualMotion.positionAt(up, 375), greaterThan(70));
      expect(motion.strokeAt(650), 0);
      expect(motion.next, (stroke: 1, upward: false));
      motion.extendTo(701, smooth);
      expect(motion.points.last, _a(1300, 10));
      expect(motion.next, (stroke: 2, upward: true));
      expect(smooth.strokesPerMinute, closeTo(60000 / 1300, 0.01));
    });

    test('smooth timing accounts for peak speed and acceleration', () {
      const smooth = ManualStroke(
        low: 0,
        high: 100,
        speed: 400,
        speedLimit: 400,
        smoothReversals: true,
      );
      expect(smooth.strokesPerMinute, 80);
      expect(smooth.limitingFactor(300), ManualSpeedLimit.slew);
      expect(
        smooth.secondsFor(10, upward: true),
        closeTo(sqrt(60 / 8000), 0.0001),
      );
      for (final rate in [0.5, 1.0, 1.75]) {
        final motion = ManualMotion(rate: rate)..start(0);
        motion.extendTo(1, smooth);
        expect(motion.points.last.at / rate, closeTo(375, 2));
        expect(
          _topSpeed(motion.points, rate: rate),
          lessThanOrEqualTo(400.001),
        );
        final cut = (150 * rate).round();
        motion.continueFrom(motion.points, cut, cut);
        motion.extendTo(cut + 1, smooth);
        expect(motion.points.last.pos, 100);
        expect(motion.next.stroke, 1);
      }
    });

    test(
      'boosted variation respects minimum travel, holds and slew limits',
      () {
        expect(ManualStroke.maxShortfall(100, 1), 80);
        expect(ManualStroke.maxShortfall(100, 1.5), 90);
        expect(ManualStroke.maxShortfall(10, 1.5), 0);
        for (final rate in [0.5, 1.0, 2.0]) {
          const varied = ManualStroke(
            low: 10,
            high: 90,
            speed: 200,
            speedLimit: 230,
            smoothReversals: true,
            holdHighMs: 100,
            holdLowMs: 100,
            lengthVariation: 1.5,
            paceVariation: 1.5,
            balanceVariation: 1.5,
            holdVariation: 1.5,
          );
          final motion = ManualMotion(drift: ManualDrift(Random(3)), rate: rate)
            ..start(10);
          final holds = <int>[];
          for (var i = 0; i < 200; i++) {
            final start = motion.points.last;
            final leg = motion.extendTo(start.at + 1, varied);
            final end = leg.last;
            expect((end.pos - start.pos).abs(), greaterThanOrEqualTo(10));
            expect(end.pos, inInclusiveRange(10, 90));
            final before = leg[leg.length - 2];
            holds.add(before.pos == end.pos ? end.at - before.at : 0);
            expect(
              _topSpeed([start, ...leg], rate: rate),
              lessThanOrEqualTo(230.001),
            );
          }
          expect(holds.reduce(min), 0);
          expect(holds.reduce(max) / rate, inInclusiveRange(201, 251));
        }
      },
    );

    test('alternates evenly between the ends of the zone', () {
      final motion = ManualMotion()..start(20);
      motion.extendTo(3000, stroke);
      expect(motion.points.take(5), [
        _a(0, 20),
        _a(300, 80),
        _a(600, 20),
        _a(900, 80),
        _a(1200, 20),
      ]);
      expect(motion.points.last.at, greaterThanOrEqualTo(3000));
      expect(motion.extendTo(3000, stroke), isEmpty);
    });

    test('lays strokes out for the rate of the stream they run in', () {
      final motion = ManualMotion(rate: 0.5)..start(20);
      motion.extendTo(400, stroke);
      expect(motion.points[1], _a(150, 80));
    });

    test('never asks for a stroke the motor cannot follow', () {
      const buzz = ManualStroke(
        low: 40,
        high: 50,
        speed: ManualControl.maxSpeed,
      );
      final motion = ManualMotion()..start(40);
      motion.extendTo(1000, buzz);
      final strokeMs = motion.points[1].at;
      expect(
        strokeMs,
        greaterThanOrEqualTo(FunscriptAlgorithms.kinematicMinTime(10) * 1000),
      );
      expect(buzz.strokesPerMinute, closeTo(30000 / strokeMs, 5));
    });

    test('shares the time unevenly without changing the rhythm', () {
      const even = ManualStroke(low: 20, high: 80, speed: 100);
      const uneven = ManualStroke(low: 20, high: 80, speed: 100, balance: 0.5);
      final motion = ManualMotion()..start(20);
      motion.extendTo(1500, uneven);
      expect(motion.points.take(3), [_a(0, 20), _a(900, 80), _a(1200, 20)]);
      expect(uneven.strokesPerMinute, closeTo(even.strokesPerMinute, 0.1));
    });

    test('the quick way of an uneven stroke keeps to the limit', () {
      const uneven = ManualStroke(
        low: 0,
        high: 100,
        speed: 300,
        speedLimit: 400,
        balance: 0.6,
      );
      final motion = ManualMotion()..start(0);
      motion.extendTo(3000, uneven);
      expect(_topSpeed(motion.points), lessThanOrEqualTo(400));
    });

    test('rests at the ends it is told to', () {
      const resting = ManualStroke(
        low: 20,
        high: 80,
        speed: 200,
        holdHighMs: 100,
      );
      final motion = ManualMotion()..start(20);
      motion.extendTo(900, resting);
      expect(motion.points.take(5), [
        _a(0, 20),
        _a(300, 80),
        _a(400, 80),
        _a(700, 20),
        _a(1000, 80),
      ]);
      expect(resting.strokesPerMinute, closeTo(60 / 0.7, 0.1));
    });

    test('length drifts from stroke to stroke, inside the zone', () {
      const varied = ManualStroke(
        low: 20,
        high: 80,
        speed: 200,
        lengthVariation: 1,
      );
      for (var seed = 0; seed < 20; seed++) {
        final motion = ManualMotion(drift: ManualDrift(Random(seed)))
          ..start(20);
        while (motion.points.last.at < 100000) {
          motion.extendTo(100000, varied);
        }
        final positions = motion.points.skip(1).map((p) => p.pos).toList();
        expect(positions.every((p) => p >= 20 && p <= 80), isTrue);
        final lengths = [
          for (var i = 1; i < positions.length; i++)
            (positions[i] - positions[i - 1]).abs(),
        ];
        // Down to a fifth and never to nothing, and up to most of it.
        expect(lengths.reduce(min), inInclusiveRange(11, 25));
        expect(lengths.reduce(max), greaterThan(35));
        // A drift: one stroke is much like the last in the same direction.
        for (var i = 2; i < positions.length; i++) {
          expect((positions[i] - positions[i - 2]).abs(), lessThan(30));
        }
      }
    });

    test('pace drifts from stroke to stroke, within the limit', () {
      const varied = ManualStroke(
        low: 0,
        high: 100,
        speed: 200,
        speedLimit: 250,
        paceVariation: 1,
      );
      final motion = ManualMotion(drift: ManualDrift(Random(1)))..start(0);
      motion.extendTo(100000, varied);
      final times = [
        for (var i = 1; i < motion.points.length; i++)
          motion.points[i].at - motion.points[i - 1].at,
      ];
      expect(_topSpeed(motion.points), lessThanOrEqualTo(250));
      expect(times.reduce(max), inInclusiveRange(750, 1251));
      expect(times.reduce(min), inInclusiveRange(400, 430));
      for (var i = 1; i < times.length; i++) {
        expect((times[i] - times[i - 1]).abs(), lessThan(420));
      }
    });

    test('a narrow zone does not shrink to a buzz', () {
      const narrow = ManualStroke(
        low: 40,
        high: 50,
        speed: 100,
        lengthVariation: 1,
      );
      final motion = ManualMotion()..start(40);
      motion.extendTo(5000, narrow);
      expect(motion.points.map((p) => p.pos).toSet(), {40, 50});
    });

    for (final restMs in [0, 100]) {
      test('strokes planned anew keep their place in the drift, resting '
          '$restMs ms', () {
        final varied = ManualStroke(
          low: 0,
          high: 100,
          speed: 200,
          holdHighMs: restMs,
          lengthVariation: 1,
          paceVariation: 1,
        );
        List<FunscriptAction> turnsAfter(
          List<FunscriptAction> points,
          int cut,
        ) => [
          for (var i = 1; i < points.length; i++)
            if (points[i].at > cut && points[i].pos != points[i - 1].pos)
              points[i],
        ];
        final drift = ManualDrift(Random(1));
        final motion = ManualMotion(drift: drift)
          ..start(0)
          ..extendTo(20000, varied);
        final undisturbed = ManualMotion(drift: drift)..start(0);
        while (undisturbed.points.last.at < 40000) {
          undisturbed.extendTo(40000, varied);
        }
        final all = turnsAfter(
          undisturbed.points,
          0,
        ).map((p) => p.pos).toList();
        expect(all.toSet().length, greaterThan(10));
        // Again and again, wherever the device is: on the way or at rest.
        for (var now = 1000; now < 14000; now += 370) {
          final was = turnsAfter(motion.points, now + 250);
          motion
            ..continueFrom(motion.points, now, now + 250)
            ..extendTo(20000, varied);
          final after = turnsAfter(motion.points, now + 250);
          final positions = after.map((p) => p.pos).take(8).toList();
          // Exactly the strokes that were to come, none skipped or repeated.
          expect(all.join(' '), contains(positions.join(' ')));
          if (restMs > 0) continue; // What is left of a rest is dropped.
          // A turn that is as good as reached counts as made.
          final same = was.firstWhere((p) => p.pos == after.first.pos);
          // In the time it had left, unless the motor needs longer for a move
          // that short.
          final cut = now + 250;
          final left =
              after.first.pos - ManualMotion.positionAt(motion.points, cut);
          final least = FunscriptAlgorithms.kinematicMinTime(left.abs()) * 1000;
          final planned = same.at - cut;
          expect(after.first.at - cut, lessThan(max(planned, least) + 8));
          // A little sooner when the change before had stretched this stroke.
          expect(after.first.at - cut, greaterThan(planned - 40));
        }
      });
    }

    test('bounds how many strokes one call adds', () {
      final motion = ManualMotion()..start(20);
      expect(
        motion.extendTo(10000000, stroke),
        hasLength(ManualMotion.maxStrokes),
      );
    });

    test('smooth batches stay within budget and finish the last hold', () {
      const smooth = ManualStroke(
        low: 0,
        high: 100,
        speed: 150,
        smoothReversals: true,
        holdLowMs: 120,
        holdHighMs: 120,
      );
      final motion = ManualMotion()..start(0);
      for (var batch = 0; batch < 2; batch++) {
        final points = motion.extendTo(10000000, smooth);
        expect(points.length, lessThanOrEqualTo(ManualMotion.maxStrokes));
        expect(points.last.pos, anyOf(0, 100));
        final before = points[points.length - 2];
        expect(points.last.pos, before.pos);
        expect(points.last.at - before.at, 120);
      }
    });

    test('carries on from a script in the direction it is moving', () {
      final script = [_a(0, 0), _a(1000, 100), _a(2000, 0)];
      final up = ManualMotion()..continueFrom(script, 400, 500);
      up.extendTo(2000, stroke);
      expect(up.points.take(3), [_a(0, 0), _a(500, 50), _a(650, 80)]);

      final down = ManualMotion()..continueFrom(script, 1400, 1500);
      down.extendTo(3000, stroke);
      expect(down.points[down.points.indexOf(_a(1500, 50)) + 1].pos, 20);
      expect(_topSpeed(down.points), lessThanOrEqualTo(201));
    });

    test('comes back into the zone from outside it', () {
      final script = [_a(0, 0), _a(1000, 100), _a(2000, 100)];
      final motion = ManualMotion()..continueFrom(script, 900, 1000);
      motion.extendTo(3000, stroke);
      final after = motion.points.skipWhile((p) => p.at <= 1000).toList();
      expect(after.first.pos, 20);
      expect(after.every((p) => p.pos == 20 || p.pos == 80), isTrue);
    });

    test('keeps the path behind a playhead that may be running late', () {
      final script = [_a(0, 0), _a(300, 100), _a(600, 0), _a(900, 100)];
      // 50 ms past a reversal: a device 100 ms behind is still before it.
      expect(ManualMotion.leadIn(script, 650, 750).first, _a(300, 100));
    });

    test('sends no negative times', () {
      final shifted = [_a(-400, 0), _a(100, 50), _a(600, 0)];
      final lead = ManualMotion.leadIn(shifted, 0, 200);
      expect(lead, [_a(0, 40), _a(100, 50), _a(200, 40)]);
    });

    test('rejoins a script without exceeding the speed it is given', () {
      final script = [
        for (var i = 0; i < 200; i++) _a(i * 250, i.isEven ? 0 : 100),
      ];
      for (var now = 1000; now < 2000; now += 10) {
        final manual = ManualMotion()..start(20);
        manual.extendTo(6000, stroke);
        final (:points, :resumeAfter) = ManualMotion.rejoin(
          actions: manual.points,
          script: script,
          now: now,
          cut: now + 250,
          rate: 1,
          maxSpeed: 300,
        );
        // Positions are whole numbers, which costs up to 1 per 50 ms.
        expect(_topSpeed(points), lessThanOrEqualTo(320));
        expect(resumeAfter - now, lessThanOrEqualTo(250 + 400));
        expect(
          points.last.pos,
          ManualMotion.positionAt(script, resumeAfter).round(),
        );
      }
    });
  });

  group('recentSpeed', () {
    final strokes = [
      for (var i = 0; i <= 40; i++) _a(i * 500, i.isEven ? 0 : 100),
    ];

    test('is the speed the strokes are felt at', () {
      expect(ManualMotion.recentSpeed(strokes, 10000, 1), closeTo(200, 1));
      expect(ManualMotion.recentSpeed(strokes, 10000, 1.5), closeTo(300, 1));
    });

    test('ignores holds between strokes', () {
      final held = [
        for (var i = 0; i < 20; i++) ...[
          _a(i * 1000, 0),
          _a(i * 1000 + 250, 100),
          _a(i * 1000 + 500, 0),
        ],
      ];
      expect(ManualMotion.recentSpeed(held, 10000, 1), closeTo(400, 5));
    });

    test('is null while the script is still', () {
      expect(ManualMotion.recentSpeed([], 1000, 1), isNull);
      expect(ManualMotion.recentSpeed(strokes, 0, 1), isNull);
      expect(ManualMotion.recentSpeed(strokes, 60000, 1), isNull);
      // A minute-long creep to the next stroke is not a rhythm either.
      final creep = [_a(0, 0), _a(60000, 100)];
      expect(ManualMotion.recentSpeed(creep, 30000, 1), isNull);
    });
  });

  group('ManualControl', () {
    test('keeps the zone wide enough by stopping the end that moved', () {
      final manual = ManualControl()..setZone(20, 80);
      manual.setZone(75, 80);
      expect(manual.zone.value, (low: 70, high: 80));
      manual.setZone(70, 72);
      expect(manual.zone.value, (low: 70, high: 80));
      manual.setZone(-5, 120);
      expect(manual.zone.value, (low: 0, high: 100));
      manual.setZone(100, 100);
      expect(manual.zone.value, (low: 90, high: 100));
    });

    test('shifts the zone without changing its width', () {
      final manual = ManualControl()..setZone(20, 50);
      manual.shiftZone(5);
      expect(manual.zone.value, (low: 25, high: 55));
      manual.shiftZone(90);
      expect(manual.zone.value, (low: 70, high: 100));
      manual.shiftZone(-200);
      expect(manual.zone.value, (low: 0, high: 30));
    });

    test('the speed slider spans 30 to 600 positions per second', () {
      expect(ManualControl.speedAt(0), 30);
      expect(ManualControl.speedAt(50), 315);
      expect(ManualControl.speedAt(100), 600);
    });

    test('only the tighter limit on the quicker leg is shown', () {
      const stroke = ManualStroke(
        low: 0,
        high: 100,
        speed: 400,
        speedLimit: 400,
      );
      expect(stroke.limitingFactor(400), isNull);
      expect(stroke.limitingFactor(600), ManualSpeedLimit.slew);
      const short = ManualStroke(low: 0, high: 20, speed: 400, speedLimit: 400);
      expect(short.limitingFactor(600), ManualSpeedLimit.motor);
      const uneven = ManualStroke(
        low: 0,
        high: 100,
        speed: 300,
        speedLimit: 400,
        balance: -0.5,
      );
      expect(uneven.limitingFactor(300), ManualSpeedLimit.slew);
    });

    test('matching a speed finds the slider position for it', () {
      final manual = ManualControl();
      for (final speed in [30.0, 100.0, 250.0, 500.0, 600.0]) {
        manual.matchSpeed(speed);
        expect(
          ManualControl.speedAt(manual.speedPercent.value),
          closeTo(speed, 3),
        );
      }
      manual.matchSpeed(2000);
      expect(manual.speedPercent.value, 100);
    });
  });

  group('SettingsModel.manualStroke', () {
    test('honours invert and the slew rate limit', () {
      final settings = SettingsModel();
      settings.manual
        ..setZone(10, 40)
        ..setSpeedPercent(100);
      expect(
        settings.manualStroke.value,
        const ManualStroke(low: 10, high: 40, speed: 600),
      );
      settings.manual
        ..balance.value = 30
        ..holdLowMs.value = 200;
      settings.invert.value = true;
      expect(
        settings.manualStroke.value,
        const ManualStroke(
          low: 60,
          high: 90,
          speed: 600,
          balance: -0.3,
          holdHighMs: 200,
        ),
      );
      settings.slewMaxRateOfChange.value = 200;
      expect(settings.manualStroke.value.speed, 200);
      // Half the slide, so each position is half as far to travel.
      settings.max.value = 50;
      expect(settings.manualStroke.value.speed, 400);
    });

    test('Home Mode overrides whichever source is chosen', () {
      final settings = SettingsModel();
      expect(settings.deviceDriver.value, DeviceDriver.script);
      settings.manual.source.value = MotionSource.manual;
      expect(settings.deviceDriver.value, DeviceDriver.manual);
      settings.homeDeviceEnabled.value = true;
      expect(settings.deviceDriver.value, DeviceDriver.home);
      settings.homeDeviceEnabled.value = false;
      expect(settings.deviceDriver.value, DeviceDriver.manual);
    });
  });
}
