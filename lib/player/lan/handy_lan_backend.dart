import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/player/player_backend.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store_web.dart'
    as preferences;
import 'package:syncopathy/player/bluetooth_connector.dart';
import 'package:syncopathy/player/handy_ble.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/handy_native_hsp_mixin.dart';
import 'package:syncopathy/player/lan/handy_lan_pairing.dart';
import 'package:syncopathy/player/lan/handy_lan_server.dart';
import 'package:syncopathy/player/lan/handy_lan_settings.dart';
import 'package:syncopathy/player/player_backend_type.dart';

const _disconnectKey = 'HandyLanRestoreOnDisconnect';

Future<void> _save(String key, Map<String, dynamic> data) async {
  try {
    await KVStore.put(key, data);
    if (preferences.KeyValueStore.current?.sessionOnly.value != true) return;
  } catch (_) {
    // Both storage backends must persist the recovery copy before setup.
  }
  throw const LanProblem(
    'Could not save LAN settings. Check storage before pairing.',
  );
}

// A setup link never runs playback or changes stroke limits.
typedef LanSetupLink = ({
  String name,
  String id,
  HandyOnboarding onboarding,
  Future<void> Function() close,
});
typedef OpenLanSetup =
    Future<LanSetupLink?> Function(String? deviceId, Future<void> cancelled);

Future<LanSetupLink?> _openSetup(
  String? deviceId,
  Future<void> cancelled,
) async {
  final device = await BluetoothConnector().scanForDevice(
    HandyBle.serviceUuid,
    HandyBle.txUuid,
    HandyBle.rxUuid,
    cancelled: cancelled,
    deviceId: deviceId,
    singleAttempt: true,
  );
  if (device == null) return null;
  final ble = HandyBle(device, signal(0), signal(100));
  try {
    await ble.openRpc(onboarding: true);
    return (
      name: ble.deviceName,
      id: ble.deviceId,
      onboarding: HandyOnboarding(ble.sendRequestFuture),
      close: ble.dispose,
    );
  } catch (_) {
    await ble.dispose();
    rethrow;
  }
}

Future<PlayerBackend> createLanBackend({
  required ReadonlySignal<MediaFunscript?> currentlyOpen,
  required TimesourceModel timesource,
  required SettingsModel settingsModel,
  required BatteryModel batteryModel,
}) async {
  HandyPairing? saved;
  String? warning;
  var restore = false;
  try {
    saved = await HandyPairing.load();
    restore = (await KVStore.get(_disconnectKey))?['enabled'] == true;
  } catch (_) {
    warning =
        'Could not load the LAN settings. You can still restore the official server via Bluetooth.';
  }
  return HandyLanBackend(
    currentlyOpen: currentlyOpen,
    timesource: timesource,
    settingsModel: settingsModel,
    batteryModel: batteryModel,
    saved: saved,
    restoreOnDisconnect: restore,
  )..notice.value = warning;
}

enum LanPhase {
  idle,
  scanning,
  joining,
  restoring,
  confirming,
  saving,
  waiting,
  syncing,
  connected,
}

abstract class _LanBase extends PlayerBackend
    with HandyHspCommandDelegation
    implements IHandyHspBase, ICommandBackendBase {
  _LanBase({
    required super.currentlyOpen,
    required super.timesource,
    required super.settingsModel,
    required super.batteryModel,
  }) : super(backendType: PlayerBackendType.handyStrokerStreamingLan);

  final session = signal<HandyLanSession?>(null);
  final phase = signal(LanPhase.idle);
  @override
  bool get isBluetooth => false;
  @override
  late final connected = computed(() => session.value != null);
  @override
  late final isConnecting = computed(
    () => phase.value != LanPhase.idle && phase.value != LanPhase.connected,
  );
  @override
  IHspCommands? get hspCommandTarget => session.value;
  @override
  late final hspStateAdapter = computed(() {
    final state = session.value?.hspState.value;
    return state == null ? null : HspStateAdapter.fromNativeState(state);
  });
}

class HandyLanBackend extends _LanBase with HandyNativeHspMixin {
  HandyLanBackend({
    required super.currentlyOpen,
    required super.timesource,
    required super.settingsModel,
    required super.batteryModel,
    required HandyPairing? saved,
    bool restoreOnDisconnect = false,
    this.openSetup = _openSetup,
    this.interfaces = localInterfaces,
    this.listenPort = HandyLanServer.defaultPort,
  }) {
    this.restoreOnDisconnect.value = restoreOnDisconnect;
    pairing.value = saved;
    effectAdd([
      ...addEffects(),
      effect(
        () => batteryModel.power.value = session.value?.telemetry.power.value,
      ),
    ]);
  }

