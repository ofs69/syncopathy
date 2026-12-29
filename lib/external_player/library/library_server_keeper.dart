import 'dart:async';

import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/library/library_server.dart';
import 'package:syncopathy/logging.dart';

/// How long to wait before rebinding a server that failed to start, doubling
/// up to [_maxRetryDelay].
///
/// A bind fails for reasons that pass: the address belongs to an interface
/// that is still coming up after a sleep, or the previous socket has not yet
/// been released. Leaving the feature dead until the user edits a setting made
/// a momentary condition permanent.
const Duration _initialRetryDelay = Duration(seconds: 2);
const Duration _maxRetryDelay = Duration(seconds: 30);

/// Keeps a [LibraryServer] bound for as long as one is wanted.
class LibraryServerKeeper {
  final LibraryServer _server;
  late final void Function() _stopWatching;

  /// Starts the server as last asked for, so a retry can repeat it. Null while
  /// the server should be down.
  Future<void> Function()? _start;
  Timer? _retry;
  Duration _retryDelay = _initialRetryDelay;

  /// Serialises restarts. Settings arrive in bursts — a port edit is several
  /// keystrokes — and two overlapping starts would race over the socket.
  Future<void> _pending = Future.value();

  LibraryServerKeeper(this._server) {
    _stopWatching = effect(() {
      final state = _server.state.value;
      untracked(() => _onState(state));
    });
  }

  /// Runs [start] now, and again whenever it fails to bind, until [shutDown] or
  /// the next call.
  void keep(Future<void> Function() start) {
    _cancelRetry();
    _start = start;
    _queue(start);
  }

  /// Takes the server down, then calls [then].
  void shutDown({void Function()? then}) {
    _cancelRetry();
    _start = null;
    _queue(() async {
      await _server.stop();
      then?.call();
    });
  }

  void dispose() {
    _stopWatching();
    _cancelRetry();
    _start = null;
  }

  void _onState(LibraryServerState state) {
    if (state == LibraryServerState.running) {
      // A bind that worked earns the next failure a fresh, short first retry.
      _retryDelay = _initialRetryDelay;
      return;
    }
    // Only a failure is worth acting on. `starting` in particular is not: a
    // retry passes through it on the way to failing again, and treating that
    // as progress would reset the backoff every time round.
    if (state != LibraryServerState.failed) return;
    if (_start == null || _retry != null) return;

    final delay = _retryDelay;
    Logger.warning(
      '${_server.playerName} server failed to bind; '
      'retrying in ${delay.inSeconds}s',
    );
    _retry = Timer(delay, () {
      _retry = null;
      final start = _start;
      if (start != null) _queue(start);
    });
    final next = delay * 2;
    _retryDelay = next > _maxRetryDelay ? _maxRetryDelay : next;
  }

  void _cancelRetry() {
    _retry?.cancel();
    _retry = null;
    _retryDelay = _initialRetryDelay;
  }

  void _queue(Future<void> Function() action) {
    _pending = _pending.then((_) => action()).catchError((Object _) {});
  }
}
