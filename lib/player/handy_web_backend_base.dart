import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store_web.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/debouncer.dart';
import 'package:syncopathy/model/json/handy_native_web_backend_settings.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';
import 'package:syncopathy/player/handy_native_hsp_mixin.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/handy_web.dart';
import 'package:syncopathy/player/player_backend.dart';

abstract class HandyWebBackendBase extends PlayerBackend
    with HandyHspCommandDelegation
    implements IHandyHspBase, ICommandBackendBase {
  @override
  ReadonlySignal<HspStateAdapter?> get hspStateAdapter => handy.hspStateAdapter;

  late final HandyWeb handy;

  HandyWebBackendBase({
    required super.timesource,
    required super.currentlyOpen,
    required super.settingsModel,
    required super.batteryModel,
    required this.webSettings,
    required super.backendType,
  }) {
    handy = HandyWeb(settingsModel.min, settingsModel.max);
  }

  @override
  bool get isBluetooth => false;

  @override
  ReadonlySignal<bool> get connected => handy.connected;

  @override
  ReadonlySignal<bool> get isConnecting => _isConnecting;
  final Signal<bool> _isConnecting = signal(false);

  Function(bool)? hspThresholdReachedHandler;
  Function()? hspLoopedHandler;

  static const String applicationKey = String.fromEnvironment(
    'HANDY_APPLICATION_ID',
    defaultValue: 'YOUR_OWN_APP_KEY',
  );

  final _formKey = GlobalKey<FormState>();
  final _saveDebounce = Debouncer(milliseconds: 500);
  HandyNativeWebBackendSettings webSettings;
  bool _dirty = false;

  Future<void> _saveSettings() async {
    if (!_dirty) return;
    _dirty = false;
    await KVStore.put(HandyNativeWebBackendSettings.key, webSettings.toJson());
  }

  @override
  Widget settingsWidget(BuildContext context) {
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: () {
        if (_formKey.currentState?.validate() ?? false) {
          _formKey.currentState?.save();
          _dirty = true;
          _saveDebounce.run(_saveSettings);
        }
      },
      child: Column(
        children: [
          const Text(handyFirmwareRequirement),
          const SizedBox(height: 8),
          if (kIsWeb) ...[
            const Text(
              'Handy HSP Web sends your connection key and script movement data to the Handy API. Your media stays on this device.',
            ),
            const SizedBox(height: 12),
          ],
          _ConnectionKeyField(
            initialValue: webSettings.connectionKey,
            onSaved: (value) => webSettings.connectionKey =
                value?.trim() ?? webSettings.connectionKey,
          ),
          if (kIsWeb)
            SignalBuilder(
              builder: (context) => Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  KeyValueStore.current?.sessionOnly.value == true
                      ? 'Your key is kept only until you reload or close this tab.'
                      : 'Your key is saved in this browser. Clear the field to forget it on this device.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Future<void> dispose() async {
    // Connecting recreates this backend. Flush the last edit before the
    // replacement reads the key, even if Connect was pressed immediately.
    _saveDebounce.dispose();
    await super.dispose();
    await handy.dispose();
    await _saveSettings();
  }

  @override
  Future<void> tryConnect() async {
    try {
      _isConnecting.value = true;
      await handy.disconnect();
      final ready = await handy.connect(
        webSettings.connectionKey,
        webSettings.applicationKeyOverride ?? applicationKey,
      );
      if (!ready) return;
      // TODO: this is jank
      handy.hspThresholdReached = (starving) =>
          hspThresholdReachedHandler?.call(starving);
      handy.hspLooped = () => hspLoopedHandler?.call();
    } finally {
      _isConnecting.value = false;
    }
  }

  @override
  IHspCommands? get hspCommandTarget => connected.value ? handy : null;
}

class _ConnectionKeyField extends StatefulWidget {
  const _ConnectionKeyField({
    required this.initialValue,
    required this.onSaved,
  });
  final String initialValue;
  final FormFieldSetter<String> onSaved;

  @override
  State<_ConnectionKeyField> createState() => _ConnectionKeyFieldState();
}

class _ConnectionKeyFieldState extends State<_ConnectionKeyField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: widget.initialValue,
    onSaved: widget.onSaved,
    obscureText: _hidden,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(
      labelText: 'Connection Key',
      border: const OutlineInputBorder(),
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Show connection key' : 'Hide connection key',
        icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
        onPressed: () => setState(() => _hidden = !_hidden),
      ),
    ),
  );
}