  final pairing = signal<HandyPairing?>(null);
  final notice = signal<String?>(null);
  final _cancel = Completer<void>();
  HandyLanServer? _server;
  AppLifecycleListener? _exitListener;
  final OpenLanSetup openSetup;
  final Future<List<LanInterface>> Function(String) interfaces;
  final int listenPort;
  int? get listeningPort => _server?.port;
  int _generation = 0;
  LanSetupLink? _setup;
  final restoreOnDisconnect = signal(false);
  final savingPreference = signal(false);
  final radio = signal<ConnectionMode?>(null);
  final switchingRadio = signal(false);
  Timer? _radioCheck;
  Future<void>? _closing;
  Future<void>? _disposal;
  bool _ending = false;
  Completer<HandyLanSession?>? _firstLink;

  Future<void> setRestoreOnDisconnect(bool enabled) async {
    if (_disposed || savingPreference.value) return;
    savingPreference.value = true;
    try {
      await _save(_disconnectKey, {'enabled': enabled});
      restoreOnDisconnect.value = enabled;
    } catch (_) {
      _report(const LanProblem('Could not save the disconnect preference.'));
    } finally {
      savingPreference.value = false;
    }
  }

  @override
  String get disconnectMessage => restoreOnDisconnect.value
      ? lanCloudRestoreMessage
      : 'Stop playback and keep your Handy paired to Syncopathy on this computer.';

  @override
  bool get canCancelConnection =>
      phase.value != LanPhase.saving && phase.value != LanPhase.restoring;

  Timer? _hint;
  bool get _disposed => _cancel.isCompleted;

  @override
  Widget settingsWidget(BuildContext context) => HandyLanSettings(this);

  @override
  VoidCallback? setupAction(BuildContext context) {
    if (phase.value != LanPhase.idle) return null;
    if (pairing.value == null) {
      return () async {
        if (await confirmLanSetup(context) && context.mounted) {
          await configure(context);
        }
      };
    }
    if (pairing.value!.restorePending) {
      return () => configure(context, action: LanAction.official);
    }
    return null;
  }

  @override
  String get setupLabel =>
      pairing.value?.restorePending == true ? 'Check server' : 'Set up LAN';

  @override
  String? get connectionProgress => switch (phase.value) {
    LanPhase.joining => 'Joining Wi-Fi…',
    LanPhase.restoring => 'Restoring…',
    LanPhase.scanning => 'Finding Handy…',
    LanPhase.waiting => 'Listening…',
    LanPhase.syncing => 'Syncing…',
    LanPhase.saving => 'Saving…',
    _ => null,
  };

  void _report(Object error) {
    if (_disposed) return;
    final message = switch (error) {
      LanProblem() || HandyFirmwareException() => error.toString(),
      SocketException() =>
        'Cannot listen on this IP. Check port 8845 or select Update pairing if the IP changed.',
      TimeoutException() =>
        'The Handy did not reply. Check its connection mode and try again.',
      _ =>
        'Could not reach the Handy. Check Bluetooth permissions and enable Bluetooth on the device.',
    };
    notice.value = message;
    AlertManager.showWarning(message);
  }

  @override
  Future<void> tryConnect() async {
    final device = pairing.value;
    if (_disposed || device == null || phase.value != LanPhase.idle) return;
    notice.value = null;
    phase.value = LanPhase.waiting;
    try {
      await _listen(device);
    } catch (error) {
      phase.value = LanPhase.idle;
      _report(error);
    }
  }

  void _waiting() {
    phase.value = LanPhase.waiting;
    _hint?.cancel();
    _hint = Timer(const Duration(seconds: 15), () {
      if (notice.value != null) return;
      notice.value =
          'Check Wi-Fi and TCP port 8845. If the IP changed, stop listening and select Update pairing.';
    });
  }

  Future<void> _listen(HandyPairing device) async {
    final generation = ++_generation;
    bool stale() => _disposed || _ending || generation != _generation;
    final server = await HandyLanServer.bind(
      host: device.host,
      path: device.path,
      port: listenPort,
      minStroke: settingsModel.min,
      maxStroke: settingsModel.max,
      onAttached: () {
        if (stale()) return;
        _hint?.cancel();
        notice.value = null;
        phase.value = LanPhase.syncing;
      },
      onReady: (link) {
        if (stale()) return;
        link.hspThresholdReached = handleThresholdReached;
        link.hspLooped = handleLoop;
        batch(() {
          session.value = link;
          // With no media the shared effect only flushes. Seed the device
          // state so opening a script later can bootstrap the first buffer.
          if (currentActions.value == null &&
              !settingsModel.homeDeviceEnabled.value) {
            hspSetup();
          }
          phase.value = LanPhase.connected;
          notice.value = null;
        });
        _resolveFirstLink(link);
        unawaited(_readRadio(link));
      },
      onLost: (error) {
        if (stale()) return;
        _resolveFirstLink(null);
        _radioCheck?.cancel();
        radio.value = null;
        session.value = null;
        _waiting();
        notice.value = switch (error) {
          HandyFirmwareException() => error.message,
          null => 'To reconnect automatically, turn Wi-Fi back on.',
          _ =>
            'The Handy stopped responding. Check Wi-Fi and firmware, then restart the device.',
        };
      },
    );
    if (stale()) {
      await server.close();
      return;
    }
    _server = server;
    _exitListener = AppLifecycleListener(
      onExitRequested: () async {
        await dispose();
        return AppExitResponse.exit;
      },
    );
    if (phase.value == LanPhase.waiting) _waiting();
  }

