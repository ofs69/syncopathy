import 'dart:async';
import 'dart:math';

import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/deovr_remote_client.dart';
import 'package:syncopathy/external_player/deovr_remote_protocol.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/heresphere/heresphere_auth.dart';
import 'package:syncopathy/heresphere/heresphere_library.dart';
import 'package:syncopathy/heresphere/heresphere_server.dart';
import 'package:syncopathy/heresphere/heresphere_session_events.dart';
import 'package:syncopathy/heresphere/password_words.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';

/// Words in a generated password.
///
/// Three, joined by hyphens — `river-gold-lamp` rather than a run of random
/// characters. The password is typed once, on a headset keyboard, from a string
/// read off a monitor across the room, and that is the operation the generator
/// should be good at. Random characters optimise the wrong thing: they buy
/// entropy nobody needs here and pay for it in transcription errors.
///
/// The security this gives up is affordable because it was never the binding
/// constraint. The server answers at most five wrong guesses per address per
/// minute, so a space of tens of millions is already past any timescale a
/// local network matters over; the lockout, not the password, is what makes
/// guessing pointless.
const int _passwordWordCount = 3;

/// How long to wait before rebinding a server that failed to start, doubling
/// up to [_maxServerRetryDelay].
///
/// A bind fails for reasons that pass: the address belongs to an interface
/// that is still coming up after a sleep, or the previous socket has not yet
/// been released. Leaving the feature dead until the user edits a setting made
/// a momentary condition permanent.
const Duration _initialServerRetryDelay = Duration(seconds: 2);
const Duration _maxServerRetryDelay = Duration(seconds: 30);

/// What to call the player in the log and wherever the user is told who is
/// playing.
const String _playerName = 'HereSphere';

/// What the server was last asked to bind, so a retry can repeat it.
typedef _ServerConfig = ({String address, int port, HereSphereAuth? auth});

/// Owns everything the HereSphere feature runs, driven from settings.
///
/// Two things hang together here and are easier to reason about in one place
/// than spread across two: the media server's lifecycle, and the timestamp
/// channel that carries HereSphere's clock. Whether that clock is the one the
/// device follows is [ExternalPlayerCoordinator]'s decision. All of it is inert
/// until the user enables the feature.
class HereSphereController with EffectDispose {
  final SettingsModel _settings;

  /// Decides whether HereSphere's clock is the one the device follows.
  final ExternalPlayerCoordinator _coordinator;

  final HereSphereServer server;
  final DeoVrRemoteClient timestamps = DeoVrRemoteClient(
    playerName: _playerName,
  );
  final ExternalPlaybackSession session;

  StreamSubscription<void>? _eventSubscription;
  StreamSubscription<DeoVrFrame>? _frameSubscription;
  StreamSubscription<void>? _activitySubscription;

  /// HereSphere as the coordinator sees it.
  late final ExternalPlayer _player = ExternalPlayer(
    session: session,
    mayDrive: computed(
      () =>
          _settings.hereSphereEnabled.value &&
          _settings.hereSphereDeviceOwner.value.drivesDevice,
    ),
    reachable: timestamps.healthy,
    // Releasing the claim lets the same headset drive again the moment it
    // returns, on whatever address it returns with.
    onAbandoned: server.releaseDriver,
  );

  /// What the server should be bound to, or null while it should be down.
  _ServerConfig? _serverConfig;
  Timer? _serverRetry;
  Duration _serverRetryDelay = _initialServerRetryDelay;

  /// Serialises restarts. Settings arrive in bursts — a port edit is several
  /// keystrokes — and two overlapping `start` calls would race over the socket.
  Future<void> _pending = Future.value();

