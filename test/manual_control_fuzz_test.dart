import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/hsp_rig.dart';

/// Everything a user can do to manual control, in any order and at any moment,
/// on links from quick to very slow. Whatever happened, the device has to end
/// up doing what the switch says.
void main() {
  final scripts = [
    strokes(step: 500, lo: 0, hi: 100),
    strokes(step: 400, lo: 20, hi: 80),
  ];

  String? play(int seed, {List<String>? trace}) {
    String? failure;
    fakeAsync((async) {
      final rig = HspRig(seed, maxLatencyMs: 40 + seed % 7 * 60);
      final r = rig.random;
      var script = scripts[0];
      rig.playScript(async, script);
      final log = rig.device.log;
      for (var step = 0; step < 14; step++) {
        final action = r.nextInt(10);
        log.add('${rig.nowMs}  ===== action $action =====');
        switch (action) {
          case 0 || 1:
            rig.takeOver();
          case 2 || 3:
            rig.handBack();
          case 4:
            if (rig.manual.active.value) {
              rig.manual.running.value = !rig.manual.running.value;
            }
          case 5:
            rig.session.paused.value = !rig.session.paused.value;
          case 6:
            rig.session.seeking.value = true;
            rig.session.rawPosition.value = 1 + r.nextInt(60).toDouble();
            rig.run(async, r.nextInt(80));
            rig.session.seeking.value = false;
          case 7:
            rig.settings.homeDeviceEnabled.value =
                !rig.settings.homeDeviceEnabled.value;
          case 8:
            rig.manual
              ..setSpeedPercent(r.nextInt(101))
              ..setZone(r.nextInt(60), 50 + r.nextInt(51))
              ..balance.value = r.nextInt(121) - 60
              ..holdLowMs.value = r.nextBool() ? 0 : r.nextInt(1000)
              ..lengthVariation.value = r.nextBool() ? 0 : r.nextInt(101)
              ..paceVariation.value = r.nextBool() ? 0 : r.nextInt(101)
              ..balanceVariation.value = r.nextBool() ? 0 : r.nextInt(101)
              ..holdVariation.value = r.nextBool() ? 0 : r.nextInt(101);
          case 9:
            script = [...scripts[r.nextInt(2)]];
            rig.open(script);
        }
        rig.run(async, r.nextInt(5) == 0 ? 3000 : r.nextInt(400));
      }
      rig.settings.homeDeviceEnabled.value = false;
      rig.run(async, 7000);
      // A seek within the first moments of playing leaves the script's clock
      // sync halfway there. That has nothing to do with manual control, and
      // each further sync, ten seconds apart, halves what is left.
      if (!rig.manual.active.value && rig.scriptProblem(script) != null) {
        rig.run(async, 32000);
      }
      failure = rig.manual.active.value
          ? rig.manualProblem()
          : rig.scriptProblem(script);
      trace?.addAll(log);
      rig.dispose(async);
    });
    return failure;
  }

  test('the device always ends up following the chosen source', () {
    const runs = 400;
    final failures = <int, String>{};
    for (var seed = 0; seed < runs; seed++) {
      if (play(seed) case final failure?) failures[seed] = failure;
    }
    if (failures.isEmpty) return;
    final MapEntry(key: seed, value: problem) = failures.entries.first;
    final trace = <String>[];
    play(seed, trace: trace);
    fail(
      '${failures.length}/$runs failed: $failures\n'
      'Seed $seed: device $problem\n'
      '${trace.skip(trace.length > 120 ? trace.length - 120 : 0).join('\n')}',
    );
  });
}