  void _resolveFirstLink(HandyLanSession? link) {
    final pending = _firstLink;
    if (pending != null && !pending.isCompleted) pending.complete(link);
  }

  // Radio mode can change at the device while the socket stays open. Observe
  // those changes without trying to undo the user's choice on reconnect.
  Future<void> _readRadio(HandyLanSession link) async {
    _radioCheck?.cancel();
    ConnectionMode? mode;
    try {
      mode = await HandyOnboarding(link.sendRequestFuture).radioMode();
    } catch (_) {
      // Radio status is optional and must never interrupt playback.
    }
    if (_disposed || _ending || session.value != link || link.closed) return;
    radio.value = mode;
    _radioCheck?.cancel();
    _radioCheck = Timer(const Duration(seconds: 10), () => _readRadio(link));
  }

  Future<void> useWifiOnly({HandyOnboarding? setup}) async {
    final link = session.value;
    if (link == null || switchingRadio.value || _disposed || _ending) return;
    switchingRadio.value = true;
    try {
      final wifi = HandyOnboarding(link.sendRequestFuture);
      final mode = await wifi.radioMode();
      if (session.value != link || _disposed || _ending) return;
      radio.value = mode;
      if (mode != ConnectionMode.CONNECTION_MODE_WIFI_AND_BLE) return;
      try {
        await (setup ?? wifi).setRadioMode(ConnectionMode.CONNECTION_MODE_WIFI);
      } catch (_) {
        // Switching off BLE can interrupt its own acknowledgement.
      }
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (_disposed || _ending || session.value != link) return;
      await _readRadio(link);
      if (radio.value != ConnectionMode.CONNECTION_MODE_WIFI) {
        throw const LanProblem('Wi-Fi only was not confirmed.');
      }
      notice.value = null;
    } catch (_) {
      if (!_disposed && session.value == link) {
        notice.value =
            'Wi-Fi only was not confirmed. You can select Wi-Fi mode on the Handy.';
      }
    } finally {
      switchingRadio.value = false;
    }
  }