  HereSphereController(
    this._settings,
    HereSphereLibrary library, {
    required ExternalPlayerCoordinator coordinator,
    required MediaFile? Function(String? id, String? resource) resolveMedia,
  }) : _coordinator = coordinator,
       server = HereSphereServer(library),
       session = ExternalPlaybackSession(
         sessionName: _playerName,
         resolve: resolveMedia,
       ) {
    _eventSubscription = server.events.listen((event) {
      // Events keep flowing while HereSphere owns the device; they just have no
      // clock to feed, since Syncopathy is not driving anything then.
      if (!_settings.hereSphereDeviceOwner.value.drivesDevice) return;
      session.applyEvent(event);
    });

    _activitySubscription = server.clientActivity.listen((_) {
      // The player just talked to the media server, so it is awake whatever
      // the timestamp channel's backoff currently believes.
      timestamps.retryNow();
    });

    _frameSubscription = timestamps.frames.listen((frame) {
      switch (frame) {
        case DeoVrStateFrame(:final snapshot):
          session.applySnapshot(snapshot);
        case DeoVrResetFrame():
          // The player has nothing open. Drop the media rather than keep
          // driving from a clock that no longer describes anything.
          session.applyReset();
      }
    });

    effectAdd([
      effect(() {
        _applyServer(
          enabled: _settings.hereSphereEnabled.value,
          port: _settings.hereSpherePort.value,
          address: _settings.hereSphereBindAddress.value,
          username: _settings.hereSphereUsername.value,
          passwordHash: _settings.hereSpherePasswordHash.value,
        );
      }),
      effect(() {
        // Read on the server so a mode change is reflected by the next metadata
        // request, without a restart.
        server.deviceOwner.value = _settings.hereSphereDeviceOwner.value;
      }),
      effect(() {
        _applyTimestampChannel(
          enabled:
              _settings.hereSphereEnabled.value &&
              _settings.hereSphereDeviceOwner.value.drivesDevice,
          host: timestampHost.value,
          port: _settings.hereSphereTimestampPort.value,
        );
      }),
      effect(() {
        // The fail-safe: no live channel means no trusted clock, which
        // `TimesourceModel` turns into a pause rather than letting the device
        // run on extrapolation nothing is correcting.
        session.setChannelHealthy(timestamps.healthy.value);
      }),
      effect(() {
        final allowed =
            _settings.hereSphereAllowRemoteControl.value &&
            _settings.hereSphereDeviceOwner.value.drivesDevice;
        timestamps.allowCommands.value = allowed;
        session.attachCommands(allowed ? _CommandSink(timestamps) : null);
      }),
      effect(() {
        final state = server.state.value;
        untracked(() => _onServerState(state));
      }),
    ]);
    _coordinator.register(_player);
  }

  /// Where the timestamp channel connects.
  ///
  /// The channel runs opposite to everything else: HereSphere listens and
  /// Syncopathy dials out. Asking the user for that address was the wrong
  /// answer to an easy question — the player is already connected to the media
  /// server, so its address is known. Auto-detection follows it; the typed
  /// host is a fallback for the case where what connects is not what plays.
  ///
  /// Empty means there is nowhere to connect yet, which stops the channel
  /// rather than leaving it retrying an address that no player is behind.
  late final ReadonlySignal<String> timestampHost = computed(() {
    if (!_settings.hereSphereTimestampAutoDetect.value) {
      return _settings.hereSphereTimestampHost.value.trim();
    }
    return server.clientAddress.value ?? '';
  });

  /// Whether HereSphere currently owns the clock the device follows.
  ///
  /// The player page reads this to say so, and to stop offering local controls
  /// that would do nothing.
  late final ReadonlySignal<bool> externalPlaybackActive = computed(
    () => _coordinator.isActive(session),
  );

  /// The URL to type into HereSphere, given the address it will reach us on.
  ///
  /// Just the host and port: there is no secret in it any more, because the
  /// secret is the password the player is prompted for. Every URL that does
  /// carry a session token is handed out by the server after that login, never
  /// typed by a person.
  String urlFor(String host) => Uri(
    scheme: 'http',
    host: host,
    port: server.port ?? _settings.hereSpherePort.value,
  ).toString();

  /// Sets the password every client must present.
  ///
  /// Hashing is slow by design, so this is asynchronous. Storing the hash
  /// re-runs the settings effect, which signs every device out — a password
  /// change that left existing sessions alive would not be a password change.
  Future<void> setPassword(String password) async {
    final hash = await hashHereSpherePassword(password);
    _settings.hereSpherePasswordHash.value = hash.encode();
  }

