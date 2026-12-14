import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/platform_utils.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/media_library/delete_media_dialog.dart';
import 'package:syncopathy/media_library/media_manager.dart';
import 'package:syncopathy/media_library/thumbnail_generator.dart';
import 'package:syncopathy/model/media_library_settings_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';

class DataManagement extends StatefulWidget {
  const DataManagement({super.key});

  @override
  State<DataManagement> createState() => _DataManagementState();
}

class _DataManagementState extends State<DataManagement> {
  @override
  Widget build(BuildContext context) {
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
