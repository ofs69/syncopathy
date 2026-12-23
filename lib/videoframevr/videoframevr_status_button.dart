import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:syncopathy/external_player/external_media_path.dart';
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
      session: controller.session,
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
        Icons.error_outline,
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
              Icons.vrpano,
              'VideoFrameVR stopped responding — the device is stopped',
              detail: controller.remote.lastError.value,
              severity: ExternalPlayerSeverity.fault,
            )
          : ExternalPlayerStatus(
              Icons.vrpano_outlined,
              'VideoFrameVR is not connected',
              detail: controller.remote.lastError.value,
              severity: ExternalPlayerSeverity.idle,
            );
    }

    if (following) {
      return const ExternalPlayerStatus(
        Icons.vrpano,
        'VideoFrameVR is playing and driving the device',
        severity: ExternalPlayerSeverity.active,
      );
    }

    if (controller.session.currentMedia.value != null) {
      return const ExternalPlayerStatus(
        Icons.vrpano_outlined,
        'VideoFrameVR has a video open, but another player is in charge '
        'until it closes its own',
        severity: ExternalPlayerSeverity.idle,
      );
    }

    final unmatched = externalFileName(controller.session.loadedPath.value);
    if (unmatched != null) {
      return ExternalPlayerStatus(
        Icons.vrpano_outlined,
        'VideoFrameVR is playing a video that matches none in this library',
        detail:
            '"$unmatched" has to be in this library under the same file name. '
            'If several videos share that name, their folders have to match '
            'too.',
        severity: ExternalPlayerSeverity.idle,
      );
    }

    return const ExternalPlayerStatus(
      Icons.vrpano_outlined,
      'VideoFrameVR is connected. Nothing is playing yet.',
      severity: ExternalPlayerSeverity.idle,
    );
  }
}
