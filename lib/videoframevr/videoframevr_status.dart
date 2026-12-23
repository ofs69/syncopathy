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
  status: () => _status(controller, settings),
);

ExternalPlayerStatus _status(
  VideoFrameVrController controller,
  SettingsModel settings,
) {
  if (settings.videoFrameVrHost.value.trim().isEmpty) {
    return const ExternalPlayerStatus(
      'No address set',
      detail: 'Enter the address VideoFrameVR shows, under Settings.',
      severity: ExternalPlayerSeverity.fault,
    );
  }

  if (!controller.remote.healthy.value) {
    // A headset that is off is no fault until something was playing on it.
    final following = controller.externalPlaybackActive.value;
    return ExternalPlayerStatus(
      following
          ? 'Stopped responding — the device is stopped'
          : 'Not connected',
      detail: controller.remote.lastError.value,
      severity: following
          ? ExternalPlayerSeverity.fault
          : ExternalPlayerSeverity.idle,
    );
  }

  return ExternalPlayerStatus.playback(
    controller.session,
    controller.coordinator,
  );
}
