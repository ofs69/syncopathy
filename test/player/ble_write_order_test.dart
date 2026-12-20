import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/player/bluetooth_connector.dart';
import 'package:syncopathy/player/handy_ble.dart';
import 'package:universal_ble/universal_ble.dart';

class _DelayedWritePlatform extends Fake implements UniversalBlePlatform {
  final submitted = <int>[];
  final release = Completer<void>();

  @override
  bool get hasAddressDeviceIds => true;

  @override
  Future<void> writeValue(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
    BleOutputProperty bleOutputProperty,
  ) async {
    submitted.add(value.single);
    if (value.single == 1) await release.future;
  }
}

void main() {
  test(
    'Windows queues HSP writes per device even without GATT responses',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final platform = _DelayedWritePlatform();
      UniversalBle.setInstance(platform);
      BluetoothConnector();

      Future<void> send(int id, {String target = 'handy'}) =>
          UniversalBle.write(
            target,
            HandyBle.serviceUuid,
            HandyBle.txUuid,
            Uint8List.fromList([id]),
            withoutResponse: true,
          );

      final first = send(1);
      final second = send(2);
      try {
        await send(3, target: 'other').timeout(const Duration(seconds: 2));
        expect(platform.submitted, [1, 3]);
      } finally {
        platform.release.complete();
        await Future.wait([first, second]);
      }
      expect(platform.submitted, [1, 3, 2]);
    },
  );
}
