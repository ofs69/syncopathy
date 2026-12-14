import 'dart:async';

import 'package:async_locks/async_locks.dart';
import 'package:syncopathy/logging.dart';
import 'package:universal_ble/universal_ble.dart';

class BtDevice {
  final BleDevice device;
  final BleCharacteristic tx;
  final BleCharacteristic rx;

  BtDevice(this.device, this.tx, this.rx);
}

class BluetoothConnector {
  static final BluetoothConnector _instance = BluetoothConnector._internal();
  factory BluetoothConnector() => _instance;
  BluetoothConnector._internal() : _adapter = BluetoothAdapter();
  BluetoothConnector.withAdapter(this._adapter);

  final BluetoothAdapter _adapter;

  final Lock _scanLock = Lock();

  Future<BtDevice?> scanForDevice(
    String serviceId,
    String txId,
    String rxId, {
    required Future<void> cancelled,
    Duration scanTimeout = const Duration(seconds: 30),
  }) async {
    final result = Completer<BtDevice?>();
    void stopAcceptingResults() {
      if (!result.isCompleted) result.complete(null);
    }

    unawaited(cancelled.then((_) => stopAcceptingResults()));
    await _scanLock.acquire();
    final connectLock = Lock();
    StreamSubscription<BleDevice>? subscription;
    try {
      if (result.isCompleted) return null;
      subscription = _adapter.scanStream.listen(
        (device) async {
          await connectLock.acquire();
          try {
            if (result.isCompleted) return;
            for (var i = 0; i < 3 && !result.isCompleted; i++) {
              Logger.info('Attempting ${i + 1} to connect to ${device.name}');
              try {
                // Cancelling waits for this attempt to finish, so keep it short
                // rather than the plugin's 60 s default.
                await _adapter.connect(device, const Duration(seconds: 10));
                if (!result.isCompleted) {
                  await Future<void>.delayed(const Duration(seconds: 1));
                }
                if (!result.isCompleted) {
                  final link = await _adapter.discover(
                    device,
                    serviceId,
                    txId,
                    rxId,
                  );
                  if (!result.isCompleted) {
                    result.complete(link);
                    return;
                  }
                }
              } catch (error) {
                if (!result.isCompleted) {
                  Logger.warning('Bluetooth connection attempt failed: $error');
                }
              }
              try {
                await _adapter.disconnect(device);
              } catch (_) {}
              if (!result.isCompleted) {
                await Future<void>.delayed(const Duration(seconds: 1));
              }
            }
          } finally {
            connectLock.release();
          }
        },
        onError: (Object error, StackTrace stack) {
          Logger.error('Bluetooth scan failed', error, stack);
          stopAcceptingResults();
        },
      );

      await _adapter.startScan(serviceId);
      return await result.future.timeout(
        scanTimeout,
        onTimeout: () {
          stopAcceptingResults();
          return null;
        },
      );
    } finally {
      stopAcceptingResults();
      try {
        if (subscription != null) {
          await subscription.cancel();
          try {
            await _adapter.stopScan();
          } catch (_) {}
          // Let an in-flight connect release the old link before another scan.
          await connectLock.acquire();
          connectLock.release();
        }
      } finally {
        _scanLock.release();
      }
    }
  }
}

/// Platform calls used by the scan loop. Tests can drive scan events and
/// delayed connections without turning on the Bluetooth radio.
class BluetoothAdapter {
  Stream<BleDevice> get scanStream => UniversalBle.scanStream;
  Future<void> startScan(String serviceId) =>
      UniversalBle.startScan(scanFilter: ScanFilter(withServices: [serviceId]));
  Future<void> stopScan() => UniversalBle.stopScan();
  Future<void> connect(BleDevice device, Duration timeout) =>
      device.connect(timeout: timeout);
  Future<void> disconnect(BleDevice device) => device.disconnect();
  Future<BtDevice> discover(
    BleDevice device,
    String serviceId,
    String txId,
    String rxId,
  ) async {
    final tx = await device.getCharacteristic(txId, service: serviceId);
    final rx = await device.getCharacteristic(rxId, service: serviceId);
    return BtDevice(device, tx, rx);
  }
}
