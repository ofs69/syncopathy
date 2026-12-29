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
///
/// The user can cut that short by picking one, with [follow] or
/// [useLocalPlayer]. The others are set aside then, and having media open no
/// longer counts for them: it takes someone starting a video there, while
/// nothing is playing here, or being picked.
class ExternalPlayerCoordinator {
  final ActivePlaybackSession _activeSession;

  /// How long an unreachable player keeps the clock. Injectable so a test does
  /// not have to sit out the real window.
  final Duration abandonAfter;

  final Map<ExternalPlayer, _Registration> _registrations = {};

  /// Players with media open, in the order they opened it. The first holds the
  /// clock.
  final List<ExternalPlayer> _claims = [];

  /// Players the user passed over for another.
  final Signal<Set<ExternalPlayer>> _setAside = signal(const {});

  ExternalPlayerCoordinator(
    this._activeSession, {
    this.abandonAfter = externalPlayerAbandonAfter,
  }) {
    _activeSession.useLocal = useLocalPlayer;
  }

  /// Whether [session] is the one the device follows.
  bool isActive(PlaybackSession session) =>
      identical(_activeSession.session.value, session);

  /// Whether the user chose another player over [session].
  bool isSetAside(PlaybackSession session) =>
      _setAside.value.any((player) => identical(player.session, session));

  /// Whether [session] has a video the device could follow right now.
  bool canFollow(PlaybackSession session) {
    final player = _playerOf(session);
    return player != null &&
        player.mayDrive.value &&
        player.reachable.value &&
        player.session.currentMedia.value != null;
  }

  /// Gives the clock to the local player, whoever has media open.
  void useLocalPlayer() {
    _passOver([..._claims]);
    _handOver();
  }

  /// Gives the clock to [session], whoever else has media open.
  void follow(PlaybackSession session) {
    if (isActive(session) || !canFollow(session)) return;
    final player = _playerOf(session)!;
    _passOver([
      for (final other in _claims)
        if (other != player) other,
    ]);
    _forgetSetAside(player);
    _setClaim(player, true);
  }

  ExternalPlayer? _playerOf(PlaybackSession session) => _registrations.keys
      .where((player) => identical(player.session, session))
      .firstOrNull;

  /// Withdraws the claims of [players], because the user chose another.
  void _passOver(List<ExternalPlayer> players) {
    if (players.isEmpty) return;
    for (final player in players) {
      // Where it is allowed to: nobody wants a second soundtrack from a
      // headset on the table. It also makes the next start there a deliberate
      // one, which is what brings the headset back.
      _pause(player.session);
      _claims.remove(player);
    }
    _setAside.value = {..._setAside.value, ...players};
  }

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
        final mayDrive = player.mayDrive.value;
        final hasMedia = player.session.currentMedia.value != null;
        untracked(() {
          // Switching a player off and on again is a fresh start for it.
          if (!mayDrive) _forgetSetAside(player);
          _setClaim(player, mayDrive && hasMedia);
        });
      }),
      effect(() {
        // Not whether it can be reached: a connection that comes back is not
        // someone pressing play.
        final playing =
            player.session.currentMedia.value != null &&
            !player.session.paused.value;
        untracked(() => _notePlaying(player, registration, playing));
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
    _forgetSetAside(player);
    _setClaim(player, false);
  }

  void _setClaim(ExternalPlayer player, bool claims) {
    if (!claims) {
      _claims.remove(player);
    } else if (!_claims.contains(player) && !_setAside.value.contains(player)) {
      _claims.add(player);
    }
    _handOver();
  }

  /// Brings a player that was set aside back once a video starts on it.
  ///
  /// Not while the local player is playing, because the user chose that one,
  /// and not later when it stops either: pausing here must never set the
  /// device moving to a video running somewhere else.
  void _notePlaying(
    ExternalPlayer player,
    _Registration registration,
    bool playing,
  ) {
    final started = playing && !registration.playing;
    registration.playing = playing;
    if (!started || !_setAside.value.contains(player)) return;
    if (!_activeSession.local.paused.value) return;
    _forgetSetAside(player);
    _setClaim(player, true);
  }

  void _forgetSetAside(ExternalPlayer player) {
    if (!_setAside.value.contains(player)) return;
    _setAside.value = {..._setAside.value}..remove(player);
  }

  /// Gives the clock to the first player in line, or back to the local one.
  void _handOver() {
    final holder = _claims.firstOrNull;
    if (holder == null) {
      _activeSession.setClockOwner(_activeSession.local);
      return;
    }
    // Stop the local player first. Handing the clock over does not silence it,
    // and a video still running here while the headset plays another is two
    // soundtracks and two claims on one device.
    _pause(_activeSession.local);
    _activeSession.setClockOwner(holder.session);
  }

  /// Pauses [session], if it is playing and will accept the command.
  void _pause(PlaybackSession session) {
    if (session.paused.value) return;
    if (!session.supports(PlaybackCapability.playPause)) return;
    try {
      session.togglePause();
    } catch (e) {
      // Never let a player's refusal block the handover: the clock has to
      // move regardless, or the player taking over drives nothing.
      Logger.warning('Could not pause ${session.sessionName}: $e');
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
        '${abandonAfter.inSeconds}s; giving up on it',
      );
      // Dropping the media withdraws the claim through the effect that watches
      // it. Nothing here stops the channel dialling, so a player that wakes up
      // is picked straight back up and can claim the clock again.
      //
      // One that was set aside has no claim to withdraw, and forgetting its
      // video would make the connection coming back look like a video starting.
      if (!_setAside.value.contains(player)) player.session.close();
      player.onAbandoned?.call();
    });
  }
}

/// What the coordinator keeps running for one player.
class _Registration {
  List<void Function()> effects = const [];
  Timer? abandonTimer;

  /// Whether the player was playing when last looked at.
  bool playing = false;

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
