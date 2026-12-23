import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/external_media_path.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/player/playback_session.dart';

/// How much attention an external player's state deserves.
enum ExternalPlayerSeverity { idle, active, fault }

/// The one thing a player's button is saying right now.
///
/// Each integration resolves its own from every signal that feeds it. A fault
/// always wins there, because a stroker that has silently stopped is the case
/// the user needs to see.
class ExternalPlayerStatus {
  final String tooltip;

  /// More to say once the button is opened, such as the reason for a fault.
  final String? detail;
  final ExternalPlayerSeverity severity;

  const ExternalPlayerStatus(
    this.tooltip, {
    this.detail,
    required this.severity,
  });

  /// What a player that can be reached is doing with [session].
  ///
  /// The same for every player, so it is said here once: each can be playing,
  /// passed over or waiting for another, and an integration that worded only
  /// the cases it thought of would report the rest as "nothing is playing".
  factory ExternalPlayerStatus.playback(
    String playerName,
    ExternalPlaybackSession session,
    ExternalPlayerCoordinator coordinator,
  ) {
    if (coordinator.isActive(session)) {
      final doing = session.paused.value
          ? 'is paused'
          : session.buffering.value
          ? 'is buffering — the device is held'
          : 'is playing and driving the device';
      return ExternalPlayerStatus(
        '$playerName $doing',
        severity: ExternalPlayerSeverity.active,
      );
    }

    if (session.currentMedia.value != null) {
      return coordinator.isSetAside(session)
          ? ExternalPlayerStatus(
              '$playerName has a video open, but you chose this PC instead',
              detail:
                  'It takes over again when a video starts there while '
                  'nothing is playing here.',
              severity: ExternalPlayerSeverity.idle,
            )
          : ExternalPlayerStatus(
              '$playerName has a video open, but another player is in charge '
              'until it closes its own',
              severity: ExternalPlayerSeverity.idle,
            );
    }

    final unmatched = externalFileName(session.loadedPath.value);
    if (unmatched != null) {
      return ExternalPlayerStatus(
        '$playerName has a video open that matches none in this library',
        detail:
            '"$unmatched" has to be in this library under the same file name. '
            'If several videos share that name, their folders have to match '
            'too.',
        severity: ExternalPlayerSeverity.idle,
      );
    }

    return ExternalPlayerStatus(
      '$playerName is connected. Nothing is playing yet.',
      severity: ExternalPlayerSeverity.idle,
    );
  }
}

/// One external player's state, in the app bar, from every tab.
///
/// The player tab carries the playback state, so with the media library or
/// settings open there would be nothing at all to say a headset had taken over
/// — which reads as the feature not working. This is deliberately always
/// visible while the feature is on, including when nothing is playing: "up and
/// idle" and "never started" look identical otherwise.
class ExternalPlayerStatusButton extends StatelessWidget {
  final String playerName;

  /// The player's own icon, so that two of these can be told apart whatever
  /// they are reporting. [idleIcon] is its outlined form.
  final IconData icon;
  final IconData idleIcon;

  final ExternalPlaybackSession session;
  final ExternalPlayerCoordinator coordinator;

  /// Whether the user has switched the feature on.
  final ReadonlySignal<bool> enabled;

  /// Read while building, so it may look at any signal.
  final ExternalPlayerStatus Function() status;

  /// A last line for whatever else the integration has to report.
  final String Function()? footer;

  const ExternalPlayerStatusButton({
    super.key,
    required this.playerName,
    required this.icon,
    required this.idleIcon,
    required this.session,
    required this.coordinator,
    required this.enabled,
    required this.status,
    this.footer,
  });

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      if (!enabled.value) return const SizedBox.shrink();
      final status = this.status();

      // The gap to the next action is carried here rather than by the app
      // bar, because everything above returns an empty box: a SizedBox in
      // the actions list would leave a stray gap whenever this is hidden.
      return Padding(
        padding: const EdgeInsets.only(right: 4.0),
        child: MenuAnchor(
          menuChildren: [_detail(context, status), ?_choice()],
          builder: (context, menu, _) => IconButton(
            icon: _icon(context, status.severity),
            tooltip: status.tooltip,
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          ),
        ),
      );
    },
  );

  Widget _icon(BuildContext context, ExternalPlayerSeverity severity) => Badge(
    label: const Text('!'),
    isLabelVisible: severity == ExternalPlayerSeverity.fault,
    child: Icon(
      severity == ExternalPlayerSeverity.idle ? idleIcon : icon,
      color: _color(context, severity),
    ),
  );

  /// The way to change who is in charge, when this player is part of that.
  Widget? _choice() {
    if (coordinator.isActive(session)) {
      return MenuItemButton(
        leadingIcon: const Icon(Icons.computer),
        onPressed: coordinator.useLocalPlayer,
        child: const Text(ActivePlaybackSession.useLocalLabel),
      );
    }
    if (coordinator.isSetAside(session) && session.currentMedia.value != null) {
      return MenuItemButton(
        leadingIcon: Icon(icon),
        onPressed: () => coordinator.follow(session),
        child: Text('Follow $playerName'),
      );
    }
    return null;
  }

  Widget _detail(BuildContext context, ExternalPlayerStatus status) {
    final theme = Theme.of(context);
    final media = session.currentMedia.value;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(playerName, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(status.tooltip, style: theme.textTheme.bodyMedium),
            if (media != null) ...[
              const SizedBox(height: 12),
              Text(
                media.name,
                style: theme.textTheme.bodyMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                _position(session.smoothPosition.value, session.duration.value),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (status.detail != null) ...[
              const SizedBox(height: 12),
              Text(
                status.detail!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: status.severity == ExternalPlayerSeverity.fault
                      ? theme.colorScheme.error
                      : null,
                ),
              ),
            ],
            if (footer != null) ...[
              const SizedBox(height: 12),
              Text(footer!(), style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  static Color? _color(BuildContext context, ExternalPlayerSeverity severity) =>
      switch (severity) {
        ExternalPlayerSeverity.fault => Theme.of(context).colorScheme.error,
        ExternalPlayerSeverity.active => Theme.of(context).colorScheme.primary,
        ExternalPlayerSeverity.idle => null,
      };

  static String _position(double position, double? duration) {
    final elapsed = _clock(position);
    return duration == null || duration <= 0
        ? elapsed
        : '$elapsed / ${_clock(duration)}';
  }

  static String _clock(double seconds) {
    final total = seconds.isFinite && seconds > 0 ? seconds.round() : 0;
    final minutes = (total ~/ 60).toString().padLeft(2, '0');
    final rest = (total % 60).toString().padLeft(2, '0');
    final hours = total ~/ 3600;
    return hours > 0
        ? '$hours:${(total ~/ 60 % 60).toString().padLeft(2, '0')}:$rest'
        : '$minutes:$rest';
  }
}
