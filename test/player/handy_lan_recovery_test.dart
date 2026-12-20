@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart'
    show Request, Response, ServerSettings;
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/lan/handy_lan_backend.dart';
import 'package:syncopathy/player/lan/handy_lan_pairing.dart';
import 'package:syncopathy/player/lan/handy_lan_settings.dart';
import '../support/fake_playback_session.dart';
import '../support/handy_lan_peer.dart';

class _LocalHttp extends HttpOverrides {}

class _Store implements IKeyValueStore {
  bool readOnly = false;
  final values = <String, Map<String, dynamic>>{};
  @override
  Future<Map<String, dynamic>?> get(String key) async => values[key];
  @override
  Future<void> put(String key, Map<String, dynamic> json) async {
    if (readOnly) throw StateError('read only');
    values[key] = json;
  }
}

class _Bluetooth {
  int opens = 0, closes = 0, serverWrites = 0, radioWrites = 0;
  bool wifi = false, failWrite = false;
  ConnectionMode? requestedMode;
  String id = 'fixture';
  String firmware = '4.4.0';
  ServerSettings server = ServerSettings(
    environment: 3,
    customServerHost: 'old-host',
  );
  Future<LanSetupLink?> open(String? savedId, Future<void> cancelled) async {
    opens++;
    return (
      id: id,
      name: 'Test Handy',
      onboarding: HandyOnboarding(request),
      close: () async {
        closes++;
      },
    );
  }

  Future<Response?> request(Request q) async {
    if (q.hasRequestPublicInfoGet()) {
      return Response(
        responsePublicInfoGet: ResponsePublicInfoGet(fwVersion: firmware),
      );
    }
    if (q.hasRequestWifiStatusGet()) {
      return Response(
        responseWifiStatusGet: ResponseWifiStatusGet(
          state: wifi
              ? WifiState.WIFI_STATE_CONNECTED
              : WifiState.WIFI_STATE_DISCONNECTED,
          apInfo: ApInfo(ip: wifi ? '127.0.0.1' : '0.0.0.0'),
        ),
      );
    }
    if (q.hasRequestConnectionModeGet()) {
      return Response(
        responseConnectionModeGet: ResponseConnectionModeGet(
          mode: wifi
              ? ConnectionMode.CONNECTION_MODE_WIFI_AND_BLE
              : ConnectionMode.CONNECTION_MODE_BLE,
        ),
      );
    }
    if (q.hasRequestConnectionModeSet()) {
      radioWrites++;
      requestedMode = q.requestConnectionModeSet.mode;
      wifi =
          q.requestConnectionModeSet.mode != ConnectionMode.CONNECTION_MODE_BLE;
      return Response();
    }
    if (q.hasRequestSettingsServerGet()) {
      return Response(responseSettingsServerGet: server);
    }
    if (q.hasRequestSettingsServerSet()) {
      serverWrites++;
      if (failWrite) return null;
      server = q.requestSettingsServerSet;
      return Response();
    }
    fail('Unexpected RPC ${q.whichParams()}');
  }
}

