import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/home_target.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/shortcut_settings.dart';
import 'package:syncopathy/platform/library/library.dart' as media_library;
import 'package:syncopathy/player/handy_bluetooth_backend_base.dart';
import 'package:syncopathy/player/hwdec_mode.dart';
import 'package:syncopathy/player/player_backend_type.dart';
import 'package:syncopathy/update_checker.dart';
import 'package:syncopathy/web/version_info.dart';
import 'package:syncopathy/widgets/shortcut_rebind_dialog.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final isUpdateCheckingSignal = signal<bool>(false);
  final statusUpdateMessageSignal = signal<String?>(null);

  Future<void> _addPath() async {
    final settings = context.read<SettingsModel>();
    final selectedDirectory = await FilePicker.pickDirectory();

    if (selectedDirectory != null) {
      settings.mediaPaths.value = [
        ...settings.mediaPaths.value,
        selectedDirectory.toFilePath(),
      ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final cardBuilders = _getCardBuilders();
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final inset = narrow ? 12.0 : 24.0;
    final gap = narrow ? 12.0 : 20.0;
    return SingleChildScrollView(
      padding: EdgeInsets.all(inset),
      child: MasonryGridView.count(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        crossAxisCount: (MediaQuery.of(context).size.width / 500.0)
            .clamp(1, 3)
            .toInt(),
        itemCount: cardBuilders.length,
        mainAxisSpacing: gap,
        crossAxisSpacing: gap,
        itemBuilder: (context, index) {
          return cardBuilders[index](context);
        },
      ),
    );
  }

  List<Widget Function(BuildContext)> _getCardBuilders() {
    return [
      (context) => _buildSettingsCard(
        context,
        title: 'Player Backend',
        children: [_buildPlayerBackendSettings(context)],
      ),
      if (!syncopathySimpleMode)
        (context) => _buildSettingsCard(
          context,
          title: 'Media Library Paths',
          subtitle:
              'Folders to search for videos and funscripts (searched recursively).',
          children: [_buildMediaPaths(context)],
        ),
      (context) => _buildSettingsCard(
        context,
        title: 'Video Player',
        children: [
          if (!kIsWeb) _buildEmbeddedVideoPlayerSettings(context),
          if (!syncopathySimpleMode)
            _buildAutoSwitchToVideoPlayerTabSettings(context),
          _buildSkipToActionSettings(context),
          if (!kIsWeb) _buildHwdecSettings(context),
        ],
      ),
      (context) => _buildSettingsCard(
        context,
        title: 'Home Mode',
        subtitle:
            'Parks the device at one end of the stroke and stops the '
            'script from driving it.',
        children: [
          _buildAutoHomeOnPauseSettings(context),
          _buildHomeMoveDurationSettings(context),
        ],
      ),
      (context) => _buildSettingsCard(
        context,
        title: 'Shortcuts',
        children: [_buildShortcutSettings(context)],
      ),
      // Native only, and library only: it serves the indexed media library, so
      // it has nothing to publish in simple mode.
      if (!kIsWeb && !syncopathySimpleMode)
        (context) => _buildSettingsCard(
          context,
          title: 'HereSphere',
          subtitle:
              'Stream this library to HereSphere while Syncopathy keeps '
              'driving the device.',
          children: [media_library.hereSphereSettings()],
        ),
      if (!kIsWeb && !syncopathySimpleMode)
        (context) => _buildSettingsCard(
          context,
          title: 'VideoFrameVR',
          subtitle:
              'Drive the device from a video playing in VideoFrameVR on a '
              'Steam Frame or a Linux PC.',
          children: [media_library.videoFrameVrSettings()],
        ),
      if (!kIsWeb)
        (context) => _buildSettingsCard(
          context,
          title: 'Data Management',
          children: [media_library.dataManagement()],
        ),
      (context) => _buildSettingsCard(
        context,
        title: kIsWeb ? 'Web version' : 'App',
        children: [
          if (kIsWeb) const WebVersionInfo() else _buildUpdateChecker(context),
        ],
      ),
    ];
  }

  Widget _buildSettingsCard(
    BuildContext context, {
    required String title,
    String? subtitle,
    required List<Widget> children,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ListTileTheme.merge(
          contentPadding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMediaPaths(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return Column(
      children: [
        Container(
          constraints: BoxConstraints(minHeight: 100, maxHeight: 300),
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).dividerColor),
            borderRadius: BorderRadius.circular(8),
          ),
          child: SignalBuilder(
            builder: (context) => ListView.builder(
              itemCount: settings.mediaPaths.value.length,
              shrinkWrap: true,
              itemBuilder: (context, index) {
                final path = settings.mediaPaths.value[index];
                return ListTile(
                  contentPadding: EdgeInsets.fromLTRB(8.0, 0.0, 8.0, 0.0),
                  title: Text(path),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Remove path',
                    onPressed: () {
                      settings.mediaPaths.remove(path);
                    },
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: _addPath,
          icon: const Icon(Icons.folder_open),
          label: const Text('Add Media Path'),
        ),
      ],
    );
  }

  Widget _buildSkipToActionSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) => SwitchListTile(
        title: const Text('Skip to action'),
        subtitle: const Text('Skips to the part where the funscript begins.'),
        value: settings.skipToAction.value,
        onChanged: (value) {
          settings.skipToAction.value = value;
        },
        secondary: const Icon(Icons.skip_next),
      ),
    );
  }

  Widget _buildAutoHomeOnPauseSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) => SwitchListTile(
        title: const Text('Home on pause'),
        subtitle: const Text(
          'Turn Home Mode on when playback pauses and off again when it '
          'resumes. Home Mode you switched on yourself is left alone.',
        ),
        value: settings.autoHomeOnPause.value,
        onChanged: (value) {
          settings.autoHomeOnPause.value = value;
        },
        secondary: const Icon(Icons.pause_circle_outline),
        isThreeLine: true,
      ),
    );
  }

  Widget _buildHomeMoveDurationSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) {
        final durationMs = settings.homeMoveDurationMs.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: const Icon(Icons.speed),
              title: const Text('Home speed'),
              subtitle: Text(
                'How long the device takes to travel to the parked position: '
                '${(durationMs / 1000.0).toStringAsFixed(2)} s.',
              ),
              isThreeLine: true,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Slider(
                value: durationMs.toDouble(),
                min: HomeTarget.minMoveDurationMs.toDouble(),
                max: HomeTarget.maxMoveDurationMs.toDouble(),
                // 100 ms steps: finer than the motor can meaningfully honour.
                divisions:
                    (HomeTarget.maxMoveDurationMs -
                        HomeTarget.minMoveDurationMs) ~/
                    100,
                label: '$durationMs ms',
                onChanged: (value) {
                  settings.homeMoveDurationMs.value = value.round();
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildShortcutSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) {
        final customShortcuts = settings.customShortcuts.value;
        return Column(
          children: ShortcutDefinitions.forMode(simple: syncopathySimpleMode)
              .map((shortcut) {
                final binding =
                    customShortcuts[shortcut.id] ?? shortcut.defaultBinding;
                return ListTile(
                  title: Text(shortcut.name),
                  subtitle: Text(shortcut.description),
                  trailing: OutlinedButton(
                    onPressed: () => _showRebindDialog(context, shortcut),
                    child: Text(binding.toString()),
                  ),
                );
              })
              .toList(),
        );
      },
    );
  }

  Future<void> _showRebindDialog(
    BuildContext context,
    AppShortcut shortcut,
  ) async {
    final settings = context.read<SettingsModel>();

    final ShortcutBinding? newBinding = await showDialog<ShortcutBinding>(
      context: context,
      builder: (context) => ShortcutRebindDialog(shortcut: shortcut),
    );

    if (newBinding != null) {
      settings.customShortcuts.value = {
        ...settings.customShortcuts.value,
        shortcut.id: newBinding,
      };
    }
  }

  Widget _buildEmbeddedVideoPlayerSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) => SwitchListTile(
        title: const Text('Use Embedded Video Player'),
        subtitle: const Text(
          'Enables an embedded video player (Requires Restart).',
        ),
        value: settings.embeddedVideoPlayer.value,
        onChanged: (value) {
          settings.embeddedVideoPlayer.value = value;
        },
        secondary: const Icon(Icons.video_collection),
        isThreeLine: true,
      ),
    );
  }

  Widget _buildHwdecSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    final overridden = hwdecOverride != null;

    return SignalBuilder(
      builder: (context) {
        final mode = settings.hwdecMode.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: const Icon(Icons.memory),
              title: const Text('Hardware Decoding'),
              subtitle: Text(
                overridden
                    // The command line wins, so say so rather than letting the
                    // dropdown imply a change would take effect.
                    ? 'Overridden by --hwdec=$hwdecOverride for this run.'
                    : mode.description,
              ),
              isThreeLine: true,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _labelled(
                'Hardware decoding',
                DropdownMenu<HwdecMode>(
                  initialSelection: mode,
                  enabled: !overridden,
                  expandedInsets: EdgeInsets.zero,
                  requestFocusOnTap: false,
                  enableSearch: false,
                  helperText:
                      'Switch back if video turns black or fails to play.',
                  inputDecorationTheme: const InputDecorationTheme(
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8.0,
                      vertical: 8.0,
                    ),
                  ),
                  dropdownMenuEntries: HwdecMode.values
                      .map(
                        (e) => DropdownMenuEntry<HwdecMode>(
                          value: e,
                          label: e.toDisplayString(),
                        ),
                      )
                      .toList(),
                  onSelected: (selected) {
                    if (selected != null) settings.hwdecMode.value = selected;
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAutoSwitchToVideoPlayerTabSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) => SwitchListTile(
        title: const Text('Auto Switch to Video Player Tab'),
        subtitle: const Text(
          'Automatically switches to the video player tab when a video is loaded.',
        ),
        value: settings.autoSwitchToVideoPlayerTab.value,
        onChanged: (value) {
          settings.autoSwitchToVideoPlayerTab.value = value;
        },
        secondary: const Icon(Icons.tab),
        isThreeLine: true,
      ),
    );
  }

  Widget _buildUpdateChecker(BuildContext context) {
    return Column(
      children: [
        FutureBuilder<PackageInfo>(
          future: PackageInfo.fromPlatform(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const SizedBox.shrink();
            final info = snapshot.data!;

            return SignalBuilder(
              builder: (context) => ListTile(
                title: Text(
                  '${info.appName} v${info.version}+${info.buildNumber}',
                ),
                subtitle: statusUpdateMessageSignal.value != null
                    ? Text(statusUpdateMessageSignal.value!)
                    : null,
                onTap: () => UpdateChecker.openReleasePage(),
              ),
            );
          },
        ),
        SignalBuilder(
          builder: (context) {
            final isChecking = isUpdateCheckingSignal.value;

            return ListTile(
              title: const Text('Check for updates'),
              subtitle: const Text(
                "Check the github repository for new releases.",
              ),
              trailing: isChecking
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.update),
              onTap: isChecking
                  ? null
                  : () async {
                      isUpdateCheckingSignal.value = true;
                      statusUpdateMessageSignal.value = "Checking...";

                      try {
                        final latestVersion =
                            await UpdateChecker.checkForUpdates();
                        statusUpdateMessageSignal.value = latestVersion == null
                            ? "Up to date!"
                            : "New version: $latestVersion";
                      } finally {
                        isUpdateCheckingSignal.value = false;
                      }
                    },
            );
          },
        ),
      ],
    );
  }

  /// Names a [DropdownMenu] for screen readers without the floating label it
  /// would otherwise need: the setting's title already sits above it.
  Widget _labelled(String label, Widget dropdown) => MergeSemantics(
    child: Semantics(label: label, child: dropdown),
  );

  String _backendLabel(PlayerBackendType type) {
    if (!kIsWeb) return type.toDisplayString();
    return switch (type) {
      PlayerBackendType.handyStrokerStreamingBluetooth => 'Handy HSP Bluetooth',
      PlayerBackendType.handyStrokerCommand => 'Handy HDSP',
      _ => type.toDisplayString(),
    };
  }

  Widget _buildPlayerBackendSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    final playerModel = context.read<PlayerModel>();

    return SignalBuilder(
      builder: (context) {
        final backend = playerModel.playerBackend.value;
        final backendType = settings.playerBackendType.value;
        final isLoaded =
            backend?.backendType != null && backend?.backendType == backendType;

        return Column(
          children: [
            if (!isLoaded)
              const Center(child: CircularProgressIndicator())
            else
              _labelled(
                'Player backend',
                DropdownMenu<PlayerBackendType>(
                  initialSelection: backendType,
                  expandedInsets: EdgeInsets.zero,
                  requestFocusOnTap: false,
                  enableSearch: false,
                  inputDecorationTheme: const InputDecorationTheme(
                    contentPadding: EdgeInsets.symmetric(vertical: 8.0),
                  ),
                  dropdownMenuEntries: PlayerBackendType.values
                      .where(
                        (e) =>
                            !kIsWeb ||
                            e != PlayerBackendType.handyStrokerStreamingLan,
                      )
                      .map((e) {
                        return DropdownMenuEntry<PlayerBackendType>(
                          value: e,
                          label: _backendLabel(e),
                        );
                      })
                      .toList(),
                  onSelected: (selectedEnum) {
                    if (selectedEnum != null) {
                      settings.playerBackendType.value = selectedEnum;
                    }
                  },
                ),
              ),
            if (isLoaded &&
                backendType == PlayerBackendType.handyStrokerStreamingLan)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: backend!.settingsWidget(context),
              )
            else if (backend != null && isLoaded)
              ListTile(title: backend.settingsWidget(context)),
            // LAN reconnects passively while the listener is enabled.
            if (!kIsWeb && backend != null && isLoaded && backend.isBluetooth)
              _buildAutoReconnectSettings(context),
          ],
        );
      },
    );
  }

  Widget _buildAutoReconnectSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) => SwitchListTile(
        title: const Text('Reconnect automatically'),
        subtitle: const Text(
          'If the Bluetooth connection drops, scan for the device again and '
          'reconnect. Gives up after '
          '${HandyBluetoothBackendBase.maxReconnectAttempts} attempts.',
        ),
        value: settings.autoReconnect.value,
        onChanged: (value) {
          settings.autoReconnect.value = value;
        },
        secondary: const Icon(Icons.bluetooth_searching),
      ),
    );
  }
}
