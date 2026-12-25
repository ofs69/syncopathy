import 'dart:async';
import 'dart:math' show max, min;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/debouncer.dart';
import 'package:syncopathy/helper/throttler.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/home_target.dart';
import 'package:syncopathy/model/json/handyV3/handy_response.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/player/hsp_manual_feed.dart';
import 'package:syncopathy/player/hsp_stream_guard.dart';
import 'package:syncopathy/player/manual_motion.dart';
import 'package:syncopathy/player/player_backend.dart';

enum HspStateAdapterPlayState {
  hspStateNotInitialized,
  hspStatePlaying,
  hspStateStopped,
  hspStatePaused,
  hspStateStarving;

  @override
  String toString() {
    return switch (this) {
      HspStateAdapterPlayState.hspStateNotInitialized => 'NotInitialized',
      HspStateAdapterPlayState.hspStatePlaying => 'Playing',
      HspStateAdapterPlayState.hspStateStopped => 'Stopped',
      HspStateAdapterPlayState.hspStatePaused => 'Paused',
      HspStateAdapterPlayState.hspStateStarving => 'Starving',
    };
  }
}

/// Snapshot of the device's HSP playback state.
///
/// Field semantics mirror `HspState` in `protos/constants.proto` (the source of
/// truth — see the block comment there). Read carefully: these fields are NOT
/// all sampled at the same instant, and some are internal bookkeeping rather
/// than exact playback facts. The snapshot is assembled field-by-field while
/// playback continues in the background, so individual fields may be from
/// slightly different instants. Use it as an approximate status indicator, not
/// as a source for exact-frame synchronization.
class HspStateAdapter {
  final HspStateAdapterPlayState playState;

  /// Time of the first point in the buffer. Describes the buffer contents, not
  /// the live playback position, and updates only when points are added or
  /// cleared. Source: `HspState.first_point_time` in `protos/constants.proto`.
  final int firstPointTime;

  /// Time of the last point in the buffer. Describes the buffer contents, not
  /// the live playback position, and updates only when points are added or
  /// cleared. Source: `HspState.last_point_time` in `protos/constants.proto`.
  final int lastPointTime;

  /// The live playback clock at the moment this message was generated. Advances
  /// continuously while playing. While paused it may continue to drift rather
  /// than freeze at the pause instant, so treat it as meaningful only while
  /// [playState] indicates active playback. Source: `HspState.current_time` in
  /// `protos/constants.proto`.
  final int currentTime;

  /// Number of points currently in the buffer. Source: `HspState.points` in
  /// `protos/constants.proto`.
  final int points;

  /// An internal index into the point buffer that tracks roughly where playback
  /// is. It does NOT move in lockstep with [currentTime] and is NOT guaranteed
  /// to be monotonic: it can jump forward when catching up, and step backward
  /// when playback is re-synced to the server clock or resumed. It also reflects
  /// internal scheduling, not necessarily the device's physical position (the
  /// actuator can lag), so the real position may trail what this suggests. Treat
  /// it as an approximate position marker, not as an exact or ever-increasing
  /// count of points reached, and do NOT assume it corresponds to [currentTime]
  /// — if you need the point the clock is currently between, compute it yourself
  /// from [currentTime] and the point list. Source: `HspState.current_point` in
  /// `protos/constants.proto`.
  final int currentPoint;

  final bool pauseOnStarving;

  /// Max number of points the buffer can hold; depends on the device. Source:
  /// `HspState.max_points` in `protos/constants.proto`.
  final int maxPoints;

  /// True if the buffer is looping after the last point. Source:
  /// `HspState.loop` in `protos/constants.proto`.
  final bool loop;

  /// The current playback rate. Source: `HspState.playback_rate` in
  /// `protos/constants.proto`.
  final double playbackRate;

  /// The stream id of the current stream. Source: `HspState.stream_id` in
  /// `protos/constants.proto`.
  final int streamId;

  /// The current point playing; -1 when playing an absolute index. Source:
  /// `HspState.tail_point_stream_index` in `protos/constants.proto`.
  final int tailPointStreamIndex;

  /// When to trigger a threshold notification. Source:
  /// `HspState.tail_point_stream_index_threshold` in `protos/constants.proto`.
  final int tailPointStreamIndexThreshold;

  HspStateAdapter({
    required this.playState,
    required this.firstPointTime,
    required this.lastPointTime,
    required this.currentTime,
    required this.points,
    required this.currentPoint,
    required this.pauseOnStarving,
    required this.maxPoints,
    required this.loop,
    required this.playbackRate,
    required this.streamId,
    required this.tailPointStreamIndex,
    required this.tailPointStreamIndexThreshold,
  });

  /// Builds an adapter from the native BLE/HDSP protobuf [HspState].
  factory HspStateAdapter.fromNativeState(HspState state) {
    final playState = switch (state.playState) {
      HspPlayState.HSP_STATE_NOT_INITIALIZED =>
        HspStateAdapterPlayState.hspStateNotInitialized,
      HspPlayState.HSP_STATE_PAUSED => HspStateAdapterPlayState.hspStatePaused,
      HspPlayState.HSP_STATE_PLAYING =>
        HspStateAdapterPlayState.hspStatePlaying,
      HspPlayState.HSP_STATE_STARVING =>
        HspStateAdapterPlayState.hspStateStarving,
      HspPlayState.HSP_STATE_STOPPED =>
        HspStateAdapterPlayState.hspStateStopped,
      _ => throw UnimplementedError("Unknown playState"),
    };
    return HspStateAdapter(
      playState: playState,
      firstPointTime: state.firstPointTime,
      lastPointTime: state.lastPointTime,
      currentTime: state.currentTime,
      points: state.points,
      currentPoint: state.currentPoint,
      loop: state.loop,
      maxPoints: state.maxPoints,
      pauseOnStarving: state.pauseOnStarving,
      playbackRate: state.playbackRate,
      streamId: state.streamId,
      tailPointStreamIndex: state.tailPointStreamIndex,
      tailPointStreamIndexThreshold: state.tailPointStreamIndexThreshold,
    );
  }

