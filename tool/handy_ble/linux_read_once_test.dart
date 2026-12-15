// Isolated Linux control for the Web Bluetooth probe. See docs/handy-bluetooth.md
// before opting in. The default test does not initialize Bluetooth.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/player/bluetooth_connector.dart';
import 'package:syncopathy/player/handy_ble.dart';
import 'package:universal_ble/universal_ble.dart';

const _readRange = [8, 1, 18, 5, 16, 1, 194, 52, 0];

bool _isReply(Uint8List bytes) {
  final message = RpcMessage.fromBuffer(bytes);
  return message.type == MessageType.MESSAGE_TYPE_RESPONSE &&
      message.hasResponse() &&
      message.response.id == 1 &&
      !message.response.hasError() &&
      message.response.hasResponseSliderStrokeGet();
}

void main() {
  test('check the single request and reply filter offline', () {
    final request = RpcMessage.fromBuffer(_readRange);
    expect(request.type, MessageType.MESSAGE_TYPE_REQUEST);
    expect(request.request.id, 1);
    expect(request.request.hasRequestSliderStrokeGet(), isTrue);
    final message = RpcMessage(
      type: MessageType.MESSAGE_TYPE_RESPONSE,
      response: Response(
        id: 1,
        responseSliderStrokeGet: ResponseSliderStrokeGet(),
      ),
    );
    expect(_isReply(message.writeToBuffer()), isTrue);
    message.response.id = 2;
    expect(_isReply(message.writeToBuffer()), isFalse);
    message.response.id = 1;
    message.response.ensureError().code = 1;
    expect(_isReply(message.writeToBuffer()), isFalse);
    message.response.clearError();
    message.response.clearResponseSliderStrokeGet();
    expect(_isReply(message.writeToBuffer()), isFalse);
  });

  if (const bool.fromEnvironment('ONE_LIVE_READ')) {
    test(
      'single read on Linux BlueZ',
      _readOnce,
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}

Future<BleDevice> _scan(
  BluetoothAdapter adapter,
  void Function(String) log,
) async {
  final target = Completer<BleDevice>();
  final seen = <String>{};
  final scans = adapter.scanStream.listen(
    (device) {
      // Ignore cached BlueZ entries without a live signal.
      if (!device.services.contains(HandyBle.serviceUuid) ||
          (device.rssi ?? 0) == 0) {
        return;
      }
      seen.add(device.deviceId);
      if (!target.isCompleted) target.complete(device);
    },
    onError: (Object _) {
      if (!target.isCompleted) target.completeError(StateError('scan failed'));
    },
  );
  try {
    log('scan');
    await adapter.startScan(HandyBle.serviceUuid);
    final device = await target.future.timeout(const Duration(seconds: 30));
    log('matching candidate');
    await Future<void>.delayed(const Duration(seconds: 1));
    if (seen.length != 1) {
      log('multiple candidates, aborting');
      throw StateError('ambiguous');
    }
    return device;
  } finally {
    try {
      await scans.cancel();
    } finally {
      await adapter.stopScan();
    }
  }
}

Future<void> _readOnce() async {
  if (!Platform.isLinux) fail('requires Linux');
  // flutter_tester defaults to Android. Use Universal BLE's real BlueZ transport.
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  UniversalBle.queueType = QueueType.perDevice;
  final adapter = BluetoothAdapter();
  final clock = Stopwatch()..start();
  void log(String s) => debugPrintSynchronously(
    'PROBE ${DateTime.now().toIso8601String()} ${clock.elapsedMilliseconds}ms $s',
  );
  BleDevice? attempted;
  BtDevice? link;
  StreamSubscription<Uint8List>? rx;
  var failed = false;
  var matches = 0, events = 0;
  int? written;

  // Platform exception messages may contain identifiers. Log only their codes.
  void report(String stage, Object error) {
    failed = true;
    final code = error is UniversalBleException
        ? error.code.name
        : error.runtimeType;
    log('$stage failed ($code)');
  }

  try {
    final device = await _scan(adapter, log);
    if (await device.connectionState != BleConnectionState.disconnected) {
      log('device already connected, aborting');
      throw StateError('busy');
    }
    log('connecting');
    attempted = device;
    await adapter.connect(device, const Duration(seconds: 10));
    log('connected');
    await Future<void>.delayed(const Duration(seconds: 1));
    link = await adapter.discover(
      device,
      HandyBle.serviceUuid,
      HandyBle.txUuid,
      HandyBle.rxUuid,
    );
    log('TX/RX resolved');
    rx = link.rx.onValueReceived.listen((bytes) {
      final start = written;
      if (start == null) {
        log('unsolicited RX outside request window');
        return;
      }
      events++;
      log('RX ${bytes.length} bytes +${clock.elapsedMilliseconds - start}ms');
      try {
        if (_isReply(bytes)) {
          matches++;
          log('verified ID 1, no error, SliderStrokeGet');
        } else {
          log('nonmatching frame');
        }
      } catch (_) {
        log('malformed frame');
      }
    }, onError: (Object e) => report('RX', e));
    await link.rx.notifications.subscribe();
    log('subscribed');
    log('write started');
    written = clock.elapsedMilliseconds;
    await link.tx.write(Uint8List.fromList(_readRange), withResponse: false);
    log('write completed');
    await Future<void>.delayed(const Duration(seconds: 5));
    written = null;
    log('events $events matched $matches');
  } catch (e) {
    report('probe', e);
  } finally {
    if (link != null) {
      try {
        await link.rx.notifications.unsubscribe();
        log('unsubscribed');
      } catch (e) {
        report('unsubscribe', e);
      }
    }
    try {
      await rx?.cancel();
    } catch (e) {
      report('listener cleanup', e);
    }
    if (attempted != null) {
      log('disconnecting');
      try {
        await adapter.disconnect(attempted);
        log('disconnected');
      } catch (e) {
        report('disconnect', e);
      }
    }
  }
  expect(failed, isFalse);
  expect(matches, 1);
}
