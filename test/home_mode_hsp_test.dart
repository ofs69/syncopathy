import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/hsp_rig.dart';

void main() {
  // The device reports running low on points as it plays. A report that was on
  // its way when Home Mode came on used to be answered with more of the script,
  // right behind the move that parks the device.
  test('nothing follows the move that parks a playing device', () {
    for (var seed = 0; seed < 60; seed++) {
      fakeAsync((async) {
        final rig = HspRig(seed);
        rig.playScript(async, strokes(step: 150, lo: 0, hi: 100));
        rig.run(async, rig.random.nextInt(4000));
        final mark = rig.device.log.length;
        rig.settings.homeDeviceEnabled.value = true;
        rig.run(async, 2000);
        expect(rig.sentSince(mark), ['stop', 'xpt'], reason: 'seed $seed');
        rig.dispose(async);
      });
    }
  });
}
