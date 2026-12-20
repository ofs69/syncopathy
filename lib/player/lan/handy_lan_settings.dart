import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/lan/handy_lan_backend.dart';
import 'package:syncopathy/player/lan/handy_lan_pairing.dart';
import 'package:syncopathy/player/lan/handy_lan_server.dart';

String _endpoint(String host) => '$host:${HandyLanServer.defaultPort}';

const _setupHint = 'Turn on Bluetooth to pair. Use Wi-Fi for playback.';
const _dialogInset = EdgeInsets.symmetric(horizontal: 16, vertical: 24);
const lanCloudRestoreMessage =
    'Stop playback and return to Handy’s server. You may need Bluetooth to confirm the change.';

class HandyLanSettings extends StatelessWidget {
  const HandyLanSettings(this.backend, {super.key});
  final HandyLanBackend backend;

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final theme = Theme.of(context);
      final phase = backend.phase.value;
      final saved = backend.pairing.value;
      final destination = saved == null
          ? null
          : '${saved.name} · Syncopathy at ${_endpoint(saved.host)}';
      final session = backend.session.value;
      final busy = backend.isConnecting.value;
      final pending = saved?.restorePending == true && session == null;
      final restore = backend.restoreOnDisconnect.value;
      final notice = backend.notice.value;
      final mode = switch (backend.radio.value) {
        ConnectionMode.CONNECTION_MODE_WIFI => 'Wi-Fi only',
        ConnectionMode.CONNECTION_MODE_WIFI_AND_BLE => 'Wi-Fi + Bluetooth',
        _ => 'Wi-Fi',
      };
      final (title, hint) = switch (phase) {
        LanPhase.idle when saved == null => ('Pair your Handy', _setupHint),
        LanPhase.idle when pending => (
          'Check your server',
          'Enable Bluetooth to check the server.',
        ),
        LanPhase.idle => (
          'Local pairing saved',
          'Select Update pairing if this computer’s IP changes.',
        ),
        LanPhase.joining => ('Joining Wi-Fi', null),
        LanPhase.restoring => (
          'Restoring official server',
          'Keep the Handy powered on.',
        ),
        LanPhase.scanning => (
          'Finding your Handy',
          'Keep Bluetooth enabled and the Handy nearby.',
        ),
        LanPhase.confirming => ('Check your device', null),
        LanPhase.saving => ('Finishing up', 'Keep the Handy powered on.'),
        LanPhase.waiting => (
          'Listening for your Handy',
          'Connect your Handy to the same Wi-Fi network.',
        ),
        LanPhase.syncing => ('Synchronizing clocks', null),
        LanPhase.connected => ('Connected · $mode', null),
      };
      final connection = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _LanHeading(title, busy: busy, showHelp: true),
          if (destination != null && session == null) ...[
            Text(destination, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 4),
          ],
          if (notice != null)
            Semantics(
              liveRegion: true,
              child: Text(
                notice,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            )
          else if (hint != null)
            Text(
              hint,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          if (phase == LanPhase.idle) ...[
            const SizedBox(height: 6),
            const _FirmwareNotice(),
          ],
          if (destination != null && session != null)
            ExpansionTile(
              tilePadding: const EdgeInsetsDirectional.only(end: 16),
              dense: true,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              expandedAlignment: Alignment.centerLeft,
              title: Text(destination, style: theme.textTheme.bodyMedium),
              subtitle: Text(
                'WebSocket · ${session.roundTripMs} ms round trip',
                style: theme.textTheme.bodySmall,
              ),
              childrenPadding: const EdgeInsets.only(bottom: 8),
              children: [
                Text(
                  'Cloud control is paused during local playback.',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  session.telemetry.details.value,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          _ConnectionActions(
            children: [
              if (phase == LanPhase.idle) ...[
                FilledButton.icon(
                  onPressed: pending
                      ? () => backend.configure(
                          context,
                          action: LanAction.official,
                        )
                      : saved == null
                      ? () => backend.configure(context)
                      : backend.tryConnect,
                  icon: Icon(
                    saved == null || pending
                        ? Icons.bluetooth_searching
                        : Icons.wifi,
                  ),
                  label: Text(
                    pending
                        ? 'Check server'
                        : saved == null
                        ? 'Find Handy'
                        : 'Connect',
                  ),
                ),
                if (pending)
                  TextButton(
                    onPressed: backend.tryConnect,
                    child: const Text('Reconnect locally'),
                  ),
                if (saved != null)
                  TextButton(
                    onPressed: () => backend.configure(context),
                    child: const Text('Update pairing'),
                  ),
                if (!pending)
                  TextButton(
                    onPressed: () =>
                        backend.configure(context, action: LanAction.official),
                    child: const Text('Restore cloud now'),
                  ),
                if (saved != null && saved.original.environment != 0)
                  TextButton(
                    onPressed: () =>
                        backend.configure(context, action: LanAction.previous),
                    child: const Text('Restore previous server'),
                  ),
              ] else if (session != null) ...[
                OutlinedButton(
                  onPressed: () => backend.endSession(),
                  child: const Text('Disconnect'),
                ),
                if (!restore)
                  TextButton(
                    onPressed: () async {
                      if (await _confirmRestore(context) &&
                          context.mounted &&
                          backend.session.value == session) {
                        await backend.endSession(restore: true);
                      }
                    },
                    child: const Text('Restore cloud now'),
                  ),
                if (backend.radio.value ==
                    ConnectionMode.CONNECTION_MODE_WIFI_AND_BLE)
                  TextButton(
                    onPressed: backend.switchingRadio.value
                        ? null
                        : () => backend.useWifiOnly(),
                    child: Text(
                      backend.switchingRadio.value
                          ? 'Switching…'
                          : 'Use Wi-Fi only',
                    ),
                  ),
              ] else if (phase == LanPhase.waiting || phase == LanPhase.syncing)
                OutlinedButton(
                  onPressed: () => backend.endSession(restore: false),
                  child: const Text('Stop listening'),
                )
              else if (backend.canCancelConnection)
                OutlinedButton(
                  onPressed: () =>
                      context.read<PlayerModel>().disconnectBackend(),
                  child: const Text('Cancel'),
                ),
            ],
          ),
        ],
      );
      if (session == null && (phase != LanPhase.idle || pending)) {
        return connection;
      }
      final saving = backend.savingPreference.value;
      return LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final wide = constraints.maxWidth >= 800 * scale;
          final choice = _DisconnectChoice(
            restore: restore,
            onChanged: saving ? null : backend.setRestoreOnDisconnect,
            wide: wide,
          );
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 11, child: connection),
                const SizedBox(width: 24),
                Expanded(
                  flex: 10,
                  child: Container(
                    padding: const EdgeInsetsDirectional.only(start: 24),
                    decoration: BoxDecoration(
                      border: BorderDirectional(
                        start: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    child: choice,
                  ),
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [connection, const Divider(height: 32), choice],
          );
        },
      );
    },
  );
}

