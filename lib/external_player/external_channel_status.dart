import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/deovr_remote_client.dart';
import 'package:syncopathy/external_player/external_media_path.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';

/// Whether a player's clock is arriving, for its settings card.
class ExternalChannelStatus extends StatelessWidget {
  final DeoVrRemoteClient client;
  final ExternalPlaybackSession session;
  final ExternalPlayerCoordinator coordinator;

  const ExternalChannelStatus({
    super.key,
    required this.client,
    required this.session,
    required this.coordinator,
  });

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final theme = Theme.of(context);
      final name = client.playerName;

      final (icon, color, label) = switch ((
        client.healthy.value,
        client.socketConnected.value,
      )) {
        (true, _) => (
          Icons.check_circle,
          theme.colorScheme.primary,
          _connectedLabel(name),
        ),
        // A socket that is open but silent is no better than a closed one:
        // nothing is correcting the clock either way.
        (false, true) => (
          Icons.pause_circle_outline,
          theme.colorScheme.error,
          'Connected, but $name has stopped reporting. The device is held '
              'until it resumes.',
        ),
        (false, false) => (
          Icons.error_outline,
          theme.colorScheme.error,
          client.lastError.value ?? 'Not connected. The device stays stopped.',
        ),
      };

      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
            ),
          ],
        ),
      );
    },
  );

  String _connectedLabel(String name) {
    if (coordinator.isActive(session)) return "Following $name's clock.";
    if (session.currentMedia.value != null) {
      if (coordinator.isSetAside(session)) {
        return 'Connected, but you chose this PC instead. $name takes over '
            'again when a video starts there while nothing is playing here.';
      }
      return 'Connected. Another player is in charge until it closes its '
          'video.';
    }
    final unmatched = externalFileName(session.loadedPath.value);
    return unmatched == null
        ? 'Connected. Waiting for $name to open a video.'
        : 'Connected, but "$unmatched" matches no single video in this '
              'library.';
  }
}
