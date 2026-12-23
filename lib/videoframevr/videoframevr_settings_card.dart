import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/external_channel_status.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';

/// Settings and status for following VideoFrameVR.
class VideoFrameVrSettingsBody extends StatelessWidget {
  const VideoFrameVrSettingsBody({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsModel>();
    final controller = context.read<VideoFrameVrController>();

    return SignalBuilder(
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            title: const Text('Follow VideoFrameVR'),
            subtitle: const Text(
              'Plays the funscript from this library in time with the video '
              'open in the headset. Videos are matched by file name.',
            ),
            value: settings.videoFrameVrEnabled.value,
            onChanged: (value) => settings.videoFrameVrEnabled.value = value,
            secondary: const Icon(Icons.vrpano_outlined),
            isThreeLine: true,
          ),
          if (settings.videoFrameVrEnabled.value)
            _connection(context, settings, controller),
        ],
      ),
    );
  }

  Widget _connection(
    BuildContext context,
    SettingsModel settings,
    VideoFrameVrController controller,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('In VideoFrameVR', style: theme.textTheme.titleSmall),
          Text(
            'In its settings, under Remote control, turn on "Let other apps '
            'control playback". The address to enter here then appears below '
            'that switch.\n'
            'Under Funscripts, turn off "Play funscripts on a device". Two '
            'applications commanding one device fight each other.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 12),
          if (settings.videoFrameVrHost.value.trim().isNotEmpty)
            ExternalChannelStatus(
              client: controller.remote,
              session: controller.session,
              following: controller.externalPlaybackActive,
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Let Syncopathy control VideoFrameVR'),
            subtitle: const Text(
              'Sends seek and play/pause back to the headset. VideoFrameVR has '
              'no playback speed to control.',
            ),
            value: settings.videoFrameVrAllowRemoteControl.value,
            onChanged: (value) =>
                settings.videoFrameVrAllowRemoteControl.value = value,
            dense: true,
          ),
        ],
      ),
    );
  }
}
