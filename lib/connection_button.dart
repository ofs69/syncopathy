import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/constants.dart';
import 'package:syncopathy/helper/extensions.dart';
import 'package:syncopathy/helper/switcher_fade.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/platform/bluetooth_support.dart';
import 'package:syncopathy/player/player_backend_type.dart';

class ConnectionButton extends StatelessWidget {
  const ConnectionButton({super.key, this.compact = false});

  final bool compact;

  Future<void> _confirmDisconnect(
    BuildContext context,
    PlayerModel playerModel,
  ) async {
    final backend = playerModel.playerBackend.value;
    final lan =
        backend?.backendType == PlayerBackendType.handyStrokerStreamingLan;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lan ? 'Disconnect Handy' : 'Disconnect device?'),
        scrollable: lan,
        insetPadding: lan
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 24)
            : null,
        content: SizedBox(
          width: lan ? 380 : null,
          child: Text(
            backend?.disconnectMessage ?? 'Playback on the device will stop.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          if (lan)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Disconnect'),
            )
          else
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Disconnect'),
            ),
        ],
      ),
    );
    if (confirmed == true) {
      playerModel.disconnectBackend();
    }
  }

  @override
  Widget build(BuildContext context) {
    final playerModel = context.read<PlayerModel>();

    return SignalBuilder(
      builder: (context) {
        final backend = playerModel.playerBackend.value;
        final isConnecting = backend?.isConnecting.value ?? false;
        final isBluetooth = backend?.isBluetooth ?? true;
        final setup = backend?.setupAction(context);
        final colorScheme = Theme.of(context).colorScheme;

        // Shared border so all three states keep the same footprint and swapping
        // between them doesn't reshape the control or shift toolbar neighbours.
        final buttonStyle = TextButton.styleFrom(
          visualDensity: syncopathySimpleMode ? VisualDensity.standard : null,
          side: BorderSide(
            color: colorScheme.outline.withAlphaF(0.5),
            width: 1.0,
          ),
        );

        Widget button(Widget icon, String label, VoidCallback? onPressed) {
          if (compact) {
            return IconButton(icon: icon, tooltip: label, onPressed: onPressed);
          }
          return TextButton.icon(
            icon: icon,
            label: Text(label),
            onPressed: onPressed,
            style: buttonStyle,
          );
        }

        final Widget child;
        if (isBluetooth && !bluetoothSupported) {
          child = Tooltip(
            key: const ValueKey('unavailable'),
            message: bluetoothUnavailable,
            child: button(
              const Icon(Icons.bluetooth_disabled),
              'Bluetooth unavailable',
              () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text(bluetoothUnavailable)),
                );
              },
            ),
          );
        } else if (isConnecting) {
          // The scan/connect can otherwise spin forever; tapping tears the
          // backend down, aborting it.
          child = Tooltip(
            key: const ValueKey('connecting'),
            message: backend!.canCancelConnection
                ? 'Tap to cancel'
                : 'Please wait',
            child: button(
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              backend.connectionProgress ??
                  (isBluetooth ? "Scanning…" : "Connecting…"),
              backend.canCancelConnection
                  ? playerModel.disconnectBackend
                  : null,
            ),
          );
        } else if (setup != null) {
          child = button(
            const Icon(Icons.add_link),
            backend!.setupLabel,
            setup,
          );
        } else {
          final connected = backend?.connected.value ?? false;
          final connectedIcon = isBluetooth
              ? Icons.bluetooth_connected
              : Icons.wifi;
          final disconnectedIcon = isBluetooth
              ? Icons.bluetooth_disabled
              : Icons.wifi_off;

          child = Tooltip(
            key: const ValueKey('idle'),
            message: connected
                ? "Connected — tap to disconnect"
                : "Disconnected — tap to connect",
            child: button(
              Icon(
                connected ? connectedIcon : disconnectedIcon,
                color: connected ? successColor : colorScheme.error,
              ),
              connected ? "Connected" : (kIsWeb ? "Connect" : "Disconnected"),
              () => connected
                  ? _confirmDisconnect(context, playerModel)
                  : playerModel.connectBackend(),
            ),
          );
        }

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: switcherFade,
          child: child,
        );
      },
    );
  }
}