  /// Builds an adapter from the Handy Web API's [HandyHspState] JSON model,
  /// whose [HandyHspState.playState] is an integer code rather than an enum.
  factory HspStateAdapter.fromWebState(HandyHspState state) {
    final playState = switch (state.playState) {
      0 => HspStateAdapterPlayState.hspStateNotInitialized,
      1 => HspStateAdapterPlayState.hspStatePlaying,
      2 => HspStateAdapterPlayState.hspStateStopped,
      3 => HspStateAdapterPlayState.hspStatePaused,
      4 => HspStateAdapterPlayState.hspStateStarving,
      _ => throw UnimplementedError("Unknown playState"),
    };
    return HspStateAdapter(
      playState: playState,
      firstPointTime: state.firstPointTime,
      lastPointTime: state.lastPointTime,
      currentTime: state.currentTime,
      points: state.points,
      currentPoint: state.currentPoint,
      loop: state.loop,
      maxPoints: state.maxPoints,
      pauseOnStarving: state.pauseOnStarving,
      playbackRate: state.playbackRate,
      streamId: state.streamId,
      tailPointStreamIndex: state.tailPointStreamIndex,
      tailPointStreamIndexThreshold: state.tailPointStreamIndexThreshold,
    );
  }

  @override
  String toString() {
    return 'playState: $playState\n'
        'firstPointTime: $firstPointTime\n'
        'lastPointTime: $lastPointTime\n'
        'currentTime: $currentTime\n'
        'points: $points\n'
        'currentPoint: $currentPoint\n'
        'pauseOnStarving: $pauseOnStarving\n'
        'maxPoints: $maxPoints\n'
        'loop: $loop\n'
        'playbackRate: $playbackRate\n'
        'streamId: $streamId\n'
        'tailPointStreamIndex: $tailPointStreamIndex\n'
        'tailPointStreamIndexThreshold: $tailPointStreamIndexThreshold\n';
  }
}

/// The HSP stream commands a device transport (BLE or Web) exposes. Both
/// `HandyBle` and `HandyWeb` implement this so the two backend bases can share a
/// single set of forwarders via [HandyHspCommandDelegation].
abstract interface class IHspCommands {
  void hspSetup({int? streamId});
  void hspFlush();
  void hspAdd(
    List<FunscriptAction> points, {
    required bool flush,
    required int? tailPointStreamIndex,
    required int? tailPointThreshold,
  });
  void hspPlay({
    required int startTime,
    required double playbackRate,
    required bool loop,
    required bool pauseOnStarving,
  });
  void hspResume();
  void hspPause();
  void hspCurrentTimeSet({required int currentTime, required double filter});
  void hspStop();
  void hspLoop(bool loop);
  void positionWithDuration(double relPos, int moveOverTimeMs);
}

abstract class IHandyHspBase implements IHspCommands {
  ReadonlySignal<HspStateAdapter?> get hspStateAdapter;
}

/// Forwards every [IHspCommands] call to [hspCommandTarget] — the live transport,
/// or null when disconnected. Both backend bases mix this in so they don't each
/// hand-write the same ten one-line forwarders; they only supply the target.
mixin HandyHspCommandDelegation implements IHspCommands {
  IHspCommands? get hspCommandTarget;

  @override
  void hspSetup({int? streamId}) =>
      hspCommandTarget?.hspSetup(streamId: streamId);

  @override
  void hspFlush() => hspCommandTarget?.hspFlush();

  @override
  void hspAdd(
    List<FunscriptAction> points, {
    required bool flush,
    required int? tailPointStreamIndex,
    required int? tailPointThreshold,
  }) => hspCommandTarget?.hspAdd(
    points,
    flush: flush,
    tailPointStreamIndex: tailPointStreamIndex,
    tailPointThreshold: tailPointThreshold,
  );

  @override
  void hspPlay({
    required int startTime,
    required double playbackRate,
    required bool loop,
    required bool pauseOnStarving,
  }) => hspCommandTarget?.hspPlay(
    startTime: startTime,
    playbackRate: playbackRate,
    loop: loop,
    pauseOnStarving: pauseOnStarving,
  );

  @override
  void hspResume() => hspCommandTarget?.hspResume();

  @override
  void hspPause() => hspCommandTarget?.hspPause();

  @override
  void hspCurrentTimeSet({required int currentTime, required double filter}) =>
      hspCommandTarget?.hspCurrentTimeSet(
        currentTime: currentTime,
        filter: filter,
      );

  @override
  void hspStop() => hspCommandTarget?.hspStop();

  @override
  void hspLoop(bool loop) => hspCommandTarget?.hspLoop(loop);

  @override
  void positionWithDuration(double relPos, int moveOverTimeMs) =>
      hspCommandTarget?.positionWithDuration(relPos, moveOverTimeMs);
}

// A helper class to track the on device buffer and determine which actions are
// evicted if the maximum is reached
class InternalActionBuffer {
  final _currentlyBufferedBuffers = <int>{};
  final _currentlyBufferedActions = <FunscriptAction>[];

  bool get isEmpty => _currentlyBufferedActions.isEmpty;
  bool get isNotEmpty => _currentlyBufferedActions.isNotEmpty;

