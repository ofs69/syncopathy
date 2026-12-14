import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/platform_utils.dart';
import 'package:syncopathy/heresphere/heresphere_settings_card.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/media_library/delete_media_dialog.dart';
import 'package:syncopathy/media_library/media_manager.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/media_library/thumbnail_generator.dart';
import 'package:syncopathy/model/home_target.dart';
import 'package:syncopathy/model/media_library_settings_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/handy_bluetooth_backend_base.dart';
import 'package:syncopathy/player/hwdec_mode.dart';
import 'package:syncopathy/player/player_backend_type.dart';
import 'package:syncopathy/model/shortcut_settings.dart';
import 'package:syncopathy/widgets/shortcut_rebind_dialog.dart';
import 'package:syncopathy/update_checker.dart';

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
    return SingleChildScrollView(
      padding: EdgeInsets.all(24.0),
      child: MasonryGridView.count(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        crossAxisCount: (MediaQuery.of(context).size.width / 500.0)
            .clamp(1, 3)
            .toInt(),
        itemCount: cardBuilders.length,
        mainAxisSpacing: 24, // Vertical gap between cards
        crossAxisSpacing: 24, // Horizontal gap between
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
          children: const [HereSphereSettingsBody()],
        ),
      if (!kIsWeb)
        (context) => _buildSettingsCard(
          context,
          title: 'Data Management',
          children: [_buildAppDataSettings(context)],
        ),
      (context) => _buildSettingsCard(
        context,
        title: 'App',
        children: [_buildUpdateChecker(context)],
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
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 16),
            ...children,
          ],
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
              padding: const EdgeInsets.fromLTRB(16.0, 0.0, 16.0, 8.0),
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
          children: ShortcutDefinitions.all.map((shortcut) {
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
          }).toList(),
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
      settings.customShortcuts[shortcut.id] = newBinding;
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
              padding: const EdgeInsets.fromLTRB(16.0, 0.0, 16.0, 8.0),
              child: DropdownMenu<HwdecMode>(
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

  Widget _buildAppDataSettings(BuildContext context) {
    final withMedia = !syncopathySimpleMode;
    return Column(
      children: [
        ListTile(
          title: const Text('Open App Data Directory'),
          subtitle: const Text(
            'Opens the directory where application data (e.g., database, thumbnails) are stored.',
          ),
          trailing: const Icon(Icons.folder_open),
          onTap: () async {
            try {
              final directory = await appDataDirectory();
              PlatformUtils.openFileExplorer(directory.path);
            } catch (e) {
              final message = 'Error opening app data directory: $e';
              AlertManager.showError(message);
            }
          },
        ),
        if (Logger.logFilePath != null)
          ListTile(
            title: const Text('Open Log File'),
            subtitle: const Text('Opens the current log file.'),
            trailing: const Icon(Icons.description_outlined),
            onTap: () async {
              final path = Logger.logFilePath;
              if (path != null) {
                PlatformUtils.openFileExplorer(path);
              }
            },
          ),
        if (withMedia)
          ListTile(
            title: const Text('Generate Missing Thumbnails'),
            subtitle: const Text(
              'Scans all videos and generates thumbnails for those that are missing one.',
            ),
            trailing: const Icon(Icons.image_search),
            onTap: () async {
              final shouldGenerate = await _confirmDialog(
                title: 'Confirm Thumbnail Generation',
                content:
                    'This may take a long time depending on the number of videos. Are you sure you want to continue?',
                confirmLabel: 'Generate',
              );

              if (shouldGenerate) {
                if (!mounted) return;
                _generateMissingThumbnails();
              }
            },
          ),
        if (withMedia)
          ListTile(
            title: const Text('Clean Up Library'),
            subtitle: const Text(
              'Removes entries that can no longer be played — missing files, missing or unlinked funscripts, and orphaned records. Script tokens are kept. Nothing is deleted from disk.',
            ),
            trailing: const Icon(Icons.cleaning_services_outlined),
            onTap: _cleanUpMissingFiles,
          ),
        if (withMedia)
          ListTile(
            title: const Text('Reset Video Play Count'),
            subtitle: const Text(
              'Resets the video play count to zero for all videos.',
            ),
            trailing: const Icon(Icons.history),
            onTap: () async {
              final resetViewCount = await _confirmDialog(
                title: 'Confirm Video Play Count Reset',
                content: 'Are you sure you want to continue?',
                confirmLabel: 'Reset',
              );

              if (resetViewCount) {
                if (!mounted) return;
                _resetAllVideoPlayCount();
              }
            },
          ),
      ],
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
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 8.0,
                vertical: 0.0,
              ),
              child: !isLoaded
                  ? Center(child: CircularProgressIndicator())
                  : DropdownMenu<PlayerBackendType>(
                      initialSelection: backendType,
                      expandedInsets: EdgeInsets.zero,
                      requestFocusOnTap: false,
                      enableSearch: false,
                      inputDecorationTheme: const InputDecorationTheme(
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8.0,
                          vertical: 8.0,
                        ),
                      ),
                      dropdownMenuEntries: PlayerBackendType.values.map((e) {
                        return DropdownMenuEntry<PlayerBackendType>(
                          value: e,
                          label: e.toDisplayString(),
                        );
                      }).toList(),
                      onSelected: (selectedEnum) {
                        if (selectedEnum != null) {
                          settings.playerBackendType.value = selectedEnum;
                        }
                      },
                    ),
            ),
            if (backend != null && isLoaded)
              ListTile(title: backend.settingsWidget(context)),
            // Only the Bluetooth backends can lose a connection on their own.
            if (backend != null && isLoaded && backend.isBluetooth)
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

  /// Shows a Cancel/confirm dialog and resolves to `true` only when the user
  /// taps the confirm button.
  Future<bool> _confirmDialog({
    required String title,
    required String content,
    required String confirmLabel,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(title),
          content: Text(content),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  /// Clears out entries the library can no longer use: media whose file is
  /// gone or that has no usable funscript, funscripts whose file is gone or
  /// that nothing links, and the records left orphaned behind them. Media held
  /// back only by a script token are kept — that is a known state, not a
  /// broken entry. Purely a database cleanup; no file is deleted from disk.
  Future<void> _cleanUpMissingFiles() async {
    final cleanup = oBox.libraryCleanupService;

    // Repair first, so an entry that only needs its main script re-pointed at
    // a script it already has is fixed instead of removed.
    final repaired = cleanup.repairMainFunscriptLinks();
    final plan = cleanup.buildPlan();

    if (plan.isEmpty) {
      AlertManager.showSuccess(
        repaired > 0
            ? 'Repaired $repaired ${repaired == 1 ? 'entry' : 'entries'}. '
                  'Nothing left to remove.'
            : 'Nothing to clean up. Refresh the library first if files changed '
                  'on disk since the last scan.',
      );
      return;
    }

    final notes = [
      if (repaired > 0)
        'Repaired the main funscript of ${_itemCount(repaired)}.',
      if (plan.orphanRecordCount > 0)
        'Also clears ${_itemCount(plan.orphanRecordCount)} of orphaned data '
            '(metadata and cached hashes).',
    ];

    await showDialog<bool>(
      context: context,
      builder: (context) => DeleteMediaDialog(
        selectedMedia: plan.media.toSet(),
        selectedFunscripts: plan.funscripts.toSet(),
        databaseOnly: true,
        title:
            'Clean Up '
            '${_itemCount(plan.media.length + plan.funscripts.length)}?',
        summary: notes.isEmpty ? null : notes.join(' '),
        onConfirmed: () async => cleanup.apply(plan),
      ),
    );
  }

  String _itemCount(int count) => count == 1 ? '1 entry' : '$count entries';

  Future<void> _resetAllVideoPlayCount() async {
    final mediaSettings = context.read<MediaLibrarySettingsModel?>();
    final mediaManager = context.read<MediaManager?>();
    if (mediaManager == null || mediaSettings == null) {
      return;
    }
    oBox.mediaRepository.resetAllPlayCounts();
  }

  Future<void> _generateMissingThumbnails() async {
    final mediaManager = context.read<MediaManager?>();
    if (mediaManager == null) {
      return;
    }
    final videos = oBox.mediaService.getAll();
    final processed = signal(0);
    bool started = false;

    final generated = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return SignalBuilder(
          builder: (context) {
            // Kick generation off once, when the dialog first builds, and close
            // the dialog with the final count when it finishes.
            if (!started) {
              started = true;
              _runThumbnailGeneration(videos, () => processed.value++).then((
                total,
              ) {
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(total);
                }
              });
            }
            return AlertDialog(
              title: const Text('Generating Thumbnails'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(
                    value: videos.isEmpty ? 0 : processed.value / videos.length,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Processed ${processed.value} of ${videos.length} videos.',
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (mounted && generated != null) {
      Logger.info('Thumbnail generation complete. Generated: $generated');
    }
  }

  /// Requests a thumbnail for every video, calling [onEach] as each completes.
  /// Returns the number processed.
  Future<int> _runThumbnailGeneration(
    List<MediaFile> videos,
    VoidCallback onEach,
  ) async {
    var done = 0;
    await Future.wait(
      videos.map(
        (media) => ThumbnailGenerator()
            .addRequest(ThumbnailRequest(file: media, retryFailed: true))
            .result
            .then((_) {
              done++;
              onEach();
            }),
      ),
    );
    return done;
  }
}
