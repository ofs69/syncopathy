import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:syncopathy/external_player/external_player_status_button.dart';
import 'package:syncopathy/heresphere/heresphere_controller.dart';
import 'package:syncopathy/heresphere/heresphere_server.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/settings_model.dart';

/// HereSphere's state, in the app bar, from every tab.
///
/// The only HereSphere-specific chrome outside settings: everything about the
/// media that is playing belongs to the player tab.
class HereSphereStatusButton extends StatelessWidget {
  const HereSphereStatusButton({super.key});

  @override
  Widget build(BuildContext context) {
    // Absent in a build that has none — simple mode, or web.
    if (!getIt.isRegistered<HereSphereController>()) {
      return const SizedBox.shrink();
    }
    final controller = getIt.get<HereSphereController>();
    final settings = context.read<SettingsModel>();

    return ExternalPlayerStatusButton(
      playerName: 'HereSphere',
      session: controller.session,
      enabled: settings.hereSphereEnabled,
      status: () => _status(controller, settings),
      footer: () {
        final devices = controller.server.activeSessions.value;
        return devices == 1
            ? '1 signed-in device'
            : '$devices signed-in devices';
      },
    );
  }

  static ExternalPlayerStatus _status(
    HereSphereController controller,
    SettingsModel settings,
  ) {
    final server = controller.server;

    if (server.state.value == HereSphereServerState.failed) {
      return ExternalPlayerStatus(
        Icons.error_outline,
        'HereSphere server failed to start',
        detail: server.lastError.value,
        severity: ExternalPlayerSeverity.fault,
      );
    }
    if (server.state.value != HereSphereServerState.running) {
      return const ExternalPlayerStatus(
        Icons.vrpano_outlined,
        'HereSphere server is starting',
        severity: ExternalPlayerSeverity.idle,
      );
    }

    // Nothing is signed in until a password exists, so say that rather than
    // reporting an idle server that in fact cannot be used.
    if (!settings.hereSphereHasPassword.value) {
      return const ExternalPlayerStatus(
        Icons.lock_outline,
        'HereSphere is running but has no password set, so no headset can '
        'sign in',
        severity: ExternalPlayerSeverity.fault,
      );
    }

    if (!settings.hereSphereDeviceOwner.value.drivesDevice) {
      return const ExternalPlayerStatus(
        Icons.vrpano_outlined,
        'HereSphere is serving the library and driving the device itself',
        severity: ExternalPlayerSeverity.idle,
      );
    }

    if (!controller.externalPlaybackActive.value) {
      return const ExternalPlayerStatus(
        Icons.vrpano_outlined,
        'HereSphere is connected. Nothing is playing yet.',
        severity: ExternalPlayerSeverity.idle,
      );
    }

    // Playing, so the only remaining question is whether the clock that drives
    // the device is actually arriving.
    if (!controller.session.connected.value) {
      return ExternalPlayerStatus(
        Icons.vrpano,
        'HereSphere is playing, but the timestamp channel is not connected — '
        'the device is stopped',
        detail:
            controller.timestamps.lastError.value ??
            'Check the HereSphere address under Settings.',
        severity: ExternalPlayerSeverity.fault,
      );
    }

    return const ExternalPlayerStatus(
      Icons.vrpano,
      'HereSphere is playing and driving the device',
      severity: ExternalPlayerSeverity.active,
    );
  }
}