  int get firstAt => max(startsAt, _currentlyBufferedActions.first.at);
  int get lastAt => _currentlyBufferedActions.last.at;
  int get lastBufferId => _currentlyBufferedBuffers.last;

  int maxPoints = 0;

  /// Where the device's buffer begins when it was filled from part of the way
  /// into its first actions. A playhead before this needs a new buffer.
  int startsAt = 0;

  List<FunscriptAction>? limitCheck(ActionBuffer buffer) {
    final bufferLength = buffer.endIndex - buffer.startIndex;
    if (_currentlyBufferedActions.length + bufferLength > maxPoints) {
      final delta =
          (_currentlyBufferedActions.length + bufferLength) - maxPoints;
      if (_currentlyBufferedActions.length >= delta) {
        return _currentlyBufferedActions.sublist(0, delta);
      }
    }
    return null;
  }

  void addToBuffer(ActionBuffer buffer) {
    _currentlyBufferedBuffers.add(buffer.id);

    final bufferActions = buffer.toActions();
    if (_currentlyBufferedActions.length + bufferActions.length > maxPoints) {
      final delta =
          (_currentlyBufferedActions.length + bufferActions.length) - maxPoints;
      if (_currentlyBufferedActions.length >= delta) {
        _currentlyBufferedActions.removeRange(0, delta);
      }
    }
    _currentlyBufferedActions.addAll(bufferActions);
  }

  void reset() {
    _currentlyBufferedBuffers.clear();
    _currentlyBufferedActions.clear();
    startsAt = 0;
  }

  bool containsBuffer(int id) {
    return _currentlyBufferedBuffers.contains(id);
  }
}

