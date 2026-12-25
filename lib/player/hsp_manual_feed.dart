import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/player/manual_motion.dart';

/// Keeps an HSP stream supplied with manual strokes.
///
/// The device only ever holds a few seconds of them. That is long enough to
/// ride out a slow link, and short enough that it comes to rest by itself when
/// the app or the connection goes away.
class HspManualFeed {
  HspManualFeed({
    required this.send,
    required ManualStroke stroke,
    required this.lead,
    required this.updateInterval,
    int startMs = 0,
    ManualMotion? motion,
  }) : _stroke = stroke,
       _startMs = startMs,
       _motion = motion ?? ManualMotion() {
    _refill = Timer.periodic(_refillInterval, (_) => _topUp());
  }

  static const Duration _refillInterval = Duration(milliseconds: 250);
  static const int _refillBelowMs = 2000;
  static const int _bufferMs = 3000;

  /// How long a device in an unknown place gets to reach the starting end.
  static const int _settleMs = 800;

  /// The longest a change waits for the end of a stroke, and the least time
  /// between changes that cannot.
  static const int _turnWaitMs = 600;

  /// Hands points to the device, replacing its buffer when `flush` is set.
  final void Function(List<FunscriptAction> points, {required bool flush}) send;

  /// How far ahead of the playhead a change is made, so that it arrives before
  /// the device gets there.
  final Duration lead;

  /// The least time between two changes.
  final Duration updateInterval;

  final int _startMs;
  final ManualMotion _motion;
  final Stopwatch _elapsed = clock.stopwatch()..start();
  final Stopwatch _sinceReplaced = clock.stopwatch()..start();
  late final Timer _refill;
  Timer? _change;
  ManualStroke _stroke;

  /// Whether the device has reported playing these strokes. Until then, a
  /// report that it is stopped only predates the start.
  bool confirmed = false;

  /// How long a start may go unconfirmed before it counts as lost. Generous,
  /// because a start sent again too early only adds to the queue that is
  /// holding up the first one.
  static const Duration _confirmWithin = Duration(seconds: 3);

  bool get startWasLost => !confirmed && _elapsed.elapsed > _confirmWithin;

  double get rate => _motion.rate;

  /// Where the device's clock is, in stream time.
  int get nowMs => _startMs + (_elapsed.elapsedMilliseconds * rate).round();

  List<FunscriptAction> get points => _motion.points;

  ({int stroke, bool upward}) get next => _motion.next;

  /// The number of the stroke under way.
  int get strokeNow => _motion.strokeAt(nowMs);

  /// Where the device is, 0-100.
  double get position => ManualMotion.positionAt(points, nowMs);

  int get _cutMs => nowMs + (lead.inMilliseconds * rate).round();

  /// Starts from a device at rest at [position], or at an unknown position.
  void start(int? position) {
    if (position != null) {
      _motion.start(position);
    } else {
      // Go to the low end first and wait there, as the start of a script does.
      _motion.start(_stroke.low, holdMs: _settleMs);
    }
    _replace();
  }

  /// Takes over from [script], or from strokes of our own that are changing,
  /// without the device stopping.
  void takeOver(List<FunscriptAction> script) {
    _motion.continueFrom(script, nowMs, _cutMs);
    _replace();
  }

  /// Changes the strokes from a moment ahead of the playhead.
  ///
  /// Not always at once: the device halts for an instant whenever its points
  /// are replaced. That goes unnoticed where a stroke turns around, but in the
  /// middle of one it is a jolt, and a slider being dragged would make many.
  void update(ManualStroke stroke) {
    if (stroke == _stroke) return;
    _stroke = stroke;
    // One that is waiting already will take the latest stroke along.
    _change ??= Timer(_untilChange(), () {
      _change = null;
      takeOver(points);
    });
  }

  Duration _untilChange() {
    final since = _sinceReplaced.elapsedMilliseconds;
    final earliest = max(0, updateInterval.inMilliseconds - since);
    // Commands are under way for a small part of the time allowed for them.
    final travelMs = lead.inMilliseconds ~/ 6;
    final now = nowMs;
    for (var i = 1; i < points.length - 1; i++) {
      final before = points[i].pos - points[i - 1].pos;
      final after = points[i + 1].pos - points[i].pos;
      if (before * after > 0) continue;
      final wait = ((points[i].at - now) / rate).round() - travelMs;
      if (wait > _turnWaitMs) break;
      if (wait >= earliest) return Duration(milliseconds: wait);
    }
    return Duration(milliseconds: max(earliest, _turnWaitMs - since));
  }

  void _replace() {
    _motion.extendTo(nowMs + _scaled(_bufferMs), _stroke);
    _sinceReplaced.reset();
    send([...points], flush: true);
  }

  void _topUp() {
    final now = nowMs;
    if (points.last.at - now >= _scaled(_refillBelowMs)) return;
    if (points.last.at <= now) {
      // The app stalled for long enough that the device ran out and stopped.
      // Carry on from there rather than send strokes that are already late.
      takeOver(points);
      return;
    }
    _motion.forgetBefore(now);
    final added = _motion.extendTo(now + _scaled(_bufferMs), _stroke);
    if (added.isNotEmpty) send(added, flush: false);
  }

  int _scaled(int realMs) => (realMs * rate).round();

  void dispose() {
    _refill.cancel();
    _change?.cancel();
    _elapsed.stop();
  }
}
