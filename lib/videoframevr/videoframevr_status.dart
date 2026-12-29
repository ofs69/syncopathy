import 'package:material_ui/material_ui.dart';
import 'package:syncopathy/external_player/external_player_status.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';

/// VideoFrameVR, for the list of players playback can come from.
ExternalPlayerEntry videoFrameVrEntry(
  VideoFrameVrController controller,
  SettingsModel settings,
) => ExternalPlayerEntry(
  name: videoFrameVrName,
  icon: Icons.filter_frames,
  session: controller.session,
  enabled: settings.videoFrameVrEnabled,
  status: () => _status(controller),
);

ExternalPlayerStatus _status(VideoFrameVrController controller) {
  final notServing = ExternalPlayerStatus.ofServer(controller.server);
  if (notServing != null) return notServing;

  final headset = controller.server.clientAddress.value;
  if (headset == null) {
    return const ExternalPlayerStatus(
      'Waiting for a headset to open the library',
      detail:
          'Set up, under Settings, shows the address to enter in '
          'VideoFrameVR.',
      severity: ExternalPlayerSeverity.idle,
    );
  }

  if (!controller.remote.healthy.value) {
    // A headset that is off is no fault until something was playing on it.
    final following = controller.externalPlaybackActive.value;
    return ExternalPlayerStatus(
      following
          ? 'Stopped responding — the device is stopped'
          : 'Not connected',
      detail:
          'The headset at $headset opened the library, but does not say what '
          'it is playing. In VideoFrameVR, go to Settings → General and '
          'turn on "Let other apps control playback".',
      severity: following
          ? ExternalPlayerSeverity.fault
          : ExternalPlayerSeverity.idle,
    );
  }

  return ExternalPlayerStatus.playback(
    controller.session,
    controller.coordinator,
    unmatchedDetail:
        'Choose a video from the Syncopathy library in Scenes. Files opened '
        'in the file browser also work if their full path matches the library.',
  );
}
