import 'package:material_ui/material_ui.dart';
import 'package:syncopathy/external_player/external_player_status.dart';
import 'package:syncopathy/heresphere/heresphere_controller.dart';
import 'package:syncopathy/heresphere/heresphere_server.dart';
import 'package:syncopathy/model/settings_model.dart';

/// HereSphere, for the list of players playback can come from.
///
/// The only HereSphere-specific chrome outside settings: everything about the
/// media that is playing belongs to the player tab.
ExternalPlayerEntry hereSphereEntry(
  HereSphereController controller,
  SettingsModel settings,
) => ExternalPlayerEntry(
  name: 'HereSphere',
  icon: Icons.vrpano,
  session: controller.session,
  enabled: settings.hereSphereEnabled,
  status: () => _status(controller, settings),
  footer: () {
    final devices = controller.server.activeSessions.value;
    return devices == 1 ? '1 signed-in device' : '$devices signed-in devices';
  },
);

ExternalPlayerStatus _status(
  HereSphereController controller,
  SettingsModel settings,
) {
  final server = controller.server;

  if (server.state.value == HereSphereServerState.failed) {
    return ExternalPlayerStatus(
      'The server failed to start',
      detail: server.lastError.value,
      severity: ExternalPlayerSeverity.fault,
    );
  }
  if (server.state.value != HereSphereServerState.running) {
    return const ExternalPlayerStatus(
      'The server is starting',
      severity: ExternalPlayerSeverity.idle,
    );
  }

  // Nothing is signed in until a password exists, so say that rather than
  // reporting an idle server that in fact cannot be used.
  if (!settings.hereSphereHasPassword.value) {
    return const ExternalPlayerStatus(
      'No password set, so no headset can sign in',
      detail: 'Set one under Settings.',
      severity: ExternalPlayerSeverity.fault,
    );
  }

  if (!settings.hereSphereDeviceOwner.value.drivesDevice) {
    return const ExternalPlayerStatus(
      'Serving the library and driving the device itself',
      severity: ExternalPlayerSeverity.idle,
    );
  }

  // Its clock arrives on a channel of its own, so a headset can be signed in,
  // and even have a video open, with nothing to keep the device in time.
  final session = controller.session;
  if (!session.channelHealthy.value) {
    if (session.currentMedia.value == null) {
      return controller.timestampHost.value.isEmpty
          ? const ExternalPlayerStatus(
              'Waiting for a headset to sign in',
              severity: ExternalPlayerSeverity.idle,
            )
          : ExternalPlayerStatus(
              'Not connected',
              detail: controller.timestamps.lastError.value,
              severity: ExternalPlayerSeverity.idle,
            );
    }
    final following = controller.externalPlaybackActive.value;
    return ExternalPlayerStatus(
      following
          ? 'Has a video open, but its position is not arriving — the device is '
                'stopped'
          : 'Has a video open, but its position is not arriving',
      detail:
          controller.timestamps.lastError.value ??
          'Check the HereSphere address under Settings.',
      severity: following
          ? ExternalPlayerSeverity.fault
          : ExternalPlayerSeverity.idle,
    );
  }

  return ExternalPlayerStatus.playback(session, controller.coordinator);
}
