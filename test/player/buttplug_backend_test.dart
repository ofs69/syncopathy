@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/json/buttplug_backend_settings.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/player/buttplug_stroker_backend.dart';

import '../support/fake_playback_session.dart';

/// Refuses every connection except to [allowedPort]. A real Intiface server
/// with a real device may be listening on the default port, so a regression
/// must fail here instead of reaching it.
final class _OnlyPort extends IOOverrides {
  _OnlyPort(this.allowedPort);

  final int allowedPort;
  final refused = <String>[];

  @override
  Future<ConnectionTask<Socket>> socketStartConnect(
    dynamic host,
    int port, {
    dynamic sourceAddress,
    int sourcePort = 0,
  }) {
    if (port != allowedPort) {
      refused.add('$host:$port');
      throw SocketException('Blocked by the test: $host:$port');
    }
    return super.socketStartConnect(
      host,
      port,
      sourceAddress: sourceAddress,
      sourcePort: sourcePort,
    );
  }
}

/// A minimal Buttplug v4 server with one stroker, on a free loopback port.
class _FakeIntiface {
  _FakeIntiface(this._http) {
    _http.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      _socket = socket;
      socket.listen((data) => _onMessages(jsonDecode(data as String) as List));
    });
  }

  static Future<_FakeIntiface> start() async {
    // Intiface listens on IPv4 only, so "localhost" has to reach that too.
    return _FakeIntiface(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
  }

  final HttpServer _http;
  WebSocket? _socket;
  bool devicePresent = true;

  final received = <String>[];
  final _outputs = StreamController<Map<String, dynamic>>();

  /// The `HwPositionWithDuration` payload of each move, in order.
  late final outputs = StreamIterator(_outputs.stream);

  int get port => _http.port;

  Map<String, dynamic> get _devices => {
    if (devicePresent)
      '0': {
        'DeviceIndex': 0,
        'DeviceName': 'Fake stroker',
        'DeviceMessageTimingGap': 0,
        'DeviceFeatures': {
          '0': {
            'FeatureIndex': 0,
            'FeatureDescription': 'Stroker',
            'Output': {
              'HwPositionWithDuration': {
                'Value': [0, 100],
                'Duration': [20, 100000],
              },
            },
          },
        },
      },
  };

  void _onMessages(List<dynamic> messages) {
    for (final message in messages.cast<Map<String, dynamic>>()) {
      final type = message.keys.single;
      final body = message[type] as Map<String, dynamic>;
      final id = body['Id'];
      received.add(type);
      switch (type) {
        case 'RequestServerInfo':
          _send('ServerInfo', {
            'Id': id,
            'ServerName': 'Fake Intiface',
            'ProtocolVersionMajor': 4,
            'ProtocolVersionMinor': 0,
            'MaxPingTime': 0,
          });
        case 'RequestDeviceList':
          _send('DeviceList', {'Id': id, 'Devices': _devices});
        case 'OutputCmd':
          _outputs.add(
            (body['Command'] as Map)['HwPositionWithDuration']
                as Map<String, dynamic>,
          );
          _send('Ok', {'Id': id});
        default:
          _send('Ok', {'Id': id});
      }
    }
  }

  void _send(String type, Map<String, dynamic> body) => _socket!.add(
    jsonEncode([
      {type: body},
    ]),
  );

  /// Tells the client the device list changed, as Intiface does on its own.
  void setDevicePresent(bool present) {
    devicePresent = present;
    _send('DeviceList', {'Id': 0, 'Devices': _devices});
  }

  Future<void> close() async {
    await _socket?.close();
    await _http.close(force: true);
    unawaited(_outputs.close()); // Never completes if nobody listened.
  }
}

void main() {
  late _FakeIntiface server;
  late _OnlyPort sockets;
  late ButtplugStrokerBackend backend;

  setUp(() async {
    getIt.registerSingleton<AlertManager>(AlertManager());
    server = await _FakeIntiface.start();
    expect(server.port, isNot(12345));
    sockets = _OnlyPort(server.port);
  });

  tearDown(() async {
    await backend.dispose();
    await server.close();
    await getIt.reset();
  });

  Future<void> connect({required String host, required int port}) {
    backend = ButtplugStrokerBackend(
      settings: ButtplugBackendSettings(host: host, port: port),
      settingsModel: SettingsModel(),
      batteryModel: BatteryModel(),
      currentlyOpen: signal(null),
      timesource: TimesourceModel.fromSession(signal(FakePlaybackSession())),
    );
    return IOOverrides.runWithIOOverrides(backend.tryConnect, sockets);
  }

  Future<Map<String, dynamic>> nextOutput() async {
    expect(
      await server.outputs.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    return server.outputs.current;
  }

  for (final host in ['127.0.0.1', 'localhost']) {
    test('connects to the configured server ($host) and moves', () async {
      await connect(host: host, port: server.port);

      expect(sockets.refused, isEmpty);
      expect(server.received, contains('RequestServerInfo'));
      expect(backend.connected.value, isTrue);

      backend.positionWithDuration(0.25, 300);
      expect(await nextOutput(), {'Value': 25, 'Duration': 300});
    });
  }

  test('fits a move time to the range the device advertises', () async {
    await connect(host: '127.0.0.1', port: server.port);

    // A long gap in a script, then a stroke faster than the device allows.
    backend.positionWithDuration(1, 250000);
    expect(await nextOutput(), {'Value': 100, 'Duration': 100000});
    backend.positionWithDuration(0, 5);
    expect(await nextOutput(), {'Value': 0, 'Duration': 20});
  });

  test('resumes after the device drops out and comes back', () async {
    await connect(host: '127.0.0.1', port: server.port);

    server.setDevicePresent(false);
    await pumpEventQueue();
    server.setDevicePresent(true);
    // Moves are dropped while the device is away, so keep asking.
    final retry = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => backend.positionWithDuration(0.5, 300),
    );
    addTearDown(retry.cancel);

    expect(await nextOutput(), {'Value': 50, 'Duration': 300});
    expect(backend.connected.value, isTrue);
  });

  test('reports a lost server as disconnected', () async {
    await connect(host: '127.0.0.1', port: server.port);
    expect(backend.connected.value, isTrue);

    final dropped = Completer<void>();
    final unsubscribe = backend.connected.subscribe((connected) {
      if (!connected && !dropped.isCompleted) dropped.complete();
    });
    addTearDown(unsubscribe);
    await server.close();
    final retry = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => backend.positionWithDuration(0.5, 300),
    );
    addTearDown(retry.cancel);

    await dropped.future.timeout(const Duration(seconds: 5));
  });

  test('can be cancelled while the server does not answer', () async {
    final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final reached = Completer<Socket>();
    silent.listen(reached.complete);
    addTearDown(silent.close);
    sockets = _OnlyPort(silent.port);

    final connecting = connect(host: '127.0.0.1', port: silent.port);
    final peer = await reached.future.timeout(const Duration(seconds: 5));
    addTearDown(peer.destroy);
    expect(backend.isConnecting.value, isTrue);

    await backend.dispose().timeout(const Duration(seconds: 5));
    expect(backend.isConnecting.value, isFalse);
    peer.destroy();
    await connecting.timeout(const Duration(seconds: 5));
    expect(backend.connected.value, isFalse);
  });
}
