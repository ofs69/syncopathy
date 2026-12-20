import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/player/bluetooth_connector.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/handy_rpc.dart';
import 'package:syncopathy/player/hsp_clock_sync.dart';
import 'package:universal_ble/universal_ble.dart';

class ProtobufWorker {
  // A BLE notification can be truncated at the negotiated MTU. Drop that
  // frame without terminating the decoder or failing subsequent requests.
  static RpcMessage? _decode(Uint8List bytes) {
    try {
      return RpcMessage.fromBuffer(bytes);
    } catch (_) {
      return null;
    }
  }

  void _decoded(RpcMessage? message) {
    if (message == null) {
      Logger.warning('Dropped malformed Handy BLE frame');
    } else {
      _resultDeserializeController.add(message);
    }
  }

  Isolate? _isolateSerialize;
  Isolate? _isolateDeserialize;
  ReceivePort? _receiveSerializePort;
  ReceivePort? _receiveDeserializePort;
  Future<void>? _startup;

  SendPort? _sendSerializePort;
  SendPort? _sendDeserializePort;

  final _resultSerializeController = StreamController<Uint8List>.broadcast();
  Stream<Uint8List> get serializedStream => _resultSerializeController.stream;

  final _resultDeserializeController = StreamController<RpcMessage>.broadcast();
  Stream<RpcMessage> get deserializeStream =>
      _resultDeserializeController.stream;

  Future<void> spawn() => _startup ??= _spawn();

  Future<void> _spawn() async {
    // Serialization isolate
    if (!kIsWeb) {
      final receiveSerializePort = _receiveSerializePort = ReceivePort();
      _isolateSerialize = await Isolate.spawn(
        _isolateSerializeEntry,
        receiveSerializePort.sendPort,
      );

      Completer<SendPort> serializeCompleter = Completer();
      receiveSerializePort.listen((message) {
        if (message is SendPort) {
          serializeCompleter.complete(message);
        } else if (message is Uint8List) {
          _resultSerializeController.add(message);
        }
      });
      _sendSerializePort = await serializeCompleter.future;
    }

    // Deserialization isolate
    if (!kIsWeb) {
      final receiveDeserializePort = _receiveDeserializePort = ReceivePort();
      _isolateDeserialize = await Isolate.spawn(
        _isolateDeserializeEntry,
        receiveDeserializePort.sendPort,
      );

      Completer<SendPort> deserializeCompleter = Completer();
      receiveDeserializePort.listen((message) {
        if (message is SendPort) {
          deserializeCompleter.complete(message);
        } else {
          _decoded(message as RpcMessage?);
        }
      });
      _sendDeserializePort = await deserializeCompleter.future;
    }
  }

  Future<void> dispose() async {
    try {
      await _startup;
    } finally {
      _isolateDeserialize?.kill();
      _isolateSerialize?.kill();
      _receiveDeserializePort?.close();
      _receiveSerializePort?.close();
      await _resultDeserializeController.close();
      await _resultSerializeController.close();
    }
  }

  void sendToSerialize(RpcMessage message) {
    if (!kIsWeb) {
      _sendSerializePort?.send(message);
    } else {
      final Uint8List buffer = message.writeToBuffer();
      _resultSerializeController.add(buffer);
    }
  }

  void sendToDeserialize(Uint8List message) {
    if (!kIsWeb) {
      _sendDeserializePort?.send(message);
    } else {
      _decoded(_decode(message));
    }
  }

  // This runs in the separate thread
  static void _isolateSerializeEntry(SendPort mainSendPort) {
    final childReceivePort = ReceivePort();
    mainSendPort.send(childReceivePort.sendPort);

    childReceivePort.listen((message) {
      final Uint8List buffer = message.writeToBuffer();
      mainSendPort.send(buffer);
    });
  }

  // This runs in the separate thread
  static void _isolateDeserializeEntry(SendPort mainSendPort) {
    final childReceivePort = ReceivePort();
    mainSendPort.send(childReceivePort.sendPort);

    childReceivePort.listen((message) {
      mainSendPort.send(_decode(message));
    });
  }
}

class HandyReplyTimeout extends TimeoutException {
  HandyReplyTimeout(Request_Params method, Duration timeout)
    : super('No Handy reply to ${method.name}', timeout);
}

class HandyBle extends HandyRpc {
  final BtDevice _device;
  final _pending = <int, Completer<Response?>>{};

