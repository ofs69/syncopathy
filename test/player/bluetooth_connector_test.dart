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
  int connectFailures = 0, discoveryFailures = 0;
  bool failToStart = false;
  final timeouts = <Duration>[];

  @override
  Stream<BleDevice> get scanStream => events.stream;

  @override
  Future<void> startScan(String serviceId) async {
    if (failToStart) throw StateError('radio unavailable');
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
    if (timeouts.length <= connectFailures) throw StateError('connect');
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
    if (discoveries <= discoveryFailures) throw StateError('discovery');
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

  test('LAN setup never retries a failed GATT connection', () async {
    adapter.connectFailures = 1;
    final link = connector.scanForDevice(
      'service',
      'tx',
      'rx',
      cancelled: Completer<void>().future,
      singleAttempt: true,
    );
    await adapter.started.future;
    adapter.events
      ..add(_Device())
      ..add(_Device());
    expect(await link, isNull);
    expect(adapter.timeouts, hasLength(1));
    expect(adapter.disconnects, 1);
    expect(adapter.stops, 1);
  });

  test('a scan stream error cleans up and releases the next scan', () async {
    final cancel = Completer<void>();
    final first = scan(cancel);
    await adapter.started.future;
    adapter.events.addError(StateError('radio off'));
    expect(await first, isNull);
    expect(adapter.events.hasListener, isFalse);
    expect(adapter.stops, 1);
    final second = scan(cancel);
    await adapter.restarted.future;
    cancel.complete();
    expect(await second, isNull);
    expect(adapter.stops, 2);
  });

  test(
    'failure to start scanning releases the subscription and lock',
    () async {
      final cancel = Completer<void>();
      adapter.failToStart = true;
      await expectLater(scan(cancel), throwsStateError);
      expect(adapter.events.hasListener, isFalse);
      adapter.failToStart = false;
      final retry = scan(cancel);
      await adapter.started.future;
      cancel.complete();
      expect(await retry, isNull);
    },
  );

  test(
    'failed connection and discovery each disconnect before retry',
    () async {
      adapter
        ..connectFailures = 1
        ..discoveryFailures = 1;
      final cancel = Completer<void>();
      final result = scan(cancel);
      await adapter.started.future;
      adapter.connecting.complete();
      adapter.events.add(_Device());
      expect(await result, same(adapter.link));
      expect(adapter.disconnects, 2);
      expect(adapter.timeouts, List.filled(3, const Duration(seconds: 10)));
      expect(adapter.discoveries, 2);
      expect(adapter.stops, 1);
      expect(adapter.events.hasListener, isFalse);
      cancel.complete();
    },
  );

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