class _LanHeading extends StatelessWidget {
  const _LanHeading(
    this.title, {
    this.busy = false,
    this.showHelp = false,
    this.wide = false,
  });

  final String title;
  final bool busy;
  final bool showHelp;
  final bool wide;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: showHelp || wide ? 48 : 32),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (busy)
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        if (showHelp)
          const Padding(
            padding: EdgeInsetsDirectional.only(end: 4),
            child: _ServerRecoveryHelp(),
          ),
      ],
    ),
  );
}

class _ConnectionActions extends StatelessWidget {
  const _ConnectionActions({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final compact =
              constraints.maxWidth < (children.length > 2 ? 410 : 315) * scale;
          if (compact) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                children.first,
                if (children.length > 1)
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: children.skip(1).toList(),
                  ),
              ],
            );
          }
          return Wrap(spacing: 8, runSpacing: 4, children: children);
        },
      ),
    );
  }
}

class _FirmwareNotice extends StatelessWidget {
  const _FirmwareNotice();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      handyFirmwareRequirement,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.primary,
      ),
    );
  }
}

// The toolbar can start setup without ever showing the LAN settings panel.
Future<bool> confirmLanSetup(BuildContext context) => _confirm(
  context,
  'Set up Handy LAN',
  const Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [_FirmwareNotice(), SizedBox(height: 8), Text(_setupHint)],
  ),
  'Find Handy',
);

class _DisconnectChoice extends StatelessWidget {
  const _DisconnectChoice({
    required this.restore,
    required this.onChanged,
    this.showHelp = false,
    this.wide = false,
  });