  // Handy BLE GATT identifiers, passed to the generic BluetoothConnector.
  static const serviceUuid = "77834d26-40f7-11ee-be56-0242ac120002";
  static const txUuid = "77835032-40f7-11ee-be56-0242ac120002";
  static const rxUuid = "77835410-40f7-11ee-be56-0242ac120002";

  int _messageIdCounter = 1;
  int get messageId => _messageIdCounter++;
  static const noCompletionId = HandyRpc.maxInt32;

  final _connected = signal(true);
  ReadonlySignal<bool> get isConnected => _connected;
  late final StreamSubscription<bool> _connectionSubscription;

  late final StreamSubscription _bufferReceivedSubscription;
  late final StreamSubscription _deserializeSubscription;
  late final StreamSubscription _serializeSubscription;
  final ProtobufWorker _worker = ProtobufWorker();

  bool _disposed = false;
  Future<void>? _disposal;
  int estimatedAverageOffset = 0;

  HandyBle(this._device, super.strokeRangeMin, super.strokeRangeMax) {
    _connectionSubscription = _device.device.connectionStream.listen((
      connected,
    ) {
      if (!_disposed) _connected.value = connected;
    });
    _bufferReceivedSubscription = _device.rx.onValueReceived.listen(
      _bufferReceived,
    );
    _deserializeSubscription = _worker.deserializeStream.listen(
      _rpcMessageReceived,
    );
    _serializeSubscription = _worker.serializedStream.listen(_sendBuffer);
  }

  // We are the server + estimated BT latency
  @override
  int serverTime() =>
      DateTime.now().millisecondsSinceEpoch + estimatedAverageOffset;

  String get deviceId => _device.device.deviceId;
  String get deviceName => _device.device.name ?? 'Handy';
  bool _onboarding = false;

  /// Setup needs RPC access only. Never start BLE playback or write stroke
  /// limits while configuring the device's Wi-Fi server.
  Future<void> openRpc({bool onboarding = false}) async {
    _onboarding = onboarding;
    await _device.rx.notifications.subscribe();
    if (_disposed) return;
    await _worker.spawn();
  }

  Future<void> init() async {
    await openRpc();
    if (_disposed) return;
    final reply = await sendRequestFuture(
      Request(requestPublicInfoGet: RequestPublicInfoGet()),
    );
    if (_disposed) return;
    final info = verifiedHandyInfo(reply);
    await syncStroke();
    if (_disposed) return;
    final caps = await getCapabilities();
    if (_disposed) return;
    if (traceHandyBle &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.windows) {
      // On Windows this only queries the MTU negotiated by the OS.
      try {
        final mtu = await UniversalBle.requestMtu(
          _device.device.deviceId,
          512,
          timeout: const Duration(seconds: 2),
        );
        Logger.debug('BLE MTU negotiated $mtu, device maximum ${caps?.bleMtu}');
      } catch (error) {
        Logger.debug('BLE MTU unavailable (${error.runtimeType})');
      }
      if (_disposed) return;
    }

    // Sync time
    {
      final sync = await aggregateClockSync(
        tries: 10,
        delay: const Duration(milliseconds: 100),
        sample: () async {
          if (_disposed) throw StateError('Bluetooth connection closed');
          final start = DateTime.now().millisecondsSinceEpoch;
          await getClockOffset();
          final server = DateTime.now().millisecondsSinceEpoch;
          final end = server;
          final rtd = end - start;
          return (rtd: rtd, offset: (server + (rtd / 2.0)) - end);
        },
      );
      estimatedAverageOffset = sync.averageOffset;
      final averageRtd = sync.averageRtd;
      Logger.debug(
        "Estimated average offset: $estimatedAverageOffset RTD: $averageRtd",
      );
      final offset = await getClockOffset();
      if (_disposed) return;
      final clockOffset = serverTime() - offset!.time;
      await setClockOffset(clockOffset, rtd: averageRtd);
    }
    if (!_disposed) telemetry.start(caps, info);
  }

  static Future<HandyBle?> startScanning(
    Signal<int> strokeMin,
    Signal<int> strokeMax, {
    required Completer<void> cancellation,
  }) async {
    final device = await BluetoothConnector().scanForDevice(
      serviceUuid,
      txUuid,
      rxUuid,
      cancelled: cancellation.future,
    );
    if (device != null && cancellation.isCompleted) {
      await device.device.disconnect();
      return null;
    }
    return device == null ? null : HandyBle(device, strokeMin, strokeMax);
  }

