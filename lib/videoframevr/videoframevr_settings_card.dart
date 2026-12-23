import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:syncopathy/external_player/external_player_settings.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';
import 'package:syncopathy/videoframevr/videoframevr_status.dart';

/// Settings and status for following VideoFrameVR.
class VideoFrameVrSettingsBody extends StatelessWidget {
  const VideoFrameVrSettingsBody({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsModel>();
    final controller = context.read<VideoFrameVrController>();

    return ExternalPlayerSettings(
      player: videoFrameVrEntry(controller, settings),
      enabled: settings.videoFrameVrEnabled,
      summary:
          'Follow a video you open in VideoFrameVR, on a Steam Frame or a '
          'Linux PC. It is matched to this library by its file name.',
      isSetUp: () => settings.videoFrameVrHost.value.trim().isNotEmpty,
      inPlayer: (context) => [
        Text(
          'In its settings, under Remote control, turn on "Let other apps '
          'control playback". The address to enter below then appears under '
          'that switch.\n'
          'Under Funscripts, turn off "Play funscripts on a device". Two '
          'applications commanding one device fight each other.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
      connection: (context) => [
        TextFormField(
          initialValue: settings.videoFrameVrHost.value,
          decoration: const InputDecoration(
            labelText: 'VideoFrameVR address',
            hintText: '192.168.1.20',
            helperText: 'Without the port.',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          autocorrect: false,
          keyboardType: TextInputType.url,
          onChanged: (value) => settings.videoFrameVrHost.value = value,
        ),
      ],
      allowControl: settings.videoFrameVrAllowRemoteControl,
      controlSummary:
          'Seek, play and pause it from here. VideoFrameVR has no playback '
          'speed to control.',
    );
  }
}
