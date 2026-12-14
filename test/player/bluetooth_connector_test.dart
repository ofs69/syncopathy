import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/player/bluetooth_connector.dart';
import 'package:syncopathy/player/handy_ble.dart';
import 'package:universal_ble/universal_ble.dart';

class _Device extends Fake implements BleDevice {
  @override
  String get name => 'fixture';
}

class _Link extends Fake implements BtDevice {}

class _Adapter implements BluetoothAdapter {
  final events = StreamController<BleDevice>.broadcast();
  final started = Completer<void>();
  final restarted = Completer<void>();
  final stopped = Completer<void>();
  final attempted = Completer<void>();
  final connecting = Completer<void>();
  final link = _Link();
  int starts = 0, stops = 0, disconnects = 0, discoveries = 0;
  final timeouts = <Duration>[];

  @override
  Stream<BleDevice> get scanStream => events.stream;

  @override
  Future<void> startScan(String serviceId) async {
    if (++starts == 1) {
      started.complete();
    } else {
      restarted.complete();
    }
  }

  @override
  Future<void> stopScan() async {
    if (++stops == 1) stopped.complete();
  }

  @override
  Future<void> connect(BleDevice device, Duration timeout) {
    timeouts.add(timeout);
    if (!attempted.isCompleted) attempted.complete();
    return connecting.future;
  }

  @override
  Future<BtDevice> discover(
    BleDevice device,
    String serviceId,
    String txId,
    String rxId,
  ) async {
    discoveries++;
    return link;
  }

  @override
  Future<void> disconnect(BleDevice device) async {
    disconnects++;
  }
}

void main() {
  late _Adapter adapter;
  late BluetoothConnector connector;
  setUp(() {
    adapter = _Adapter();
    connector = BluetoothConnector.withAdapter(adapter);
    addTearDown(adapter.events.close);
  });

  Future<BtDevice?> scan(Completer<void> cancel) =>
      connector.scanForDevice('service', 'tx', 'rx', cancelled: cancel.future);

  test(
    'cancelling waits for a stale link to close before a fresh scan',
    () async {
      final cancel = Completer<void>();
      final first = scan(cancel);
      await adapter.started.future;
      adapter.events
        ..add(_Device())
        ..add(_Device());
      await adapter.attempted.future;
      expect(adapter.timeouts, [const Duration(seconds: 10)]);
      cancel.complete();
      final nextCancel = Completer<void>();
      final next = scan(nextCancel);
      await adapter.stopped.future;
      expect(adapter.stops, 1);
      expect(adapter.starts, 1);
      adapter.connecting.complete();
      expect(await first, isNull);
      expect(adapter.disconnects, 1);
      expect(adapter.discoveries, 0);
      await adapter.restarted.future;
      expect(adapter.starts, 2);
      adapter.events.add(_Device());
      expect(await next, same(adapter.link));
      expect(adapter.disconnects, 1);
      expect(adapter.stops, 2);
      expect(adapter.events.hasListener, isFalse);
      nextCancel.complete();
    },
  );

  test(
    'scan deadline rejects late results and disconnects the device',
    () async {
      final cancel = Completer<void>();
      final result = connector.scanForDevice(
        'service',
        'tx',
        'rx',
        cancelled: cancel.future,
        scanTimeout: const Duration(milliseconds: 100),
      );
      await adapter.started.future;
      adapter.events.add(_Device());
      await adapter.attempted.future;
      await adapter.stopped.future;
      expect(adapter.stops, 1);
      adapter.connecting.complete();
      expect(await result, isNull);
      expect(adapter.disconnects, 1);
      expect(adapter.discoveries, 0);
      expect(adapter.events.hasListener, isFalse);
      cancel.complete();
    },
  );

  test('cancellation during an idle scan removes the listener', () async {
    final cancel = Completer<void>();
    final result = scan(cancel);
    await adapter.started.future;
    cancel.complete();
    expect(await result, isNull);
    expect(adapter.stops, 1);
    expect(adapter.events.hasListener, isFalse);
  });

  test('worker cleanup is safe before and during startup', () async {
    await ProtobufWorker().dispose();
    final worker = ProtobufWorker();
    final startup = worker.spawn();
    await worker.dispose();
    await startup;
    await expectLater(worker.serializedStream, emitsDone);
    await expectLater(worker.deserializeStream, emitsDone);
  });
}