  void _bufferReceived(Uint8List buffer) {
    if (traceHandyBle) Logger.debug('BLE RX ${buffer.length} B');
    _worker.sendToDeserialize(buffer);
  }

  void _sendBuffer(Uint8List bufferMsg) async {
    try {
      assert(bufferMsg.length <= 512);
      await _device.tx.write(bufferMsg, withResponse: _onboarding);
    } catch (error) {
      if (traceHandyBle) Logger.debug('BLE write failed ${error.runtimeType}');
      await dispose();
    }
  }

  void _rpcMessageReceived(RpcMessage message) {
    if (message.type == MessageType.MESSAGE_TYPE_RESPONSE) {
      Response response = message.response;
      if (response.id != noCompletionId) {
        final pending = _pending.remove(response.id);
        if (pending == null) return;
        pending.complete(response);
      }
      if (traceHandyBle && response.id == noCompletionId) {
        Logger.debug(
          response.hasError()
              ? 'BLE command error ${response.error.code}'
              : 'BLE ${response.whichResult().name}',
        );
      }
      handleResult(response);
    } else if (message.type == MessageType.MESSAGE_TYPE_NOTIFICATION) {
      if (traceHandyBle) {
        Logger.debug('BLE ${message.notification.whichNotification().name}');
      }
      handleNotification(message);
    }
  }

  @override
  Future<Response?> sendRequestFuture(Request request) async {
    if (_disposed) return null;
    request.id = messageId;
    final message = RpcMessage(
      type: MessageType.MESSAGE_TYPE_REQUEST,
      request: request,
    );
    final completer = Completer<Response?>();
    _pending[request.id] = completer;
    final timer = traceHandyBle ? (Stopwatch()..start()) : null;
    try {
      _worker.sendToSerialize(message);
      const deadline = Duration(seconds: 5);
      final reply = await completer.future.timeout(
        deadline,
        onTimeout: () {
          if (traceHandyBle) {
            Logger.debug('BLE ${request.whichParams().name} timeout');
          }
          throw HandyReplyTimeout(request.whichParams(), deadline);
        },
      );
      if (timer != null) {
        final result = reply == null
            ? 'closed'
            : reply.hasError()
            ? 'error ${reply.error.code}'
            : reply.whichResult().name;
        Logger.debug(
          'BLE ${request.whichParams().name} $result ${timer.elapsedMilliseconds} ms',
        );
      }
      return reply;
    } finally {
      _pending.remove(request.id);
    }
  }

  @override
  void hspCurrentTimeSet({required int currentTime, required double filter}) {
    if (traceHandyBle) {
      Logger.debug('BLE sync target $currentTime ms filter $filter');
    }
    super.hspCurrentTimeSet(currentTime: currentTime, filter: filter);
  }

  @override
  void sendRequest(Request request) {
    if (_disposed) return;
    if (traceHandyBle) Logger.debug('BLE TX ${request.whichParams().name}');
    request.id = noCompletionId;
    final message = RpcMessage(
      type: MessageType.MESSAGE_TYPE_REQUEST,
      request: request,
    );
    _worker.sendToSerialize(message);
  }

  Future<void> dispose() {
    // A failed write can initiate cleanup before Windows reports a drop.
    // Publish the shared future before notifying observers that may dispose too.
    final closing = _disposal ??= _dispose();
    _connected.value = false;
    return closing;
  }

  Future<void> _dispose() async {
    _disposed = true;
    disposeRpc();
    for (final pending in _pending.values) {
      pending.complete(null);
    }
    _pending.clear();
    try {
      try {
        await Future.wait([
          _connectionSubscription.cancel(),
          _bufferReceivedSubscription.cancel(),
          _deserializeSubscription.cancel(),
          _serializeSubscription.cancel(),
        ]);
      } finally {
        await _worker.dispose();
      }
      await _device.rx.notifications.unsubscribe();
    } catch (e) {
      debugPrint('Error during BLE cleanup: $e');
    }
    try {
      await Future.delayed(const Duration(milliseconds: 300));
      await _device.device.disconnect();
      // On Windows the plugin releases WinRT resources in the background.
      // This only confirms local teardown, not the physical link status.
      if (traceHandyBle) Logger.debug('BLE disconnect returned');
    } catch (e) {
      debugPrint("Error during BLE dispose: $e");
    }
  }
}
