import 'dart:async';

import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/deovr_remote_client.dart';
import 'package:syncopathy/external_player/deovr_remote_protocol.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/player/playback_session.dart';

/// Feeds a session from a player's remote control, and carries commands back.
///
/// The one place that turns a lost connection into a session that is not
/// connected, so every player that speaks this protocol stops the device the
/// same way.
class DeoVrSessionLink {
  final DeoVrRemoteClient _client;
  final ExternalPlaybackSession _session;

  /// Which commands the player on the other end acts on. The protocol has a
  /// field for each, but a player may quietly ignore some of them.
  final Set<PlaybackCapability> _accepts;

  late final StreamSubscription<DeoVrFrame> _frames;
  late final void Function() _stopHealth;

  DeoVrSessionLink(
    this._client,
    this._session, {
    required Set<PlaybackCapability> accepts,
  }) : _accepts = accepts {
    _frames = _client.frames.listen((frame) {
      switch (frame) {
        case DeoVrStateFrame(:final snapshot):
          _session.applySnapshot(snapshot);
        case DeoVrResetFrame():
          // The player has nothing open. Drop the media rather than keep
          // driving from a clock that no longer describes anything.
          _session.applyReset();
      }
    });
    _stopHealth = effect(() {
      // The fail-safe: no live channel means no trusted clock, which
      // `TimesourceModel` turns into a pause rather than letting the device
      // run on extrapolation nothing is correcting.
      _session.setChannelHealthy(_client.healthy.value);
    });
  }

  /// Grants or withdraws the right to command the player.
  void allowCommands(bool allowed) {
    _client.allowCommands.value = allowed;
    _session.attachCommands(allowed ? _CommandSink(_client, _accepts) : null);
  }

  void dispose() {
    _stopHealth();
    unawaited(_frames.cancel());
  }
}

/// Bridges the session's transport calls onto the remote control.
class _CommandSink implements ExternalPlayerCommandSink {
  final DeoVrRemoteClient _client;

  @override
  final Set<PlaybackCapability> capabilities;

  _CommandSink(this._client, this.capabilities);

  @override
  void seek(double seconds) => _client.seekTo(seconds);

  @override
  void setPaused(bool paused) => _client.setPaused(paused);

  @override
  void setSpeed(double speed) => _client.setSpeed(speed);
}
