import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:syncopathy/external_player/external_player_status_button.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';

/// VideoFrameVR's state, in the app bar, from every tab.
class VideoFrameVrStatusButton extends StatelessWidget {
  const VideoFrameVrStatusButton({super.key});

  @override
  Widget build(BuildContext context) {
    // Absent in a build that has none — simple mode, or web.
    if (!getIt.isRegistered<VideoFrameVrController>()) {
      return const SizedBox.shrink();
    }
    final controller = getIt.get<VideoFrameVrController>();
    final settings = context.read<SettingsModel>();

    return ExternalPlayerStatusButton(
      playerName: videoFrameVrName,
      icon: Icons.filter_frames,
      idleIcon: Icons.filter_frames_outlined,
      session: controller.session,
      coordinator: controller.coordinator,
      enabled: settings.videoFrameVrEnabled,
      status: () => _status(controller, settings),
    );
  }

  static ExternalPlayerStatus _status(
    VideoFrameVrController controller,
    SettingsModel settings,
  ) {
    if (settings.videoFrameVrHost.value.trim().isEmpty) {
      return const ExternalPlayerStatus(
        'VideoFrameVR has no address set',
        detail: 'Enter the address VideoFrameVR shows, under Settings.',
        severity: ExternalPlayerSeverity.fault,
      );
    }

    final following = controller.externalPlaybackActive.value;
    if (!controller.remote.healthy.value) {
      // A headset that is off is no fault until something was playing on it.
      return following
          ? ExternalPlayerStatus(
              'VideoFrameVR stopped responding — the device is stopped',
              detail: controller.remote.lastError.value,
              severity: ExternalPlayerSeverity.fault,
            )
          : ExternalPlayerStatus(
              'VideoFrameVR is not connected',
              detail: controller.remote.lastError.value,
              severity: ExternalPlayerSeverity.idle,
            );
    }

    return ExternalPlayerStatus.playback(
      videoFrameVrName,
      controller.session,
      controller.coordinator,
    );
  }
}
