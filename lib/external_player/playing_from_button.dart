import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/external_player/external_player_status.dart';
import 'package:syncopathy/player/playback_session.dart';

/// Says which player the device follows, and lets the user pick another.
///
/// In the app bar, so from every tab: the player tab carries the playback
/// state, and with the library or the settings open there would be nothing at
/// all to say a headset had taken over. One button for all of them, because
/// which of them is in charge is a single question however many there are.
///
/// Shown while any external player is switched on, even with nothing playing:
/// "up and idle" and "never started" look identical otherwise.
class PlayingFromButton extends StatelessWidget {
  static const _maxTextWidth = 280.0;

  final ActivePlaybackSession activeSession;
  final ExternalPlayerCoordinator coordinator;
  final List<ExternalPlayerEntry> players;

  const PlayingFromButton({
    super.key,
    required this.activeSession,
    required this.coordinator,
    required this.players,
  });

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final shown = [
        for (final player in players)
          if (player.enabled.value) (player, player.status()),
      ];
      if (shown.isEmpty) return const SizedBox.shrink();

      // Null while the local player is in charge.
      final current = shown
          .where((entry) => coordinator.isActive(entry.$1.session))
          .firstOrNull;

      // The gap to the next action is carried here rather than by the app
      // bar: a SizedBox in the actions list would leave a stray gap whenever
      // this is hidden.
      return Padding(
        padding: const EdgeInsets.only(right: 4.0),
        child: MenuAnchor(
          menuChildren: [
            _heading(context),
            _localRow(context),
            for (final (player, status) in shown)
              _playerRow(context, player, status),
          ],
          builder: (context, menu, _) => IconButton(
            // A player that needs attention is worth a mark even while
            // another one is in charge and doing fine.
            icon: Badge(
              label: const Text('!'),
              isLabelVisible: shown.any((entry) => _isFault(entry.$2)),
              child: Icon(
                current?.$1.icon ?? Icons.computer,
                color: current == null ? null : _color(context, current.$2),
              ),
            ),
            tooltip: [
              'Playing from ${current?.$1.name ?? 'this PC'}',
              for (final (player, status) in shown)
                '${player.name}: ${status.label}',
            ].join('\n'),
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          ),
        ),
      );
    },
  );

  Widget _heading(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: Text('Playing from', style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _localRow(BuildContext context) {
    final local = activeSession.local;
    return _row(
      context,
      session: local,
      icon: Icons.computer,
      name: 'This PC',
      onPicked: coordinator.useLocalPlayer,
      lines: [
        Text(
          local.currentMedia.value?.name ?? 'No video open',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _playerRow(
    BuildContext context,
    ExternalPlayerEntry player,
    ExternalPlayerStatus status,
  ) {
    final session = player.session;
    final media = session.currentMedia.value;
    final color = _color(context, status);
    return _row(
      context,
      session: session,
      icon: player.icon,
      name: player.name,
      // One without a video has nothing to follow, so it is listed for what
      // it reports and cannot be picked.
      onPicked: coordinator.isActive(session) || coordinator.canFollow(session)
          ? () => coordinator.follow(session)
          : null,
      lines: [
        Text(status.label, style: TextStyle(color: color)),
        if (media != null) ...[
          Text(media.name, maxLines: 2, overflow: TextOverflow.ellipsis),
          // On its own, because it changes with every frame.
          SignalBuilder(
            builder: (context) => Text(
              _position(session.smoothPosition.value, session.duration.value),
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
        if (status.detail case final detail?)
          Text(
            detail,
            style: _isFault(status) ? TextStyle(color: color) : null,
          ),
        if (player.footer case final footer?) Text(footer()),
      ],
    );
  }

  Widget _row(
    BuildContext context, {
    required PlaybackSession session,
    required IconData icon,
    required String name,
    required VoidCallback? onPicked,
    required List<Widget> lines,
  }) {
    final theme = Theme.of(context);
    return RadioMenuButton<PlaybackSession>(
      value: session,
      groupValue: activeSession.session.value,
      onChanged: onPicked == null ? null : (_) => onPicked(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.onSurface),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxTextWidth),
              // Colours of its own: a player that cannot be picked still has
              // something to say, and the greyed text of a disabled row would
              // make its fault the hardest thing here to read.
              child: DefaultTextStyle(
                style: theme.textTheme.bodySmall!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    ...lines,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static bool _isFault(ExternalPlayerStatus status) =>
      status.severity == ExternalPlayerSeverity.fault;

  static Color? _color(BuildContext context, ExternalPlayerStatus status) =>
      switch (status.severity) {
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
