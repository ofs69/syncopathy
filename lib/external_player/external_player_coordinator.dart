import 'dart:async';

import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/player/playback_session.dart';

/// How long a player may be unreachable before it gives the clock back.
///
/// A brief drop must not move the clock: a headset that stutters for a second
/// should stay in charge and read as paused, because bouncing ownership would
/// reload the funscript on every hiccup. A headset that is gone — taken off,
/// out of battery, off the network — is a different case entirely, and used to
/// be indistinguishable from the first: nothing ever released the clock, so the
/// local player stayed locked out until the user found the setting and toggled
/// it. This is the line between the two.
///
/// Generous, because the cost of crossing it late is nothing — the device is
/// already stopped, held by the same lost heartbeat — while crossing it early
/// would undo the debouncing that makes a drop survivable.
const Duration externalPlayerAbandonAfter = Duration(seconds: 45);

/// What an integration tells the coordinator about its player.
///
/// Everything needed to decide who holds the clock, and nothing about how the
/// player is reached or what it is.
class ExternalPlayer {
  /// The clock this player offers. It asks for ownership by having media open.
  final ExternalPlaybackSession session;

  /// Whether this player's clock may drive the device at all: its feature is
  /// on, and Syncopathy rather than the player is commanding the hardware.
  final ReadonlySignal<bool> mayDrive;

  /// Whether the player is reporting its clock right now.
  final ReadonlySignal<bool> reachable;

  /// Called once the player has been given up on, after its media is dropped.
  final void Function()? onAbandoned;

  const ExternalPlayer({
    required this.session,
    required this.mayDrive,
    required this.reachable,
    this.onAbandoned,
  });
}

/// Decides which player holds the clock.
///
/// The only place that moves it. Integrations each see one player and none can
/// tell whether another is playing, so an integration that handed the clock
/// back on its own would take it from whichever player had it by then.
///
/// First come, first served: a player holds the clock from opening media until
/// it closes it or is given up on, and the next one waiting then takes over.
/// With nobody waiting it returns to the local player.
class ExternalPlayerCoordinator {
  final ActivePlaybackSession _activeSession;

  /// How long an unreachable player keeps the clock. Injectable so a test does
  /// not have to sit out the real window.
  final Duration abandonAfter;

  final Map<ExternalPlayer, _Registration> _registrations = {};

  /// Players with media open, in the order they opened it. The first holds the
  /// clock.
  final List<ExternalPlayer> _claims = [];

  ExternalPlayerCoordinator(
    this._activeSession, {
    this.abandonAfter = externalPlayerAbandonAfter,
  });

  /// Whether [session] is the one the device follows.
  bool isActive(PlaybackSession session) =>
      identical(_activeSession.session.value, session);

  /// Starts considering [player] for the clock.
  void register(ExternalPlayer player) {
    if (_registrations.containsKey(player)) return;
    final registration = _registrations[player] = _Registration();
    registration.effects = [
      effect(() {
        // Deliberately keyed on resolved media rather than on reachability: a
        // heartbeat that drops mid-playback should leave the player in charge
        // and reading as paused, not bounce ownership back and forth and
        // reload the funscript each time.
        final claims =
            player.mayDrive.value && player.session.currentMedia.value != null;
        untracked(() => _setClaim(player, claims));
      }),
      effect(() {
        // Holding the clock for a player nothing can reach. Fine for a moment,
        // wrong forever — see [externalPlayerAbandonAfter].
        final stalled =
            player.mayDrive.value &&
            player.session.currentMedia.value != null &&
            !player.reachable.value;
        untracked(() => _armAbandonTimer(player, registration, stalled));
      }),
    ];
  }

  /// Stops considering [player], giving the clock up first if it holds it.
  ///
  /// Must come before the player's session is disposed, so nothing downstream
  /// is left pointing at a dead one.
  void unregister(ExternalPlayer player) {
    final registration = _registrations.remove(player);
    if (registration == null) return;
    registration.dispose();
    _setClaim(player, false);
  }

  void _setClaim(ExternalPlayer player, bool claims) {
    if (!claims) {
      _claims.remove(player);
    } else if (!_claims.contains(player)) {
      _claims.add(player);
    }

    final holder = _claims.firstOrNull;
    if (holder == null) {
      _activeSession.takeOver(_activeSession.local);
      return;
    }
    // Stop the local player first. Handing the clock over does not silence it,
    // and a video still running here while the headset plays another is two
    // soundtracks and two claims on one device.
    _pauseLocalPlayer();
    _activeSession.takeOver(holder.session);
  }

  /// Pauses local playback, if it is playing and will accept the command.
  void _pauseLocalPlayer() {
    final local = _activeSession.local;
    if (local.paused.value) return;
    if (!local.supports(PlaybackCapability.playPause)) return;
    try {
      local.togglePause();
    } catch (e) {
      // Never let a local player's refusal block the handover: the clock has
      // to move regardless, or the external player drives nothing.
      Logger.warning('Could not pause the local player on handover: $e');
    }
  }

  /// Starts or stops the countdown to giving up on [player].
  ///
  /// Armed once, not restarted: the window measures how long the player has
  /// been unreachable, and re-arming it on every unhealthy tick would measure
  /// nothing.
  void _armAbandonTimer(
    ExternalPlayer player,
    _Registration registration,
    bool stalled,
  ) {
    if (!stalled) {
      registration.cancelAbandonTimer();
      return;
    }
    registration.abandonTimer ??= Timer(abandonAfter, () {
      registration.abandonTimer = null;
      Logger.info(
        '${player.session.sessionName} has been unreachable for '
        '${abandonAfter.inSeconds}s; giving the clock back',
      );
      // Dropping the media withdraws the claim through the effect that watches
      // it. Nothing here stops the channel dialling, so a player that wakes up
      // is picked straight back up and can claim the clock again.
      player.session.close();
      player.onAbandoned?.call();
    });
  }
}

/// What the coordinator keeps running for one player.
class _Registration {
  List<void Function()> effects = const [];
  Timer? abandonTimer;

  void cancelAbandonTimer() {
    abandonTimer?.cancel();
    abandonTimer = null;
  }

  void dispose() {
    for (final stop in effects) {
      stop();
    }
    cancelAbandonTimer();
  }
}
