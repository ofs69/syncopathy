import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/platform/bluetooth_support.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store_web.dart';
import 'package:syncopathy/update_checker.dart';

class StartupModal extends StatefulWidget {
  const StartupModal({super.key});
  static const int currentModalVersion = 2;

  @override
  State<StartupModal> createState() => _StartupModalState();
}

class _StartupModalState extends State<StartupModal> {
  bool _neverShowAgain = false;

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final temporary = KeyValueStore.current?.sessionOnly.value ?? false;
      final compact = MediaQuery.sizeOf(context).width < 480;
      return AlertDialog(
        constraints: const BoxConstraints(maxWidth: 580),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: const Text('Welcome to Syncopathy Web'),
        titleTextStyle: compact ? Theme.of(context).textTheme.titleLarge : null,
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _tip(
                Icons.folder_open,
                'Open a local video or audio file and add a .funscript to sync a device. Your media stays on this device.',
              ),
              _tip(
                Icons.bluetooth,
                bluetoothSupported
                    ? 'For Bluetooth, use a compatible browser such as Chrome or Edge and choose your device when prompted.'
                    : bluetoothUnavailable,
              ),
              _tip(
                Icons.tab,
                'Keep this tab visible during playback. Switching tabs or minimizing the window can interrupt synchronization.',
              ),
              _tip(
                Icons.movie_outlined,
                'Playback depends on your browser’s supported formats. Script tokens are unsupported.',
              ),
              _tip(
                Icons.computer,
                'For the media library and more formats, use the desktop app.',
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: UpdateChecker.openDesktopDownload,
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.download, size: 20),
                    SizedBox(width: 12),
                    Flexible(child: Text('Download desktop app')),
                  ],
                ),
              ),
              if (temporary) _tip(Icons.warning_amber, KeyValueStore.warning),
            ],
          ),
        ),
        actionsAlignment: temporary
            ? MainAxisAlignment.end
            : MainAxisAlignment.spaceBetween,
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 24, 20),
        actionsOverflowButtonSpacing: 8,
        actions: [
          if (!temporary)
            Semantics(
              checked: _neverShowAgain,
              child: TextButton.icon(
                icon: Icon(
                  _neverShowAgain
                      ? Icons.check_box
                      : Icons.check_box_outline_blank,
                ),
                label: const Text("Don't show again"),
                onPressed: () =>
                    setState(() => _neverShowAgain = !_neverShowAgain),
              ),
            ),
          FilledButton(
            autofocus: true,
            onPressed: () =>
                Navigator.of(context).pop(!temporary && _neverShowAgain),
            child: const Text('Get started'),
          ),
        ],
      );
    },
  );

  Widget _tip(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
