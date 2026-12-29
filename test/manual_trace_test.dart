import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_trace.dart';
import 'package:syncopathy/player/manual_motion.dart';

import 'support/hsp_rig.dart';

FunscriptAction _a(int at, int pos) => FunscriptAction(at: at, pos: pos);

const _next = (stroke: 0, upward: true);

void main() {
  group('ManualTrace', () {
    test('goes on from the script it took over from', () {
      fakeAsync((async) {
        final trace = ManualTrace()
          ..takeOver([_a(9000, 0), _a(9500, 100), _a(10500, 0)], 10000, 1)
          ..plan(
            [_a(9500, 100), _a(10250, 25), _a(11000, 100)],
            10000,
            1,
            next: _next,
          );
        expect(trace.points.value, [
          _a(-1000, 0),
          _a(-500, 100),
          _a(250, 25),
          _a(1000, 100),
        ]);
        expect(trace.running.value, isTrue);
        async.elapse(const Duration(milliseconds: 400));
        expect(trace.nowMs, 400);
      });
    });

    test('is in real time, whatever the rate of the stream', () {
      fakeAsync((async) {
        final trace = ManualTrace()
          ..plan([_a(0, 0), _a(500, 100)], 0, 0.5, next: _next);
        expect(trace.points.value, [_a(0, 0), _a(1000, 100)]);
      });
    });

    test('keeps the way that led here when the plan changes', () {
      fakeAsync((async) {
        final trace = ManualTrace()
          ..plan(
            [_a(0, 0), _a(500, 100), _a(1000, 0), _a(1500, 100)],
            0,
            1,
            next: _next,
          );
        async.elapse(const Duration(milliseconds: 1250));
        trace.plan(
          [_a(1000, 0), _a(1500, 100), _a(1800, 50)],
          1250,
          1,
          next: _next,
        );
        expect(trace.points.value, [
          _a(0, 0),
          _a(500, 100),
          _a(1000, 0),
          _a(1500, 100),
          _a(1800, 50),
        ]);
      });
    });

    test('stands still while the device does, and forgets old strokes', () {
      fakeAsync((async) {
        final trace = ManualTrace()
          ..plan([_a(0, 0), _a(1000, 100)], 0, 1, next: _next);
        async.elapse(const Duration(milliseconds: 500));
        trace.stop(50);
        async.elapse(const Duration(seconds: 5));
        expect(trace.nowMs, 500);
        expect(trace.running.value, isFalse);
        expect(trace.points.value, [_a(0, 0), _a(500, 50)]);

        trace.plan([_a(0, 50), _a(500, 100)], 0, 1, next: _next);
        expect(trace.points.value.last, _a(1000, 100));
        async.elapse(const Duration(seconds: 20));
        trace.plan([_a(0, 100), _a(500, 0)], 0, 1, next: _next);
        expect(trace.points.value.length, lessThanOrEqualTo(3));
      });
    });
  });

  test('the graph knows the strokes to come, also after a pause', () {
    fakeAsync((async) {
      final rig = HspRig(5);
      rig.manual
        ..lengthVariation.value = 100
        ..paceVariation.value = 100
        ..setSpeedPercent(60);
      rig.playScript(async, strokes(step: 400, lo: 0, hi: 100));
      rig.takeOver();
      rig.run(async, 2000);
      final trace = rig.manual.trace;
      final seen = <int>{};
      for (var i = 0; i < 20; i++) {
        if (i == 10) {
          rig.manual.running.value = false;
          rig.run(async, 1500);
          expect(trace.running.value, isFalse);
        }
        final last = trace.points.value.last;
        final motion = ManualMotion(
          drift: trace.drift,
          firstStroke: trace.next.stroke,
        )..start(last.pos, upward: trace.next.upward);
        motion.extendTo(8000, rig.settings.manualStroke.value);
        final expected = [
          for (final p in motion.points.skip(1).take(4))
            _a(last.at + p.at, p.pos),
        ];
        if (i == 10) rig.manual.running.value = true;
        rig.run(async, 1200);
        final made = trace.points.value.where((p) => p.at > last.at).take(2);
        expect(made, isNotEmpty);
        for (final (n, p) in made.indexed) {
          expect(p.pos, expected[n].pos);
          expect(p.at, closeTo(expected[n].at, 3));
          seen.add(p.pos);
        }
        expect(rig.manualProblem(), isNull);
      }
      expect(seen.length, greaterThan(5));
      rig.dispose(async);
    });
  });

  test('the graph follows the device, and joins the script again', () {
    final script = strokes(step: 400, lo: 0, hi: 100);
    fakeAsync((async) {
      final rig = HspRig(3);
      rig.playScript(async, script);
      rig.takeOver();
      for (var i = 0; i < 20; i++) {
        rig.run(async, 370);
        expect(rig.manualProblem(), isNull);
      }
      expect(rig.manual.trace.handover.value, isNull);
      rig.handBack();
      final handover = rig.manual.trace.handover.value!;
      expect(handover.at, closeTo(rig.timesource.currentRawMs, 50));
      expect(handover.path.first.at, lessThan(handover.at - 5000));
      // Meets the script where it leaves off, and never goes back in time.
      expect(
        handover.path.last.pos,
        closeTo(ManualMotion.positionAt(script, handover.resumeAfter), 1),
      );
      for (var i = 1; i < handover.path.length; i++) {
        expect(
          handover.path[i].at,
          greaterThanOrEqualTo(handover.path[i - 1].at),
        );
      }
      expect(rig.manual.trace.running.value, isFalse);
      rig.dispose(async);
    });
  });
}