  /// Signs every device out without changing the password.
  void signOutAllDevices() => server.revokeSessions();

  /// Keeps the server bound, retrying a failed bind for as long as one is
  /// wanted.
  void _onServerState(HereSphereServerState state) {
    if (state == HereSphereServerState.running) {
      // A bind that worked earns the next failure a fresh, short first retry.
      _serverRetryDelay = _initialServerRetryDelay;
      return;
    }
    // Only a failure is worth acting on. `starting` in particular is not: a
    // retry passes through it on the way to failing again, and treating that
    // as progress would reset the backoff every time round.
    if (state != HereSphereServerState.failed) return;

    final config = _serverConfig;
    if (config == null || _serverRetry != null) return;

    final delay = _serverRetryDelay;
    Logger.warning(
      'HereSphere server failed to bind; retrying in ${delay.inSeconds}s',
    );
    _serverRetry = Timer(delay, () {
      _serverRetry = null;
      final current = _serverConfig;
      if (current == null) return;
      _queue(
        () => server.start(
          address: current.address,
          port: current.port,
          auth: current.auth,
        ),
      );
    });
    final next = delay * 2;
    _serverRetryDelay = next > _maxServerRetryDelay
        ? _maxServerRetryDelay
        : next;
  }

  void _cancelServerRetry() {
    _serverRetry?.cancel();
    _serverRetry = null;
    _serverRetryDelay = _initialServerRetryDelay;
  }

  void _applyServer({
    required bool enabled,
    required int port,
    required String address,
    required String username,
    required String passwordHash,
  }) {
    _cancelServerRetry();
    if (!enabled) {
      _serverConfig = null;
      _queue(() async {
        await server.stop();
        // Nothing is watching any more, so anything half-open is stale.
        session.close();
      });
      return;
    }
    final auth = HereSphereAuth.fromSettings(
      username: username,
      encodedPassword: passwordHash,
    );
    // Remembered so a bind that fails can be repeated without waiting for the
    // user to touch a setting.
    _serverConfig = (address: address, port: port, auth: auth);
    // A server with no password still binds. It refuses every login, which is
    // the honest state to be in — and the settings panel says so — where not
    // binding at all would look like the feature is broken.
    _queue(() => server.start(address: address, port: port, auth: auth));
  }

  void _applyTimestampChannel({
    required bool enabled,
    required String host,
    required int port,
  }) {
    if (!enabled || host.trim().isEmpty) {
      timestamps.stop();
      return;
    }
    timestamps.start(host: host.trim(), port: port);
  }

  void _queue(Future<void> Function() action) {
    _pending = _pending.then((_) => action()).catchError((Object _) {});
  }

  Future<void> dispose() async {
    effectDispose();
    // Gives the clock back before anything is torn down, so nothing downstream
    // is left pointing at a disposed session.
    _coordinator.unregister(_player);
    _cancelServerRetry();
    _serverConfig = null;
    await _eventSubscription?.cancel();
    await _frameSubscription?.cancel();
    await _activitySubscription?.cancel();
    session.dispose();
    await timestamps.dispose();
    await server.dispose();
  }
}

/// Bridges the session's transport calls onto the timestamp channel.
class _CommandSink implements ExternalPlayerCommandSink {
  final DeoVrRemoteClient _client;

  _CommandSink(this._client);

  @override
  void seek(double seconds) => _client.seekTo(seconds);

  @override
  void setPaused(bool paused) => _client.setPaused(paused);

  @override
  void setSpeed(double speed) => _client.setSpeed(speed);
}

/// Generates a password from a cryptographically secure source.
///
/// Words may repeat: rejecting a repeat would remove combinations and tell an
/// attacker that no password ever contains one, which is a small loss on both
/// counts and a needless special case.
String generateHereSpherePassword() {
  final random = Random.secure();
  return [
    for (var i = 0; i < _passwordWordCount; i++)
      hereSpherePasswordWords[random.nextInt(hereSpherePasswordWords.length)],
  ].join('-');
}