  Future<void> configure(
    BuildContext context, {
    LanAction action = LanAction.pair,
  }) async {
    if (_disposed || phase.value != LanPhase.idle || _setup != null) return;
    final saved = pairing.value;
    if (action == LanAction.previous && saved == null) return;
    phase.value = LanPhase.scanning;
    notice.value = null;
    try {
      final device = _setup = await openSetup(saved?.id, _cancel.future);
      if (_disposed) return;
      if (device == null) {
        throw const LanProblem(
          'No Handy found. Enable Bluetooth on the Handy and try again.',
        );
      }
      if (saved != null && saved.id != device.id) {
        throw const LanProblem(
          'This is a different Handy. No server settings changed.',
        );
      }
      final onboarding = device.onboarding;
      String? peer;
      if (action == LanAction.pair) {
        peer = await onboarding.wifiAddress(
          cancelled: () => _disposed,
          confirmWifi: () async {
            if (_disposed || !context.mounted) return false;
            phase.value = LanPhase.confirming;
            final yes = await confirmEnableWifi(
              context,
              device.name,
              device.id,
            );
            if (!_disposed) phase.value = LanPhase.joining;
            return yes;
          },
        );
      } else {
        // Recovery works over BLE even if the Handy has no usable Wi-Fi.
        await onboarding.verifyFirmware();
      }
      if (_disposed) return;
      final current = await onboarding.readServer();
      final choices = peer == null ? <LanInterface>[] : await interfaces(peer);
      if (_disposed || !context.mounted) return;
      phase.value = LanPhase.confirming;
      final choice = await confirmLanPairing(
        context,
        name: device.name,
        id: device.id,
        peer: peer,
        interfaces: choices,
        action: action,
        alreadyOfficial: current.environment == 0,
        restoreOnDisconnect: restoreOnDisconnect.value,
      );
      if (_disposed || choice == null) return;
      phase.value = LanPhase.saving;
      if (action != LanAction.pair) {
        if (action == LanAction.official) {
          if (!await onboarding.restoreOfficial(expected: current)) {
            throw const LanProblem(
              'Official server not confirmed. Keep Bluetooth enabled and try again.',
            );
          }
        } else if (!HandyOnboarding.matches(current, saved!.original)) {
          await onboarding.writeAndVerify(saved.original);
        }
        await _forget(
          action == LanAction.official
              ? 'Official server verified.'
              : 'Previous server verified.',
        );
        return;
      }
      if (choice.restoreOnDisconnect != restoreOnDisconnect.value) {
        await setRestoreOnDisconnect(choice.restoreOnDisconnect);
        if (_disposed ||
            choice.restoreOnDisconnect != restoreOnDisconnect.value) {
          return;
        }
      }
      final next = HandyPairing(
        device.id,
        device.name,
        choice.host,
        saved?.path ?? HandyPairing.newPath(),
        saved?.original ?? current,
      );
      // Bind first, then persist the recovery copy before any firmware write.
      final first = _firstLink = Completer<HandyLanSession?>();
      await _listen(next);
      if (_disposed || _server == null) return;
      await _save(HandyPairing.key, next.toJson());
      pairing.value = next;
      if (_disposed || _server == null) return;
      if (!HandyOnboarding.matches(current, next.target)) {
        await onboarding.writeAndVerify(next.target);
      }
      if (!_disposed && phase.value == LanPhase.saving) _waiting();
      if (choice.wifiOnly && !_disposed) {
        final link = await first.future.timeout(
          const Duration(seconds: 10),
          onTimeout: () => null,
        );
        if (link != null && session.value == link && !_disposed) {
          await useWifiOnly(setup: onboarding);
        }
      }
    } catch (error) {
      if (_server != null &&
          session.value == null &&
          phase.value != LanPhase.syncing) {
        await _endSession(restore: false);
      }
      if (session.value == null) _report(error);
    } finally {
      _firstLink = null;
      await _setup?.close();
      _setup = null;
      if (_server == null && !_disposed && !_ending) {
        phase.value = LanPhase.idle;
      }
    }
  }

  Future<void> _forget(String message) async {
    try {
      await _save(HandyPairing.key, {});
      pairing.value = null;
      notice.value = message;
      AlertManager.showSuccess(message);
    } catch (_) {
      _report(
        LanProblem(
          '$message Could not remove the saved pairing. Check storage and verify again.',
        ),
      );
    }
  }

  // A socket drop alone is ambiguous. Keep the original backup and a durable
  // reminder until a GET actually confirms Production.
  Future<void> _restore(HandyLanSession link, HandyPairing saved) async {
    final pending = saved.pendingRestore();
    await _save(HandyPairing.key, pending.toJson());
    pairing.value = pending;
    final confirmed = await HandyOnboarding(link.sendRequestFuture)
        .restoreOfficial(expected: saved.target)
        .timeout(const Duration(seconds: 4));
    if (confirmed) {
      await _forget('Official server verified.');
    } else {
      _unverified();
    }
  }

  void _unverified() {
    const message =
        'Could not verify the official server. Check via Bluetooth.';
    notice.value = message;
    AlertManager.showWarning(message);
  }

  // Only an intentional disconnect, exit or explicit request may restore.
  // Never start a Bluetooth scan from an exit or a lost connection.
  Future<void> endSession({bool? restore}) => _closing ??= _endSession(
    restore: restore ?? restoreOnDisconnect.value,
  ).whenComplete(() => _closing = null);

  Future<void> _endSession({required bool restore}) async {
    _ending = true;
    _generation++;
    final saved = pairing.value;
    final link = session.value;
    final server = _server;
    _server = null;
    _resolveFirstLink(null);
    _hint?.cancel();
    _radioCheck?.cancel();
    _exitListener?.dispose();
    _exitListener = null;
    final willRestore = restore && saved != null && link != null;
    batch(() {
      phase.value = willRestore ? LanPhase.restoring : LanPhase.saving;
      notice.value = null;
      session.value = null;
      radio.value = null;
    });
    try {
      var attempted = false;
      await server?.close(
        afterStop: willRestore
            ? (active) async {
                if (active != link) return;
                attempted = true;
                await _restore(active, saved);
              }
            : null,
      );
      if (willRestore && !attempted) _unverified();
    } catch (_) {
      if (willRestore) _unverified();
    } finally {
      _ending = false;
      phase.value = LanPhase.idle;
    }
  }

  @override
  Future<void> dispose() => _disposal ??= _dispose();

  Future<void> _dispose() async {
    _cancel.complete();
    await super.dispose();
    await endSession();
    batteryModel.power.value = null;
    await _setup?.close();
  }
}
