import 'dart:async';

import 'package:buttplug/client/client.dart';
import 'package:buttplug/client/client_device_command.dart';
import 'package:buttplug/connectors/websocket_connector.dart';
import 'package:buttplug/messages/messages.dart';
import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/debouncer.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/model/json/buttplug_backend_settings.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';
import 'package:syncopathy/player/player_backend.dart';

class ButtplugBaseBackend extends PlayerBackend implements ICommandBackendBase {
  ButtplugBaseBackend({
    required super.timesource,
    required super.currentlyOpen,
    required super.settingsModel,
    required super.batteryModel,
    required this.settings,
    required super.backendType,
  });

  ButtplugClient? _client;
  int? _deviceIndex;

  ButtplugBackendSettings settings;

  String get serverUrl => "ws://${settings.host}:${settings.port}";
  final Signal<bool> _connected = signal(false);
  final Signal<bool> _isConnecting = signal(false);

  @override
  ReadonlySignal<bool> get connected => _connected;

  @override
  ReadonlySignal<bool> get isConnecting => _isConnecting;

  @override
  bool get isBluetooth => false;

  final _saveDebounce = Debouncer(milliseconds: 500);

  @override
  Widget settingsWidget(BuildContext context) {
    return _ButtplugSettingsForm(
      settings: settings,
      onChanged: (updated) {
        settings = updated;
        _saveSettings();
      },
    );
  }

  Future<void> _saveSettings() async {
    _saveDebounce.run(() async {
      await KVStore.put(ButtplugBackendSettings.key, settings.toJson());
    });
  }

  @override
  Future<void> tryConnect() async {
    await _disconnect();
    _connected.value = false;

    _isConnecting.value = true;
    final client = _client = ButtplugClient('Syncopathy');
    // Cancelling disposes the backend, which takes the client away.
    bool cancelled() => !identical(_client, client);

    try {
      await client.connect(ButtplugWebsocketClientConnector(serverUrl));
      Logger.info("Successfully connected to Buttplug server.");

      Logger.info("Waiting for device...");
      await client.startScanning();
      await Future.delayed(Duration(seconds: 3));
      if (cancelled()) return;

      final strokerDevice = client.devices.values.firstWhereOrNull(
        (x) => x.features.values.any(
          (feature) => feature.hasOutput(OutputType.hwPositionWithDuration),
        ),
      );

      if (strokerDevice != null) {
        Logger.info(
          "Found device: ${strokerDevice.displayName ?? strokerDevice.name}",
        );
        _deviceIndex = strokerDevice.index;
        _connected.value = true;
      } else {
        AlertManager.showError("No compatible Buttplug device found.");
        await client.disconnect();
      }
      await client.stopScanning();
    } catch (e) {
      if (cancelled()) return;
      AlertManager.showError("Buttplug connection error: $e");
      _connected.value = false;
      _client = null;
      _deviceIndex = null;
    }
    _isConnecting.value = false;
  }

  @override
  void positionWithDuration(double relPos, int moveOverTimeMs) {
    final client = _client;
    if (client == null || _deviceIndex == null) return;
    if (!client.connected()) {
      if (_connected.value) {
        Logger.warning("Lost the connection to the Buttplug server.");
        _connected.value = false;
      }
      return;
    }

    // Looked up for every move: a device that drops out and comes back is a new
    // object under the same index.
    final features = client.devices[_deviceIndex]?.features.values ?? const [];
    for (final feature in features) {
      final output = feature.feature.output?[OutputType.hwPositionWithDuration];
      // The client rejects a duration outside the advertised range, which a long
      // gap in a script can exceed.
      if (output?.duration case [final min, final max] when min <= max) {
        final move = DeviceOutput.positionWithDuration.percent(
          relPos,
          moveOverTimeMs.clamp(min, max),
        );
        unawaited(
          feature.runOutput(move).catchError((Object e) {
            // Disconnecting rejects the moves still waiting for a reply.
            if (identical(_client, client)) {
              Logger.warning("Buttplug move failed: $e");
            }
          }),
        );
      }
    }
  }

  @override
  Future<void> dispose() async {
    await super.dispose();
    await _disconnect();
    _connected.value = false;
    _isConnecting.value = false;
  }

  Future<void> _disconnect() async {
    final client = _client;
    _client = null;
    _deviceIndex = null;
    try {
      // Closing never completes while the server has not answered yet, so don't
      // let it block cancelling or the next connection.
      await client?.disconnect().timeout(const Duration(seconds: 1));
    } catch (_) {}
  }
}

/// The connection form for the Buttplug backend (server address + port, with a
/// reset-to-defaults button). Kept separate from the backend so the device
/// logic doesn't own form layout, validators and the hostname regex. Mutates the
/// passed [settings] in place and reports changes via [onChanged].
class _ButtplugSettingsForm extends StatefulWidget {
  final ButtplugBackendSettings settings;
  final void Function(ButtplugBackendSettings settings) onChanged;

  const _ButtplugSettingsForm({
    required this.settings,
    required this.onChanged,
  });

  @override
  State<_ButtplugSettingsForm> createState() => _ButtplugSettingsFormState();
}

class _ButtplugSettingsFormState extends State<_ButtplugSettingsForm> {
  final _formKey = GlobalKey<FormState>();
  late ButtplugBackendSettings _settings = widget.settings;

  // Valid hostname or IPv4 address.
  static final _hostRegex = RegExp(
    r'^((25[0-5]|(2[0-4]|1\d|[1-9]|)\d)\.?\b){4}$|^([a-zA-Z0-9]|[a-zA-Z0-9][a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])(\.([a-zA-Z0-9]|[a-zA-Z0-9][a-zA-Z0-9\-]{0,61}[a-zA-Z0-9]))*$',
  );

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: () {
        if (_formKey.currentState?.validate() ?? false) {
          _formKey.currentState?.save();
          widget.onChanged(_settings);
        }
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Hostname/IP Field
          Expanded(
            flex: 3,
            child: TextFormField(
              initialValue: _settings.host,
              onSaved: (newValue) =>
                  _settings.host = newValue ?? _settings.host,
              decoration: const InputDecoration(
                labelText: 'Server Address',
                hintText: 'localhost',
                prefixText: 'ws://',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Hostname is required';
                }
                if (!_hostRegex.hasMatch(value)) {
                  return 'Invalid hostname or IP address';
                }
                return null;
              },
            ),
          ),
          const SizedBox(width: 8),
          // Port Field
          Expanded(
            flex: 1,
            child: TextFormField(
              initialValue: _settings.port.toString(),
              onSaved: (newValue) {
                if (newValue != null) {
                  _settings.port = int.tryParse(newValue) ?? _settings.port;
                }
              },
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Port',
                hintText: '12345',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final port = int.tryParse(value ?? '');
                if (port == null || port < 1 || port > 65535) {
                  return 'Invalid Port';
                }
                return null;
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4.0, left: 16.0),
            child: IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Reset to Defaults',
              onPressed: () {
                _settings = ButtplugBackendSettings();
                _formKey.currentState?.reset();
                widget.onChanged(_settings);
              },
            ),
          ),
        ],
      ),
    );
  }
}