  final bool restore;
  final ValueChanged<bool>? onChanged;
  final bool showHelp;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _LanHeading('On disconnect or exit', showHelp: showHelp, wide: wide),
        const SizedBox(height: 4),
        SegmentedButton<bool>(
          expandedInsets: EdgeInsets.zero,
          style: SegmentedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6),
          ),
          segments: const [
            ButtonSegment(
              value: false,
              label: Text('Stay local', textAlign: TextAlign.center),
            ),
            ButtonSegment(
              value: true,
              label: Text('Return to cloud', textAlign: TextAlign.center),
            ),
          ],
          selected: {restore},
          onSelectionChanged: onChanged == null
              ? null
              : (choice) => onChanged!(choice.single),
        ),
        const SizedBox(height: 8),
        Text(
          restore
              ? 'Restore cloud control. Pair via Bluetooth each time.'
              : 'Keep this computer paired. Cloud control stays off.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 4),
        Text(
          restore
              ? 'Recommended if this computer’s IP changes.'
              : 'For a dynamic IP, select “Return to cloud” and pair each time.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ServerRecoveryHelp extends StatelessWidget {
  const _ServerRecoveryHelp();

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'How to restore the official server',
    icon: const Icon(Icons.info_outline, size: 20),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: _dialogInset,
        title: const Text('Restore cloud control'),
        scrollable: true,
        content: SizedBox(
          width: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'You can always restore the official server with the Handy '
                'Onboarding app, even without this computer.',
              ),
              const SizedBox(height: 12),
              const Text(
                'Connect to your Handy over Bluetooth. Open Settings, then Advanced.',
              ),
              const SizedBox(height: 6),
              Text(
                'Set Server Environment to Production.',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
  );
}

Future<bool> _confirmRestore(BuildContext context) => _confirm(
  context,
  'Restore official server',
  const Text(lanCloudRestoreMessage),
  'Restore',
);

Future<bool> confirmEnableWifi(
  BuildContext context,
  String name,
  String id,
) => _confirm(
  context,
  'Join saved Wi-Fi',
  Text(
    '$name · $id\n\nConnect to the Handy’s saved Wi-Fi network. Bluetooth stays on during setup.',
  ),
  'Turn on Wi-Fi',
);

Future<bool> _confirm(
  BuildContext context,
  String title,
  Widget detail,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: _dialogInset,
        title: Text(title),
        content: SizedBox(width: 380, child: detail),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

enum LanAction { pair, previous, official }

typedef LanChoice = ({String host, bool wifiOnly, bool restoreOnDisconnect});

Future<LanChoice?> confirmLanPairing(
  BuildContext context, {
  required String name,
  required String id,
  required String? peer,
  required List<LanInterface> interfaces,
  required LanAction action,
  bool alreadyOfficial = false,
  bool restoreOnDisconnect = false,
}) {
  var selected = interfaces.firstOrNull?.host ?? '';
  final restore = action != LanAction.pair;
  final official = action == LanAction.official;
  var wifiOnly = true;
  var returnToCloud = restoreOnDisconnect;
  return showDialog<LanChoice>(
    context: context,
    builder: (context) => AlertDialog(
      insetPadding: _dialogInset,
      title: Text(switch (action) {
        LanAction.official =>
          alreadyOfficial
              ? 'Official server verified'
              : 'Restore official server',
        LanAction.previous => 'Restore previous server',
        LanAction.pair => 'Pair with Syncopathy',
      }),
      scrollable: true,
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [Text(id), if (peer != null) Text(peer)],
            ),
            const SizedBox(height: 16),
            if (restore)
              Text(
                official
                    ? alreadyOfficial
                          ? 'Select Finish to clear the saved local pairing.'
                          : 'Restore cloud control and remove this local pairing.'
                    : 'Restore the saved server and remove this local pairing.',
              )
            else ...[
              DropdownButtonFormField<String>(
                isExpanded: true,
                itemHeight: null,
                decoration: const InputDecoration(
                  labelText: 'This computer’s IP and port',
                ),
                initialValue: selected,
                selectedItemBuilder: (context) => [
                  for (final network in interfaces)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(_endpoint(network.host)),
                    ),
                ],
                items: [
                  for (final network in interfaces)
                    DropdownMenuItem(
                      value: network.host,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_endpoint(network.host)),
                            Text(
                              network.name,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                onChanged: (value) => selected = value ?? selected,
              ),
              const SizedBox(height: 8),
              Text(
                'Pair other apps separately if they use a different port.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              StatefulBuilder(
                builder: (context, update) => _DisconnectChoice(
                  restore: returnToCloud,
                  onChanged: (value) => update(() => returnToCloud = value),
                  showHelp: true,
                ),
              ),
              const SizedBox(height: 12),
              StatefulBuilder(
                builder: (context, update) => CheckboxListTile(
                  value: wifiOnly,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (value) => update(() => wifiOnly = value ?? false),
                  title: const Text('Switch to Wi-Fi only'),
                  subtitle: const Text('Bluetooth turns off after pairing.'),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'WebSocket traffic is unencrypted. Use a trusted network.',
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, (
            host: selected,
            wifiOnly: wifiOnly,
            restoreOnDisconnect: returnToCloud,
          )),
          child: Text(
            official && alreadyOfficial
                ? 'Finish'
                : restore
                ? 'Restore'
                : 'Pair and connect',
          ),
        ),
      ],
    ),
  );
}
