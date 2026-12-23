import 'package:material_ui/material_ui.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_player_settings.dart';
import 'package:syncopathy/external_player/external_player_status.dart';
import 'package:syncopathy/external_player/library/library_settings.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';
import 'package:syncopathy/videoframevr/videoframevr_status.dart';

/// What there is to set up for VideoFrameVR.
class VideoFrameVrSetup extends ExternalPlayerSetup {
  final VideoFrameVrController controller;
  final SettingsModel settings;

  const VideoFrameVrSetup(this.controller, this.settings);

  @override
  ExternalPlayerEntry get player => videoFrameVrEntry(controller, settings);

  @override
  String get summary =>
      'Browse and play this library in VideoFrameVR, on a Steam Frame or a '
      'Linux PC, shared over your local network.';

  /// The address is made when VideoFrameVR is first chosen, and there is
  /// nothing else to enter here.
  @override
  bool get isSetUp => settings.videoFrameVrAccessCode.value.isNotEmpty;

  @override
  List<Widget> inPlayer(BuildContext context) => [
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
        onPressed: () => _confirmNewAddress(context),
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
      style: Theme.of(context).textTheme.bodySmall,
    ),
    const SizedBox(height: 12),
    const LibraryWarning(
      'Experimental. Anyone who has this address can browse and stream your '
      'library, and the connection is not encrypted. Keep the address to '
      'yourself, on a network you trust. Your firewall will ask to allow the '
      'connection.',
    ),
  ];

  @override
  List<Widget> connection(BuildContext context) => [
    Text(switch (controller.server.clientAddress.value) {
      null =>
        'Found automatically: it uses the address of whichever headset opens '
            'the library. None has yet.',
      final headset => 'Using $headset, the headset that opened the library.',
    }, style: Theme.of(context).textTheme.bodySmall),
  ];

  @override
  Signal<bool> get allowControl => settings.videoFrameVrAllowRemoteControl;

  @override
  String get controlSummary =>
      'Seek, play and pause it from here. VideoFrameVR has no playback speed '
      'to control.';

  @override
  List<Widget> extras(BuildContext context) => librarySharing(
    context,
    decorateThumbnails: settings.videoFrameVrDecorateThumbnails,
    bindAddress: settings.videoFrameVrBindAddress,
    port: settings.videoFrameVrPort,
  );

  Future<void> _confirmNewAddress(BuildContext context) async {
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
