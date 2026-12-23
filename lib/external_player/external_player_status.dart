import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/external_media_path.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/external_player/library/library_server.dart';

/// How much attention an external player's state deserves.
enum ExternalPlayerSeverity { idle, active, fault }

/// The one thing there is to say about an external player right now.
///
/// Each integration resolves its own from every signal that feeds it. A fault
/// always wins there, because a stroker that has silently stopped is the case
/// the user needs to see.
class ExternalPlayerStatus {
  /// Always shown next to the player's name, so it does not repeat it.
  final String label;

  /// More to say where there is room, such as the reason for a fault.
  final String? detail;
  final ExternalPlayerSeverity severity;

  const ExternalPlayerStatus(this.label, {this.detail, required this.severity});

  /// What keeps [server] from being used, or null while it is up.
  static ExternalPlayerStatus? ofServer(LibraryServer server) =>
      switch (server.state.value) {
        LibraryServerState.running => null,
        LibraryServerState.failed => ExternalPlayerStatus(
          'The server failed to start',
          detail: server.lastError.value,
          severity: ExternalPlayerSeverity.fault,
        ),
        _ => const ExternalPlayerStatus(
          'The server is starting',
          severity: ExternalPlayerSeverity.idle,
        ),
      };

  /// How to show [label], or null for the colour of ordinary text.
  Color? color(BuildContext context) => switch (severity) {
    ExternalPlayerSeverity.fault => Theme.of(context).colorScheme.error,
    ExternalPlayerSeverity.active => Theme.of(context).colorScheme.primary,
    ExternalPlayerSeverity.idle => null,
  };

  /// What a player that can be reached is doing with [session].
  ///
  /// The same for every player, so it is said here once: each can be playing,
  /// passed over or waiting for another, and an integration that worded only
  /// the cases it thought of would report the rest as "nothing is playing".
  ///
  /// [unmatchedDetail] is what to do about a video that is not in the library,
  /// where that depends on how this player gets its videos.
  factory ExternalPlayerStatus.playback(
    ExternalPlaybackSession session,
    ExternalPlayerCoordinator coordinator, {
    String? unmatchedDetail,
  }) {
    if (coordinator.isActive(session)) {
      return ExternalPlayerStatus(
        session.paused.value
            ? 'Paused'
            : session.buffering.value
            ? 'Buffering — the device is held'
            : 'Playing and driving the device',
        severity: ExternalPlayerSeverity.active,
      );
    }

    if (session.currentMedia.value != null) {
      return ExternalPlayerStatus(
        'Has a video open',
        detail: coordinator.isSetAside(session)
            ? 'Takes over by itself when a video starts there while nothing '
                  'is playing here.'
            : 'Takes over by itself when the player in charge closes its '
                  'video.',
        severity: ExternalPlayerSeverity.idle,
      );
    }

    final unmatched = externalFileName(session.loadedPath.value);
    if (unmatched != null) {
      return ExternalPlayerStatus(
        'Has a video open that matches none in this library',
        detail:
            unmatchedDetail ??
            '"$unmatched" has to be in this library under the same file name. '
                'If several videos share that name, their folders have to match '
                'too.',
        severity: ExternalPlayerSeverity.idle,
      );
    }

    return const ExternalPlayerStatus(
      'Connected. Nothing is playing yet.',
      severity: ExternalPlayerSeverity.idle,
    );
  }
}

/// An external player as the user sees it: what it is called, what it looks
/// like and how it is doing.
class ExternalPlayerEntry {
  final String name;
  final IconData icon;
  final ExternalPlaybackSession session;

  /// Whether the user has switched the feature on.
  final ReadonlySignal<bool> enabled;

  /// Read while building, so it may look at any signal.
  final ExternalPlayerStatus Function() status;

  /// A last line for whatever else the integration has to report.
  final String Function()? footer;

  const ExternalPlayerEntry({
    required this.name,
    required this.icon,
    required this.session,
    required this.enabled,
    required this.status,
    this.footer,
  });
}
