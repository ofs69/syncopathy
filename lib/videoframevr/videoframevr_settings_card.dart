import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:syncopathy/external_player/external_player_settings.dart';
import 'package:syncopathy/external_player/library/library_settings.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';
import 'package:syncopathy/videoframevr/videoframevr_status.dart';

/// Settings and status for streaming to VideoFrameVR.
class VideoFrameVrSettingsBody extends StatelessWidget {
  const VideoFrameVrSettingsBody({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsModel>();
    final controller = context.read<VideoFrameVrController>();
    final small = Theme.of(context).textTheme.bodySmall;

    return ExternalPlayerSettings(
      player: videoFrameVrEntry(controller, settings),
      enabled: settings.videoFrameVrEnabled,
      summary:
          'Browse and play this library in VideoFrameVR, on a Steam Frame or a '
          'Linux PC, shared over your local network.',
      // The first time it is switched on there is no address yet, so the setup
      // opens; from then on there is one, and nothing else to enter here.
      isSetUp: () => settings.videoFrameVrAccessCode.value.isNotEmpty,
      inPlayer: (context) => [
        LibraryAddresses(
          bindAddress: settings.videoFrameVrBindAddress,
          urlFor: controller.urlFor,
          instruction:
              'In its settings, under Media servers, add a media server of the '
              'kind XBVR and enter',
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => _confirmNewAddress(context, controller),
            child: const Text('Make a new address'),
          ),
        ),
        Text(
          'Its list starts with VR videos only. Set Format to All to see the '
          'rest.\n\n'
          'Under Remote control, turn on "Let other apps control playback", so '
          'that Syncopathy knows what is playing.\n\n'
          'Under Funscripts, turn off "Play funscripts on a device". Two '
          'applications commanding one device fight each other.',
          style: small,
        ),
        const SizedBox(height: 12),
        const LibraryWarning(
          'Experimental. Anyone who has this address can browse and stream '
          'your library, and the connection is not encrypted. Keep the address '
          'to yourself, on a network you trust. Your firewall will ask to '
          'allow the connection.',
        ),
      ],
      connection: (context) => [
        Text(switch (controller.server.clientAddress.value) {
          null =>
            'Found automatically: it uses the address of whichever headset '
                'opens the library. None has yet.',
          final headset =>
            'Using $headset, the headset that opened the library.',
        }, style: small),
      ],
      allowControl: settings.videoFrameVrAllowRemoteControl,
      controlSummary:
          'Seek, play and pause it from here. VideoFrameVR has no playback '
          'speed to control.',
      extras: (context) => librarySharing(
        context,
        decorateThumbnails: settings.videoFrameVrDecorateThumbnails,
        bindAddress: settings.videoFrameVrBindAddress,
        port: settings.videoFrameVrPort,
      ),
    );
  }

  Future<void> _confirmNewAddress(
    BuildContext context,
    VideoFrameVrController controller,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Make a new address?'),
        content: const Text(
          'The current one stops working at once, also for a video that is '
          'playing from it. Every headset then needs the new one.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Make a new address'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) controller.renewAddress();
  }
}