mixin HandyNativeHspMixin
    on
        IHandyHspBase,
        ICommandBackendBase,
        PlayerBackend,
        HandyHspCommandDelegation {
  final _internalActionBuffer = InternalActionBuffer();
  bool _internalHandyPlaying = false;
  // Longer than a command takes to come back. A play queued behind an add can
  // take ~600ms to be answered over BLE, and until then the answers to commands
  // sent before it still say Stopped; a shorter window took that for a device
  // that ignored the play, and sent it again.
  final _internalHandyPlayStateDebouncer = Debouncer(milliseconds: 1000);
  final _eagerBufferThrottle = Throttler(milliseconds: 1000);

  // eager buffer limit 30 seconds
  static const int _eagerBufferLimitMs = 30000;

  // a reference to check if the actions have changed
  Object? _bufferedActionsReference;
  int _syncCounter = 0;
  Timer? _syncTimer;

  // for predictability I'm counting stream IDs up instead of random ones
  int _currentStreamId = 0;
  int get _nextStreamId => _currentStreamId + 1;

  /// Separates a report that predates a setup still in flight from a device
  /// left on a stream we never established.
  final _streamGuard = HspStreamGuard();

  final _loopChangeDebouncer = Debouncer(milliseconds: 200);

  /// Who the commands sent so far were on behalf of, null while disconnected.
  /// Follows [SettingsModel.deviceDriver], but only once the hand-over between
  /// the two has been sent.
  DeviceDriver? _driver;

  /// The strokes being streamed while manual control is moving the device.
  HspManualFeed? _manualFeed;

  /// Where the device was left standing, 0-100, or null when that is unknown.
  int? _restingPosition;

  /// The latest report and how long ago it came in, to tell where the device's
  /// clock is by now.
  HspStateAdapter? _lastReport;
  final Stopwatch _reportAge = clock.stopwatch();

  /// Paces corrections of the device's clock under manual control, so that
  /// reports older than a correction do not each ask for another.
  final _manualClockThrottle = Throttler(milliseconds: 1000);

  /// How often a manual change is sent while a slider is being dragged.
  @protected
  Duration get manualUpdateInterval => const Duration(milliseconds: 150);

  /// How far ahead of the playhead one source is cut over to another. Has to
  /// cover the time a command takes to reach the device.
  @protected
  Duration get manualLead => const Duration(milliseconds: 250);

  /// The fastest the device is moved to where the script is when the script
  /// takes over again, in positions per second.
  static const double _rejoinSpeed = 300;

  /// Runs from the last replacement of the points of a playing device.
  final Stopwatch _sinceReplaced = clock.stopwatch();

  /// How long the stop that comes with a replacement may take to be reported.
  Duration get _replaceGrace => manualLead * 3;

  /// Reports take a moment to arrive, so what they say about the device's clock
  /// is only trusted beyond this.
  static const int _reportToleranceMs = 400;

  @override
  Future<void> dispose() {
    _cancelPendingCommands();
    return super.dispose();
  }

  void _cancelPendingCommands() {
    if (_manualFeed case final feed?) {
      settingsModel.manual.trace.stop(feed.position, stroke: feed.strokeNow);
      feed.dispose();
      _manualFeed = null;
    }
    _manualClockThrottle.cancel();
    _cancelSyncTimer();
    _internalHandyPlayStateDebouncer.cancel();
    _loopChangeDebouncer.cancel();
    _eagerBufferThrottle.cancel();
  }

  List<Function()> addEffects() {
    return [
      effect(() {
        final isConnected = connected.value;
        final driver = settingsModel.deviceDriver.value;
        // Tracked so switching the target while Home Mode is on re-parks the
        // device instead of leaving it at the previous end.
        final homeTarget = driver == DeviceDriver.home
            ? settingsModel.homeTarget.value
            : null;
        final manualRunning =
            driver == DeviceDriver.manual && settingsModel.manual.running.value;
        if (!isConnected) {
          _cancelPendingCommands();
          _driver = null;
          _restingPosition = null;
          return;
        }
        untracked(() {
          switch (driver) {
            case DeviceDriver.home:
              _park(homeTarget!);
            case DeviceDriver.manual:
              manualRunning ? _startManual() : _pauseManual();
            case DeviceDriver.script:
              _driver == DeviceDriver.manual
                  ? _resumeScript()
                  : _resetPlayback(currentActions.value);
          }
          _driver = driver;
        });
      }),
      effect(() {
        final isConnected = connected.value;
        final rawTime = timesource.rawPosition.value;
        final driver = settingsModel.deviceDriver.value;
        final _ = currentActions.value;
        if (!isConnected) return;
        if (driver == DeviceDriver.script) {
          untracked(() => _timeChange(rawTime));
        }
      }),
      effect(() {
        final isConnected = connected.value;
        final state = hspStateAdapter.value;
        final _ = timesource.paused.value;
        final driver = settingsModel.deviceDriver.value;
        _internalActionBuffer.maxPoints = state?.maxPoints ?? 0;
        if (!identical(state, _lastReport)) {
          _lastReport = state;
          _reportAge
            ..reset()
            ..start();
        }
        if (!isConnected) return;
        switch (driver) {
          case DeviceDriver.script:
            untracked(() => _hspStateChange(state));
          case DeviceDriver.manual:
            untracked(() => _manualStateChange(state));
          case DeviceDriver.home:
        }
      }),
      effect(() {
        final loop = timesource.loopFile.value;
        final driver = settingsModel.deviceDriver.value;
        if (connected.value && driver == DeviceDriver.script) {
          untracked(() => _loopChanged(loop));
        }
      }),
      effect(() {
        final isSeeking = timesource.seeking.value;
        // Not tracked: the script taking over again is not a seek, and must not
        // pause the device as the end of one does.
        final driver = settingsModel.deviceDriver.peek();
        if (connected.value && driver == DeviceDriver.script) {
          untracked(() => _seeking(isSeeking));
        }
      }),
      effect(() {
        final stroke = settingsModel.manualStroke.value;
        untracked(() => _manualFeed?.update(stroke));
      }),
    ];
  }

  void _park(HomeTarget target) {
    // The strokes stop with the stream they are played on.
    _cancelPendingCommands();
    hspStop();
    final position = target.normalized(settingsModel.invert.value);
    positionWithDuration(position, settingsModel.homeMoveDurationMs.value);
    _restingPosition = (position * 100).round();
  }

  /// The script's time on the device's clock.
  int get _scriptTimeMs =>
      timesource.currentSmoothMs + settingsModel.offsetMs.value;

  /// How far the device's clock is ahead of [expected], or 0 when it is as
  /// close as its reports can tell.
  int _clockError(HspStateAdapter state, int expected) {
    final age = identical(state, _lastReport)
        ? _reportAge.elapsedMilliseconds
        : 0;
    final error =
        state.currentTime + (age * state.playbackRate).round() - expected;
    return error.abs() > _reportToleranceMs ? error : 0;
  }

  /// Sets playback going again at [startTime], right behind an add that has
  /// replaced the device's points. The device stops on such an add.
  void _playReplaced({
    required int startTime,
    required double rate,
    required bool loop,
  }) {
    _sinceReplaced
      ..reset()
      ..start();
    // As far as we know it is playing, which would make this one redundant.
    _internalHandyPlaying = false;
    hspPlay(
      startTime: startTime,
      playbackRate: rate,
      loop: loop,
      pauseOnStarving: false,
    );
  }

  /// Whether a report that the device has stopped may only be the stop between
  /// the two commands of a replacement.
  bool get _justReplaced =>
      _sinceReplaced.isRunning && _sinceReplaced.elapsed < _replaceGrace;

  /// Whether the device is known to be playing the stream we last set up.
  bool get _playingOurStream {
    final state = hspStateAdapter.value;
    return _internalHandyPlaying &&
        state != null &&
        state.streamId == _currentStreamId &&
        (_reportsPlaying(state) || _justReplaced);
  }

  /// Sets manual strokes going.
  ///
  /// A script that is playing is taken over inside its own stream: its upcoming
  /// points are replaced by strokes that carry on from it, so the device never
  /// stops and never changes mode. Anything else starts a stream of its own.
  void _startManual() {
    final actions = currentActions.value;
    final takeOver =
        _driver == DeviceDriver.script &&
        actions != null &&
        identical(actions, _bufferedActionsReference) &&
        _playingOurStream;
    final position = _whereDeviceRests();
    final state = hspStateAdapter.value;

    if (takeOver) {
      // Forget the script's buffer, but not that the device is playing.
      _resetInternalState(true);
    } else {
      hspSetup();
    }
    final trace = settingsModel.manual.trace;
    final feed = _manualFeed = HspManualFeed(
      send: _sendManual,
      stroke: settingsModel.manualStroke.value,
      lead: manualLead,
      updateInterval: manualUpdateInterval,
      startMs: takeOver ? _scriptTimeMs : 0,
      motion: ManualMotion(
        rate: takeOver && state!.playbackRate > 0 ? state.playbackRate : 1.0,
        drift: trace.drift,
        firstStroke: trace.next.stroke,
      ),
    );
    if (takeOver) {
      Logger.debug('Manual control takes over at ${feed.nowMs} ms');
      trace.takeOver(actions, feed.nowMs, feed.rate);
      feed.takeOver(actions);
    } else {
      Logger.debug('Manual control starts from ${position ?? 'the low end'}');
      feed.start(position);
    }
  }

  void _sendManual(List<FunscriptAction> points, {required bool flush}) {
    hspAdd(
      points,
      flush: flush,
      tailPointStreamIndex: null,
      tailPointThreshold: null,
    );
    final feed = _manualFeed;
    if (feed == null) return;
    settingsModel.manual.trace.plan(
      feed.points,
      feed.nowMs,
      feed.rate,
      next: feed.next,
    );
    if (!flush) return;
    // Never looping: the strokes have to run out if the app goes away.
    _playReplaced(startTime: feed.nowMs, rate: feed.rate, loop: false);
  }

  /// Holds the device still while manual control has it without moving it.
  void _pauseManual() {
    _restingPosition = _whereDeviceRests();
    hspPause();
    _resetInternalState(true);
    if (_restingPosition case final position?) {
      settingsModel.manual.trace.stop(position);
    }
  }

  /// Where the device is, or will stop when paused now.
  int? _whereDeviceRests() {
    if (_manualFeed case final feed?) return feed.position.round();
    if (_driver != DeviceDriver.script) return _restingPosition;
    final actions = currentActions.value;
    if (actions == null) return null;
    return ManualMotion.positionAt(actions, _scriptTimeMs).round();
  }

  /// Hands the device back to the script.
  void _resumeScript() {
    final feed = _manualFeed;
    final actions = currentActions.value;
    final target = _scriptTimeMs;
    if (feed == null ||
        actions == null ||
        timesource.paused.value ||
        timesource.seeking.value ||
        !_playingOurStream ||
        feed.rate != timesource.playbackSpeed.value ||
        target < 0 ||
        target >= actions.last.at) {
      // Nothing is moving on one side or the other, so there is no motion to
      // carry over: stop, and let the script start as it would anyway.
      hspStop();
      _resetPlayback(actions);
      return;
    }

    // The strokes ran on a clock of their own. As long as the video was left
    // alone that is still the video's, but after a pause or a seek it is not.
    final drift = target - feed.nowMs;
    final slewLimit = settingsModel.slewMaxRateOfChange.value;
    final rejoin = ManualMotion.rejoin(
      actions: [
        for (final a in feed.points)
          FunscriptAction(at: a.at + drift, pos: a.pos),
      ],
      script: actions,
      now: target,
      cut: target + (manualLead.inMilliseconds * feed.rate).round(),
      rate: feed.rate,
      maxSpeed: slewLimit > 0 ? min(slewLimit, _rejoinSpeed) : _rejoinSpeed,
    );
    Logger.debug(
      'The script takes over at $target ms, ${drift.abs()} ms '
      '${drift < 0 ? 'back' : 'ahead'}, and is met at ${rejoin.resumeAfter} ms',
    );
    _bootstrapBuffer(actions, rejoin: rejoin);
    settingsModel.manual.trace.handBack(
      now: target,
      rate: feed.rate,
      path: rejoin.points,
      resumeAfter: rejoin.resumeAfter,
    );
    _playReplaced(
      startTime: target,
      rate: feed.rate,
      loop: timesource.loopFile.value,
    );
  }

  void _manualStateChange(HspStateAdapter? state) {
    final feed = _manualFeed;
    if (state == null || feed == null) return;
    final verdict = _streamGuard.inspect(
      ours: _currentStreamId,
      reported: state.streamId,
    );
    final ours = verdict == HspStreamVerdict.current;
    if (ours && _reportsPlaying(state)) {
      feed.confirmed = true;
      if (_clockError(state, feed.nowMs) != 0) {
        _manualClockThrottle.run(
          () => hspCurrentTimeSet(currentTime: feed.nowMs, filter: 1.0),
        );
      }
      return;
    }
    if (!feed.confirmed) {
      // Going by the clock and not by the guard, which counts reports: a start
      // is several commands, and the answers to one that is merely late would
      // set off the next, and that one another, without end.
      if (feed.startWasLost) _startManual();
      return;
    }
    if (verdict == HspStreamVerdict.stale ||
        state.playState == HspStateAdapterPlayState.hspStateStarving ||
        _justReplaced) {
      return;
    }
    // Stopped by its own button, or taken over by another app. Whoever did that
    // meant it, so it stays stopped until it is started again here.
    Logger.info('The Handy stopped by itself; pausing manual control');
    _internalHandyPlaying = false;
    settingsModel.manual.running.value = false;
  }

  @override
  void hspPlay({
    required int startTime,
    required double playbackRate,
    required bool loop,
    required bool pauseOnStarving,
  }) {
    if (_internalHandyPlaying) {
      if (kDebugMode) {
        debugPrint("hspPlay INTERNAL STATE IS: $_internalHandyPlaying");
      }
      return;
    }
    _internalHandyPlaying = true;
    super.hspPlay(
      startTime: startTime,
      playbackRate: playbackRate,
      loop: loop,
      pauseOnStarving: pauseOnStarving,
    );
  }

  @override
  void hspStop() {
    if (!_internalHandyPlaying) {
      if (kDebugMode) {
        debugPrint("hspStop INTERNAL STATE IS: $_internalHandyPlaying");
      }
      return;
    }
    _internalHandyPlaying = false;
    super.hspStop();
  }

  @override
  void hspPause() {
    if (!_internalHandyPlaying) {
      if (kDebugMode) {
        debugPrint("hspPause INTERNAL STATE IS: $_internalHandyPlaying");
      }
      return;
    }
    _internalHandyPlaying = false;
    super.hspPause();
  }

  HspStateAdapterPlayState? _lastState;
  void _hspStateChange(HspStateAdapter? hspState) {
    if (hspState == null || _driver == DeviceDriver.manual) return;
    final playerPlaying = !timesource.paused.value;

    if (kDebugMode) {
      if (_lastState != hspState.playState) {
        debugPrint("hspStateChange: ${hspState.playState.toString()}");
      }
      _lastState = hspState.playState;
    }

    switch (_streamGuard.inspect(
      ours: _currentStreamId,
      reported: hspState.streamId,
    )) {
      case HspStreamVerdict.current:
        break;
      case HspStreamVerdict.stale:
        // Ignore old states from old streams
        return;
      case HspStreamVerdict.resync:
        // The device has settled on a stream we never established — it kept one
        // from an earlier run, or a setup was dropped on its way out. Nothing
        // below this line runs while the two disagree, so re-establish the
        // stream here rather than leave the backend wedged until some unrelated
        // path happens to call hspSetup.
        Logger.warning(
          'Handy is on HSP stream ${hspState.streamId}, expected '
          '$_currentStreamId; setting the stream up again',
        );
        hspSetup();
        return;
    }

    // Only a report about our own stream says anything about what the device
    // is doing for us.
    _reconcileInternalPlayingState(hspState);

    final currentTimeMs = timesource.currentRawMs;

    switch (hspState.playState) {
      case HspStateAdapterPlayState.hspStateNotInitialized:
        hspSetup(); // initialize
        break;
      case HspStateAdapterPlayState.hspStatePaused:
      case HspStateAdapterPlayState.hspStateStopped:
        // The command that sets it going again is already on its way.
        if (_justReplaced) break;
        if (playerPlaying) {
          if (currentTimeMs > hspState.firstPointTime &&
              currentTimeMs < hspState.lastPointTime) {
            hspPlay(
              startTime: currentTimeMs + settingsModel.offsetMs.value,
              playbackRate: timesource.playbackSpeed.value,
              loop: timesource.loopFile.value,
              pauseOnStarving: false,
            );
          } else if (hspState.points > 0) {
            // This is an edge case where we have to reset
            final actions = currentActions.value;
            if (actions != null) _resetPlayback(actions);
          }
        }
        debugPlaybackDelta.value = 0;
        break;
      case HspStateAdapterPlayState.hspStatePlaying:
        if (!playerPlaying) {
          hspPause();
        }
        debugPlaybackDelta.value =
            timesource.currentSmoothMs - hspState.currentTime;
        break;
      case HspStateAdapterPlayState.hspStateStarving:
        debugPrint("STARVED");
        break;
    }
  }

  /// Fallback that nudges [_internalHandyPlaying] back toward what the device
  /// actually reports, on a 1s debounce, whenever the two disagree. Ideally
  /// this never fires; it guards against our optimistic local flag drifting from
  /// the device's real play state.
  ///
  /// The flip acts on the device's latest report when it fires, not on the one
  /// that scheduled it, and a report that agrees in the meantime calls it off.
  /// A report goes stale within one command: the state effect re-runs on a
  /// pause or a Home Mode change with the last report it saw, which still says
  /// "playing" after a stop has been sent, and the flip it scheduled used to
  /// fire later - after the device had confirmed the stop - and mark it
  /// playing. The next hspPlay was then suppressed as redundant.
  void _reconcileInternalPlayingState(HspStateAdapter hspState) {
    final devicePlaying = _reportsPlaying(hspState);
    if (devicePlaying == _internalHandyPlaying) {
      _internalHandyPlayStateDebouncer.cancel();
      return;
    }

    if (kDebugMode) {
      debugPrint(
        "playingDevice: $devicePlaying internalPlayState: $_internalHandyPlaying",
      );
    }
    _internalHandyPlayStateDebouncer.run(() {
      final latest = hspStateAdapter.value;
      if (latest == null || latest.streamId != _currentStreamId) return;
      final playing = _reportsPlaying(latest);
      if (_internalHandyPlaying == playing) return;
      if (kDebugMode) {
        debugPrint("DEBOUNCER SET _internalHandyPlaying=$playing");
      }
      // Ideally this case never happens
      _internalHandyPlaying = playing;
      _sinceReplaced.stop();
      _hspStateChange(latest);
    });
  }

  static bool _reportsPlaying(HspStateAdapter state) =>
      switch (state.playState) {
        HspStateAdapterPlayState.hspStateNotInitialized => false,
        HspStateAdapterPlayState.hspStatePlaying => true,
        HspStateAdapterPlayState.hspStateStopped => false,
        HspStateAdapterPlayState.hspStatePaused => false,
        // I think it only turns starving when pauseWhenStarving is turned on
        HspStateAdapterPlayState.hspStateStarving => false,
      };

  void _seeking(bool isSeeking) {
    final currentTime = timesource.currentRawMs;
    final state = hspStateAdapter.value;
    if (state == null) return;

    final isLoop = currentTime < 33;
    if (isLoop) return;

    if (kDebugMode) debugPrint("Seek: $isSeeking Time: $currentTime");

    // This only handles seeking in the buffered interval
    // Outside of the buffered interval _timeChange triggers a stall
    if (currentTime >= state.firstPointTime &&
        currentTime <= state.lastPointTime) {
      if (!isSeeking) {
        _syncCounter = 0;
        hspPause();
        if (kDebugMode) debugPrint("Seek paused");
      } else {
        // playback should automatically resume in _hspStateChange
      }
    }
  }

  void _timeChange(double timeSecondsRaw) {
    // Still being handed over; there is no script buffer to look after yet.
    if (_driver == DeviceDriver.manual) return;
    final state = hspStateAdapter.value;
    if (state == null) return;
    if (_currentStreamId != state.streamId) {
      _cancelSyncTimer();
      return;
    }

    final actions = currentActions.value;

    // Re-bootstrap if the script itself changed under us.
    if (_bufferedActionsReference != actions) {
      _resetPlayback(actions);
    }
    if (actions == null) return;

    final isPlaying = !timesource.paused.value;
    final currentTime = timesource.currentRawMs;

    if (isPlaying) {
      _maintainBuffer(state, actions, currentTime);
      _scheduleClockSync();
    } else {
      _cancelSyncTimer();
    }
  }

  /// Keeps the device buffer fed while playing. Bootstraps from scratch when
  /// nothing is buffered; re-bootstraps on a stall (the playhead has fallen
  /// outside the buffered window); otherwise eagerly buffers the next chunk.
  void _maintainBuffer(
    HspStateAdapter state,
    List<FunscriptAction> actions,
    int currentTime,
  ) {
    if (_internalActionBuffer.isEmpty) {
      hspSetup();
      _bootstrapBuffer(actions);
      return;
    }

    final expectedFirstTime = _internalActionBuffer.firstAt;
    final expectedLastTime = _internalActionBuffer.lastAt;
    final playheadOutsideBuffer =
        currentTime < expectedFirstTime || currentTime > expectedLastTime;

    if (playheadOutsideBuffer) {
      if (state.points > 0) {
        if (kDebugMode) {
          debugPrint(
            "STALL currentTime: $currentTime expectedFirstTime: $expectedFirstTime expectedLastTime: $expectedLastTime",
          );
        }
        _resetPlayback(actions);
      }
      return;
    }

    _eagerBufferThrottle.run(_eagerBufferAhead);
  }

  /// Buffers the next [ActionBuffer] ahead of the playhead, unless the device is
  /// near its point ceiling or we already have [_eagerBufferLimitMs] buffered.
  ///
  /// Reads the state, script and playhead when it runs rather than taking them
  /// from the caller: the throttle runs a suppressed call on its trailing edge,
  /// up to a second later, and by then a video switch may have replaced the
  /// script. Capturing them sent the previous script's next buffer to the new
  /// stream, and recorded it as buffered, so the device played the old script
  /// in the middle of the new one until something re-bootstrapped it.
  void _eagerBufferAhead() {
    final state = hspStateAdapter.value;
    final actions = currentActions.value;
    if (state == null || actions == null) return;
    if (_internalActionBuffer.isEmpty) return;
    // The device buffer belongs to the script it was bootstrapped from; a
    // different one waits for its own bootstrap.
    if (!identical(actions, _bufferedActionsReference)) return;
    if (state.streamId != _currentStreamId) return;
    final currentTime = timesource.currentRawMs;
    if (kDebugMode) debugPrint("EAGER BUFFER");
    final bufferId = _internalActionBuffer.lastBufferId + 1;
    final actionBuffer = ActionBuffer.fromActions(bufferId, actions);
    if (actionBuffer == null) return;

    final bufferLength = actionBuffer.bufferLength;
    if (_exceedsSoftPointLimit(state, bufferLength)) {
      // soft limit reached — stop buffering
      return;
    }

    final delta = _internalActionBuffer.lastAt - currentTime;
    if (delta >= _eagerBufferLimitMs) {
      // already have _eagerBufferLimitMs of actions buffered
      return;
    }

    _bufferPoints([actionBuffer], flush: false);
  }

  /// Arms the self-rescheduling timer that keeps the device clock in sync: one
  /// hard sync (filter 0.9) then progressively softer ones (0.5), backing off
  /// from 1s toward 10s between attempts. No-op if a timer is already armed.
  void _scheduleClockSync() {
    _syncTimer ??= Timer(
      Duration(seconds: _syncCounter < 3 ? _syncCounter + 1 : 10),
      () {
        try {
          final currentTimeMs =
              timesource.currentSmoothMs + settingsModel.offsetMs.value;
          final state = hspStateAdapter.value;
          if (state == null) return;
          final handyPlaying =
              state.playState == HspStateAdapterPlayState.hspStatePlaying;
          if (!handyPlaying) return;

          if (currentTimeMs >= state.firstPointTime &&
              currentTimeMs <= state.lastPointTime) {
            hspCurrentTimeSet(
              currentTime: currentTimeMs,
              // one hard sync 0.9 followed by soft syncs 0.5
              filter: _syncCounter < 1 ? 0.9 : 0.5,
            );
            if (kDebugMode) {
              debugPrint(
                "SYNC COUNTER: $_syncCounter hard:${_syncCounter < 1} ${currentTimeMs}ms",
              );
            }
            _syncCounter += 1;
          }
        } finally {
          _syncTimer = null;
        }
      },
    );
  }

  void _cancelSyncTimer() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  // The device's hard point ceiling is maxPoints; buffering stops a little below
  // it, rounded down to a multiple of this, to keep headroom.
  static const int _softPointLimitGranularity = 100;

  /// Whether adding [additionalPoints] would push the device past its soft point
  /// ceiling (maxPoints rounded down to [_softPointLimitGranularity]).
  bool _exceedsSoftPointLimit(HspStateAdapter state, int additionalPoints) {
    final softMaxPoints =
        (state.maxPoints ~/ _softPointLimitGranularity) *
        _softPointLimitGranularity;
    return state.points + additionalPoints > softMaxPoints;
  }

  void _resetPlayback(List<FunscriptAction>? actions) {
    if (actions != null) {
      Logger.debug("Handy stalled restarting...");
      hspSetup();
      _bootstrapBuffer(actions);
    } else {
      hspStop();
      hspFlush();
    }
  }

  void _loopChanged(bool loop) {
    if (hspStateAdapter.value?.playState ==
        HspStateAdapterPlayState.hspStatePlaying) {
      _loopChangeDebouncer.run(() {
        hspLoop(loop);
      });
    }
  }

  @override
  void hspSetup({int? streamId}) {
    _resetInternalState(false);
    // A setup the transport never receives must not advance the local stream
    // id. The device would go on reporting the stream it still has, and every
    // handler keyed on the pair would reject its state — including the ones
    // that would have set it up again.
    if (hspCommandTarget == null) return;
    _currentStreamId = _nextStreamId;
    // The echo window starts here: reports from before this setup are the ones
    // the guard is meant to tolerate.
    _streamGuard.reset();
    super.hspSetup(streamId: _currentStreamId);
  }

  void _resetInternalState(bool flush) {
    _internalActionBuffer.reset();
    // Delayed commands belong to the stream being thrown away.
    _cancelPendingCommands();
    if (!flush) _internalHandyPlaying = false;
    _sinceReplaced.stop();
    _bufferedActionsReference = null;
    _syncCounter = 0;
    debugPlaybackDelta.value = 0;
  }

  @override
  void hspFlush() {
    _resetInternalState(true);
    super.hspFlush();
  }

  // buffers are expected to be sorted by id ascending
  //
  // With a rejoin, its points come first and stand in for the script's up to
  // where the two meet.
  void _bufferPoints(
    List<ActionBuffer> buffers, {
    required bool flush,
    ({List<FunscriptAction> points, int resumeAfter})? rejoin,
  }) {
    if (flush) {
      _resetInternalState(true);
      // hardware flush is happening with the hspAdd command
    }
    assert(buffers.isNotEmpty);

    // Merge buffers into one hspAdd
    final points = <FunscriptAction>[];
    var tailPointIndex = 0;
    var tailPointThreshold = 0;
    for (final buffer in buffers) {
      if (_internalActionBuffer.containsBuffer(buffer.id)) {
        continue;
      }
      _internalActionBuffer.addToBuffer(buffer);
      final bufferActions = buffer.toActions();
      points.addAll(bufferActions);
      tailPointIndex = buffer.tailPointIndex;
      tailPointThreshold = buffer.tailPointThreshold;
    }

    // If the buffer after the last one passed to this function is the last eagerly buffer it
    final remainingActions =
        buffers.last.allActions.length - buffers.last.tailPointIndex;
    if (remainingActions > 0 && remainingActions < ActionBuffer.maxBufferSize) {
      final lastBuffer = ActionBuffer.fromActions(
        buffers.last.id + 1,
        buffers.last.allActions,
      );
      if (lastBuffer != null) {
        _internalActionBuffer.addToBuffer(lastBuffer);
        points.addAll(lastBuffer.toActions());
        tailPointIndex = lastBuffer.tailPointIndex;
        tailPointThreshold = lastBuffer.tailPointThreshold;
      }
    }

    if (rejoin != null) {
      points.removeWhere((a) => a.at <= rejoin.resumeAfter);
      points.insertAll(0, rejoin.points);
      _internalActionBuffer.startsAt = rejoin.points.first.at;
    }

    // 100 is the limit but I want to keep messages small
    assert(points.length <= 80, "Too many points.");

    if (points.isNotEmpty) {
      hspAdd(
        points,
        flush: flush,
        tailPointStreamIndex: tailPointIndex,
        tailPointThreshold: tailPointThreshold,
      );

      int startTime = points.first.at;
      int endTime = points.last.at;
      if (kDebugMode) {
        debugPrint(
          "Buffering ${((endTime - startTime) / 1000.0).toStringAsFixed(2)} seconds",
        );
      }
    }
  }

  void _bootstrapBuffer(
    List<FunscriptAction> actions, {
    ({List<FunscriptAction> points, int resumeAfter})? rejoin,
  }) {
    final bufferId =
        Funscript.getActionBefore(timesource.currentRawMs, actions) ~/
        ActionBuffer.maxBufferSize;
    final previousBuffer = ActionBuffer.fromActions(bufferId - 1, actions);
    final currentBuffer = ActionBuffer.fromActions(bufferId, actions);
    final nextBuffer = ActionBuffer.fromActions(bufferId + 1, actions);
    _bufferPoints(
      [?previousBuffer, ?currentBuffer, ?nextBuffer],
      flush: true,
      rejoin: rejoin,
    );
    _bufferedActionsReference = actions;
  }

  void handleThresholdReached(bool starving) {
    // Script points sent now would get in the way of manual strokes, or of the
    // move that parks the device.
    if (_driver != DeviceDriver.script) return;
    if (kDebugMode) debugPrint("Handy threshold reached. Starving: $starving");

    final actions = currentActions.value;
    if (actions == null) return;
    final hspState = hspStateAdapter.value;
    if (hspState == null) return;
    // A threshold on a stream we have since replaced, or for a buffer built
    // from a script that has since changed, is not ours to feed.
    if (hspState.streamId != _currentStreamId) return;
    if (!identical(actions, _bufferedActionsReference)) return;

    // Get the next buffer and buffer it
    var bufferId =
        Funscript.getActionBefore(timesource.currentRawMs, actions) ~/
        ActionBuffer.maxBufferSize;
    while (_internalActionBuffer.containsBuffer(bufferId)) {
      bufferId += 1;
    }
    final actionBuffer = ActionBuffer.fromActions(bufferId, actions);
    if (actionBuffer != null) {
      final bufferLength = actionBuffer.bufferLength;
      if (_exceedsSoftPointLimit(hspState, bufferLength)) {
        // when the soft limit is reached we pause and flush the buffer
        hspPause();
        _bootstrapBuffer(actions);
      } else {
        _bufferPoints([actionBuffer], flush: false);
      }
    }
  }

  void handleLoop() {
    _syncCounter = 0;
  }
}