void main() {
  late _Store store;
  late _Bluetooth ble;
  late HandyLanBackend backend;
  late HandyPairing saved;
  setUp(() {
    store = _Store();
    getIt.registerSingleton<IKeyValueStore>(store);
    getIt.registerSingleton<AlertManager>(AlertManager());
    ble = _Bluetooth();
    saved = HandyPairing(
      'fixture',
      'Test Handy',
      '127.0.0.1',
      HandyPairing.newPath(),
      ServerSettings(environment: 0),
    );
  });
  tearDown(() async {
    await getIt.reset();
  });

  Future<void> show(
    WidgetTester t, {
    bool paired = true,
    bool auto = false,
    bool disposeInTest = false,
  }) async {
    if (paired) await store.put(HandyPairing.key, saved.toJson());
    backend = HandyLanBackend(
      currentlyOpen: signal(null),
      timesource: TimesourceModel.fromSession(signal(FakePlaybackSession())),
      settingsModel: SettingsModel(),
      batteryModel: BatteryModel(),
      saved: paired ? saved : null,
      restoreOnDisconnect: auto,
      openSetup: ble.open,
      listenPort: 0,
      interfaces: (_) async => [(name: 'Loopback', host: '127.0.0.1')],
    );
    if (!disposeInTest) addTearDown(backend.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: HandyLanSettings(backend)),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester t, String label) async {
    final button = find.text(label).last;
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
  }

  // Let the loopback socket and Flutter's frame clock both make progress.
  Future<void> until(WidgetTester t, bool Function() done) async {
    for (var i = 0; i < 180 && !done(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await t.pump(const Duration(milliseconds: 40));
    }
    await t.pump();
    expect(
      done(),
      isTrue,
      reason: 'phase ${backend.phase.value}, notice ${backend.notice.value}',
    );
  }

  Future<HandyLanPeer> attach(WidgetTester t) async {
    await until(t, () => backend.listeningPort != null);
    HandyLanPeer? peer;
    await t.runAsync(() async {
      unawaited(
        HttpOverrides.runWithHttpOverrides(() async {
          final socket = await WebSocket.connect(
            'ws://127.0.0.1:${backend.listeningPort}${backend.pairing.value!.path}',
          );
          peer = HandyLanPeer(socket, server: backend.pairing.value!.target);
        }, _LocalHttp()),
      );
    });
    await until(
      t,
      () =>
          backend.radio.value != null &&
          backend.session.value?.hspState.value != null,
    );
    return peer!;
  }

  testWidgets('toolbar setup shows the firmware requirement before Bluetooth', (
    t,
  ) async {
    await show(t, paired: false);
    final setup = backend.setupAction(
      t.element(find.byType(HandyLanSettings)),
    )!;
    setup();
    await t.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(handyFirmwareRequirement),
      ),
      findsOneWidget,
    );
    expect(ble.opens, 0);
    await tap(t, 'Cancel');
    expect(ble.opens, 0);
    expect(backend.phase.value, LanPhase.idle);

    setup();
    await t.pumpAndSettle();
    await tap(t, 'Find Handy');
    expect(ble.opens, 1);
    expect(find.text('Join saved Wi-Fi'), findsOneWidget);
    await tap(t, 'Cancel');
    expect(ble.closes, 1);
  });

  testWidgets('recovery help leaves a pending restore untouched', (t) async {
    saved = saved.pendingRestore();
    await show(t);
    expect(find.text('Check server'), findsOneWidget);
    expect(find.text(handyFirmwareRequirement), findsOneWidget);
    expect(find.text('Update pairing'), findsOneWidget);
    await t.tap(find.byTooltip('How to restore the official server'));
    await t.pumpAndSettle();
    expect(find.textContaining('Handy Onboarding'), findsOneWidget);
    await tap(t, 'Close');
    expect(find.text('Check server'), findsOneWidget);
    expect(backend.phase.value, LanPhase.idle);
    expect((await HandyPairing.load())!.restorePending, isTrue);
    expect(ble.opens, 0);
  });

  testWidgets(
    'standalone official recovery confirms the device and works without Wi-Fi or pairing',
    (t) async {
      await show(t, paired: false);
      await tap(t, 'Restore cloud now');
      expect(find.text('Test Handy'), findsOneWidget);
      expect(ble.serverWrites, 0);
      await tap(t, 'Cancel');
      expect(ble.serverWrites, 0);
      await tap(t, 'Restore cloud now');
      await tap(t, 'Restore');
      expect(ble.server.environment, 0);
      expect(ble.radioWrites, 0);
      expect(ble.closes, ble.opens);
      expect(find.text('Official server verified.'), findsOneWidget);
    },
  );

  testWidgets(
    'failed BLE restore keeps the recovery copy and offers another manual attempt',
    (t) async {
      await show(t);
      ble.failWrite = true;
      await tap(t, 'Restore cloud now');
      await tap(t, 'Restore');
      expect(ble.opens, 1);
      expect(ble.serverWrites, 1);
      expect((await HandyPairing.load())!.id, saved.id);
      expect(find.text('Restore cloud now'), findsOneWidget);
      expect(find.text('Official server verified.'), findsNothing);
    },
  );

  testWidgets('firmware and device identity are checked before recovery', (
    t,
  ) async {
    await show(t);
    ble.id = 'different';
    await tap(t, 'Restore cloud now');
    expect(find.textContaining('different Handy'), findsOneWidget);
    ble.id = saved.id;
    ble.firmware = '4.3.0';
    await tap(t, 'Restore cloud now');
    expect(find.textContaining('4.3.0 is unsupported'), findsOneWidget);
    expect(ble.serverWrites, 0);
    expect(ble.opens, 2);
  });

  testWidgets(
    'Bluetooth-only setup offers to join Wi-Fi, cancelling leaves the radios untouched',
    (t) async {
      await show(t, paired: false);
      await tap(t, 'Find Handy');
      expect(find.text('Join saved Wi-Fi'), findsOneWidget);
      await tap(t, 'Cancel');
      expect(ble.radioWrites, 0);
      expect(ble.serverWrites, 0);
      await tap(t, 'Find Handy');
      await tap(t, 'Turn on Wi-Fi');
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 400));
      expect(ble.radioWrites, 1);
      expect(find.text('Switch to Wi-Fi only'), findsOneWidget);
      expect(ble.serverWrites, 0);
      await tap(t, 'Cancel');
      expect(ble.serverWrites, 0);
      expect(ble.closes, ble.opens);
    },
  );

  testWidgets(
    'disconnect preference defaults to persistent and survives backend replacement',
    (t) async {
      await show(t);
      expect(backend.restoreOnDisconnect.value, isFalse);
      expect(find.textContaining('Cloud control stays off'), findsOneWidget);
      await tap(t, 'Return to cloud');
      expect(
        find.textContaining('Pair via Bluetooth each time'),
        findsOneWidget,
      );
      final replacement =
          await createLanBackend(
                currentlyOpen: signal(null),
                timesource: backend.timesource,
                settingsModel: SettingsModel(),
                batteryModel: BatteryModel(),
              )
              as HandyLanBackend;
      addTearDown(replacement.dispose);
      expect(replacement.restoreOnDisconnect.value, isTrue);
      expect(replacement.pairing.value?.host, saved.host);
      await tap(t, 'Stay local');
      expect(backend.restoreOnDisconnect.value, isFalse);
      expect(find.textContaining('Cloud control stays off'), findsOneWidget);
      expect(ble.opens, 0);
    },
  );

  testWidgets('choosing cloud defers restoration until disconnect', (t) async {
    await show(t);
    await tap(t, 'Connect');
    final peer = await attach(t);
    final link = backend.session.value;
    expect(find.text('Firmware 4.4.0'), findsNothing);
    await t.tap(find.textContaining('Test Handy · Syncopathy at'));
    await t.pumpAndSettle();
    expect(find.text('Firmware 4.4.0'), findsOneWidget);
    expect(find.text('Restore cloud now'), findsOneWidget);
    await tap(t, 'Return to cloud');
    expect(find.text('Restore cloud now'), findsNothing);
    expect(backend.session.value, same(link));
    expect(peer.commands.any((r) => r.hasRequestSettingsServerSet()), isFalse);
    expect(peer.stopped.isCompleted, isFalse);
    await tap(t, 'Disconnect');
    await until(t, () => backend.phase.value == LanPhase.idle);
    expect(peer.server?.environment, 0);
    expect(ble.opens, 0);
  });

  testWidgets(
    'power off and manual radio changes reconnect without changing the server or opening BLE',
    (t) async {
      await show(t, auto: true);
      await tap(t, 'Connect');
      final first = await attach(t);
      expect(find.text('Connected · Wi-Fi + Bluetooth'), findsOneWidget);
      unawaited(first.socket.close());
      await until(t, () => backend.phase.value == LanPhase.waiting);
      expect(find.text('Stop listening'), findsOneWidget);
      expect(find.textContaining('turn Wi-Fi back on'), findsOneWidget);
      expect(
        first.commands.any((r) => r.hasRequestSettingsServerSet()),
        isFalse,
      );
      final second = await attach(t);
      second.mode = ConnectionMode.CONNECTION_MODE_WIFI;
      // Allow time for pong frames before advancing the next heartbeat.
      for (var i = 0; i < 11; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 35)),
        );
        await t.pump(const Duration(seconds: 1));
      }
      await until(
        t,
        () => backend.radio.value == ConnectionMode.CONNECTION_MODE_WIFI,
      );
      expect(find.text('Connected · Wi-Fi only'), findsOneWidget);
      second.mode = ConnectionMode.CONNECTION_MODE_WIFI_AND_BLE;
      // Allow time for pong frames before advancing the next heartbeat.
      for (var i = 0; i < 11; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 35)),
        );
        await t.pump(const Duration(seconds: 1));
      }
      await until(
        t,
        () =>
            backend.radio.value == ConnectionMode.CONNECTION_MODE_WIFI_AND_BLE,
      );
      expect(
        second.commands.any((r) => r.hasRequestConnectionModeSet()),
        isFalse,
      );
      unawaited(second.socket.close());
      await until(t, () => backend.phase.value == LanPhase.waiting);
      await tap(t, 'Stop listening');
      await until(t, () => backend.phase.value == LanPhase.idle);
      expect(ble.opens, 0);
      expect((await HandyPairing.load())!.restorePending, isFalse);
    },
  );

  testWidgets(
    'Wi-Fi only is verified and persistent disconnect sends stop without server SET',
    (t) async {
      await show(t);
      await tap(t, 'Connect');
      final peer = await attach(t);
      peer.ignoreWifiOnly = true;
      await tap(t, 'Use Wi-Fi only');
      await until(t, () => !backend.switchingRadio.value);
      expect(find.textContaining('not confirmed'), findsOneWidget);
      peer.ignoreWifiOnly = false;
      await tap(t, 'Use Wi-Fi only');
      await until(
        t,
        () => backend.radio.value == ConnectionMode.CONNECTION_MODE_WIFI,
      );
      expect(find.text('Use Wi-Fi only'), findsNothing);
      await tap(t, 'Disconnect');
      await until(t, () => backend.phase.value == LanPhase.idle);
      expect(peer.stopped.isCompleted, isTrue);
      expect(
        peer.commands.any((r) => r.hasRequestSettingsServerSet()),
        isFalse,
      );
      expect(find.text('Local pairing saved'), findsOneWidget);
      expect(ble.opens, 0);
    },
  );

  testWidgets(
    'restore over Wi-Fi that drops before ACK retains backup until Bluetooth confirms',
    (t) async {
      await show(t, auto: true);
      await tap(t, 'Connect');
      final peer = await attach(t);
      peer.dropOnRestore = true;
      await tap(t, 'Disconnect');
      await until(t, () => backend.phase.value == LanPhase.idle);
      expect(peer.server?.environment, 0);
      expect(ble.opens, 0);
      expect((await HandyPairing.load())!.restorePending, isTrue);
      expect(find.text('Check server'), findsOneWidget);
      ble.server = peer.server!;
      await tap(t, 'Check server');
      await tap(t, 'Finish');
      expect(await HandyPairing.load(), isNull);
      expect(ble.serverWrites, 0);
    },
  );

  testWidgets(
    'explicit verified cloud restore stops before SET and removes saved pairing',
    (t) async {
      await show(t);
      await tap(t, 'Connect');
      final peer = await attach(t);
      await tap(t, 'Restore cloud now');
      await tap(t, 'Restore');
      await until(t, () => backend.phase.value == LanPhase.idle);
      expect(
        peer.commands.indexWhere((r) => r.hasRequestStopCurrentMode()),
        lessThan(
          peer.commands.indexWhere((r) => r.hasRequestSettingsServerSet()),
        ),
      );
      expect(peer.stopped.isCompleted, isTrue);
      expect(peer.server?.environment, 0);
      expect(await HandyPairing.load(), isNull);
      expect(ble.opens, 0);
      expect(find.text('Official server verified.'), findsOneWidget);
    },
  );

  testWidgets('pairing on each use can be chosen during setup or cancelled', (
    t,
  ) async {
    await show(t, paired: false);
    ble.wifi = true;
    await tap(t, 'Find Handy');
    await tap(t, 'Return to cloud');
    expect(
      find.textContaining('Recommended if this computer’s IP changes'),
      findsOneWidget,
    );
    await tap(t, 'Cancel');
    expect(backend.restoreOnDisconnect.value, isFalse);
    expect(ble.serverWrites, 0);

    await tap(t, 'Find Handy');
    await tap(t, 'Return to cloud');
    await tap(t, 'Pair and connect');
    await until(t, () => backend.phase.value == LanPhase.waiting);
    expect(backend.restoreOnDisconnect.value, isTrue);
    final peer = await attach(t);
    await until(t, () => ble.closes == 2);
    await tap(t, 'Disconnect');
    await until(t, () => backend.phase.value == LanPhase.idle);
    expect(peer.server?.environment, 0);
    expect(await HandyPairing.load(), isNull);
    expect(find.text('Find Handy'), findsOneWidget);
    expect(ble.opens, 2);
  });

  testWidgets(
    'joining a saved network keeps one BLE connection until LAN is ready, then requests Wi-Fi only once',
    (t) async {
      await show(t, paired: false);
      ble.server = ServerSettings(environment: 0);
      await tap(t, 'Find Handy');
      await tap(t, 'Turn on Wi-Fi');
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 400));
      await tap(t, 'Pair and connect');
      await until(t, () => backend.phase.value == LanPhase.waiting);
      expect(ble.opens, 1);
      expect(ble.radioWrites, 1);
      expect(ble.requestedMode, ConnectionMode.CONNECTION_MODE_WIFI_AND_BLE);
      expect(ble.closes, 0);
      expect((await HandyPairing.load())!.original.environment, 0);
      final peer = await attach(t);
      await until(t, () => ble.radioWrites == 2);
      expect(ble.requestedMode, ConnectionMode.CONNECTION_MODE_WIFI);
      peer.mode = ConnectionMode.CONNECTION_MODE_WIFI;
      await until(t, () => ble.closes == 1);
      expect(backend.radio.value, ConnectionMode.CONNECTION_MODE_WIFI);
      unawaited(peer.socket.close());
      await until(t, () => backend.phase.value == LanPhase.waiting);
      final next = await attach(t);
      expect(ble.radioWrites, 2);
      expect(ble.opens, 1);
      expect(
        next.commands.where((r) => r.hasRequestConnectionModeSet()),
        isEmpty,
      );
      await tap(t, 'Disconnect');
      await until(t, () => backend.phase.value == LanPhase.idle);
    },
  );

  testWidgets(
    'pairing cannot change the device if the recovery copy cannot be saved',
    (t) async {
      await show(t, paired: false);
      ble.wifi = true;
      store.readOnly = true;
      await tap(t, 'Find Handy');
      await tap(t, 'Pair and connect');
      await until(t, () => ble.closes == 1);
      expect(backend.listeningPort, isNull);
      expect(ble.serverWrites, 0);
      expect(ble.radioWrites, 0);
      expect(find.text('Find Handy'), findsOneWidget);
    },
  );

  testWidgets(
    'lost server acknowledgement leaves a recovery action and skips the radio switch',
    (t) async {
      await show(t, paired: false);
      ble.wifi = true;
      ble.failWrite = true;
      await tap(t, 'Find Handy');
      await tap(t, 'Pair and connect');
      await until(t, () => ble.closes == 1);
      expect(backend.listeningPort, isNull);
      expect(
        (await HandyPairing.load())!.original.customServerHost,
        'old-host',
      );
      expect(ble.radioWrites, 0);
      expect(find.text('Restore previous server'), findsOneWidget);
      expect(find.text('Restore cloud now'), findsOneWidget);
    },
  );

  testWidgets(
    'closing the backend while connected honors opt-in exactly once',
    (t) async {
      await show(t, auto: true, disposeInTest: true);
      await tap(t, 'Connect');
      final peer = await attach(t);
      final closing = backend.dispose();
      final again = backend.dispose();
      expect(again, same(closing));
      await until(t, () => backend.phase.value == LanPhase.idle);
      await closing;
      expect(
        peer.commands.where((r) => r.hasRequestSettingsServerSet()),
        hasLength(1),
      );
      expect(ble.opens, 0);
      expect(await HandyPairing.load(), isNull);
    },
  );

  testWidgets('a changed server is not overwritten on exit', (t) async {
    await show(t, auto: true);
    await tap(t, 'Connect');
    final peer = await attach(t);
    peer.server = ServerSettings(
      environment: 3,
      customServerHost: 'other-computer',
    );
    await tap(t, 'Disconnect');
    await until(t, () => backend.phase.value == LanPhase.idle);
    expect(
      peer.commands.where((r) => r.hasRequestSettingsServerSet()),
      isEmpty,
    );
    expect(find.text('Check server'), findsOneWidget);
    expect((await HandyPairing.load())!.original.environment, 0);
  });

  testWidgets('a damaged pairing still exposes independent official recovery', (
    t,
  ) async {
    await store.put(HandyPairing.key, {'original': 'corrupt'});
    final model =
        await createLanBackend(
              currentlyOpen: signal(null),
              timesource: TimesourceModel.fromSession(
                signal(FakePlaybackSession()),
              ),
              settingsModel: SettingsModel(),
              batteryModel: BatteryModel(),
            )
            as HandyLanBackend;
    addTearDown(model.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: HandyLanSettings(model)),
        ),
      ),
    );
    expect(find.text('Restore cloud now'), findsOneWidget);
    expect(find.textContaining('Could not load'), findsOneWidget);
    expect(model.restoreOnDisconnect.value, isFalse);
  });

  testWidgets(
    'a manual server change during the verification dialog cannot turn Finish into a write',
    (t) async {
      saved = saved.pendingRestore();
      await show(t);
      ble.server = ServerSettings(environment: 0);
      expect(backend.setupLabel, 'Check server');
      await tap(t, 'Check server');
      ble.server = ServerSettings(
        environment: 3,
        customServerHost: 'changed-while-confirming',
      );
      await tap(t, 'Finish');
      expect(ble.serverWrites, 0);
      expect((await HandyPairing.load())!.restorePending, isTrue);
      expect(find.textContaining('server changed'), findsOneWidget);
    },
  );

  testWidgets(
    'Wi-Fi only can be declined and a manual cloud restore can be cancelled',
    (t) async {
      ble.wifi = true;
      await show(t, paired: false);
      await tap(t, 'Find Handy');
      await tap(t, 'Switch to Wi-Fi only');
      await tap(t, 'Pair and connect');
      await until(t, () => ble.closes == 1);
      final peer = await attach(t);
      expect(ble.radioWrites, 0);
      await tap(t, 'Restore cloud now');
      await tap(t, 'Cancel');
      expect(backend.connected.value, isTrue);
      expect(
        peer.commands.where((r) => r.hasRequestSettingsServerSet()),
        isEmpty,
      );
      await tap(t, 'Disconnect');
      await until(t, () => backend.phase.value == LanPhase.idle);
      expect(find.text('Restore previous server'), findsOneWidget);
      await tap(t, 'Restore previous server');
      await tap(t, 'Restore');
      expect(ble.server.customServerHost, 'old-host');
      expect(await HandyPairing.load(), isNull);
    },
  );

  testWidgets(
    'power loss before a Wi-Fi handshake can be cancelled without switching radios',
    (t) async {
      ble.wifi = true;
      await show(t, paired: false);
      await tap(t, 'Find Handy');
      await tap(t, 'Pair and connect');
      await until(t, () => backend.phase.value == LanPhase.waiting);
      await tap(t, 'Stop listening');
      await until(
        t,
        () => backend.phase.value == LanPhase.idle && ble.closes == 1,
      );
      expect(ble.radioWrites, 0);
      expect(ble.opens, 1);
      expect(backend.listeningPort, isNull);
      expect(find.text('Local pairing saved'), findsOneWidget);
      expect(find.text('Restore cloud now'), findsOneWidget);
    },
  );
}
