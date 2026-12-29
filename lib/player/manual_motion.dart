import 'dart:math';

import 'package:collection/collection.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/manual_drift.dart';

/// Up-and-down strokes laid out on a timeline, generated a little ahead of the
/// clock as they are needed.
///
/// The strokes are ordinary funscript actions. That is what makes changing
/// hands seamless: a change of speed, taking over from a script and handing
/// back to it are all the same operation, a cut a moment ahead of the playhead
/// where one list of actions stops and another carries on from the position the
/// first had reached.
class ManualMotion {
  ManualMotion({this.rate = 1.0, ManualDrift? drift, int firstStroke = 0})
    : assert(rate > 0),
      _drift = drift ?? ManualDrift(),
      _nextStroke = firstStroke;

  final ManualDrift _drift;

  /// Timeline milliseconds per real one. A stream taken over from a video at
  /// 0.75x keeps running at that rate, so its strokes are laid out to match.
  final double rate;

  /// Point budget for one [extendTo]. Always finish a stroke and its hold.
  static const int maxStrokes = 50;

  /// How far behind the playhead a cut keeps the path it came from, in real
  /// milliseconds. The device's clock is only known to within a command's delay,
  /// and a device a little behind must not find itself before the first point.
  static const int _keepBehindMs = 200;

  /// Closer to the end of the zone than this counts as having arrived.
  static const int _arrivalTolerance = 2;

  /// While rejoining a script, how finely the meeting point is searched for.
  static const int _rejoinStepMs = 50;

  List<FunscriptAction> _points = [];
  bool _upward = true;

  /// The number of the next stroke, for its place in the drift, and when those
  /// that are planned end.
  int _nextStroke;
  final List<int> _strokeEnds = [];

  List<FunscriptAction> get points => _points;

  /// How the strokes go on after [points].
  ({int stroke, bool upward}) get next =>
      (stroke: _nextStroke, upward: _upward);

  /// The number of the stroke that is under way at [now].
  int strokeAt(int now) =>
      _nextStroke - _strokeEnds.where((end) => end > now).length;

  /// Where [actions] are at [at], in 0-100 positions. Holds the first and last
  /// position outside the list.
  static double positionAt(List<FunscriptAction> actions, num at) {
    if (actions.isEmpty) return 0;
    final next = _firstAtOrAfter(actions, at);
    if (next == 0) return actions.first.pos.toDouble();
    if (next == actions.length) return actions.last.pos.toDouble();
    final a = actions[next - 1];
    final b = actions[next];
    return a.pos + (b.pos - a.pos) * (at - a.at) / (b.at - a.at);
  }

  static int _firstAtOrAfter(List<FunscriptAction> actions, num at) =>
      lowerBound(actions, FunscriptAction(at: at.ceil(), pos: 0));

  /// The stretch of [actions] a device at [now] still needs to reach [cut],
  /// ending in a point on their path at exactly [cut].
  ///
  /// Starts with the point the device is already coming from. Without it, the
  /// playhead would sit before the first point of the replaced buffer.
  static List<FunscriptAction> leadIn(
    List<FunscriptAction> actions,
    int now,
    int cut, {
    double rate = 1.0,
  }) {
    FunscriptAction on(int at) =>
        FunscriptAction(at: at, pos: positionAt(actions, at).round());

    var from = _firstAtOrAfter(actions, now - _keepBehindMs * rate);
    if (from > 0) from -= 1;
    return [
      // The device takes no negative times.
      if (actions.isNotEmpty && actions[from].at < 0 && cut > 0) on(0),
      for (var i = from; i < actions.length && actions[i].at < cut; i++)
        if (actions[i].at >= 0) actions[i],
      on(cut),
    ];
  }

  /// Begins at the start of the timeline from [position], after holding there
  /// for [holdMs]. Sets off for the farther end unless told where to go.
  void start(int position, {int holdMs = 0, bool? upward}) {
    _points = [
      FunscriptAction(at: 0, pos: position),
      if (holdMs > 0) FunscriptAction(at: holdMs, pos: position),
    ];
    _upward = upward ?? position < 50;
    _strokeEnds.clear();
  }

  /// Continues at [cut] from wherever [actions] have the device by then, in the
  /// direction it is already moving.
  void continueFrom(List<FunscriptAction> actions, int now, int cut) {
    if (identical(actions, _points)) {
      // The strokes cut off are planned anew, in the same place in the drift.
      final undone = _nextStroke - strokeAt(cut);
      if (undone.isOdd) _upward = !_upward;
      _nextStroke -= undone;
      _strokeEnds.removeWhere((end) => end > cut);
    } else {
      final position = positionAt(actions, cut);
      final next = _firstAtOrAfter(actions, cut + 1);
      final heading = next < actions.length ? actions[next].pos - position : 0;
      _upward = heading == 0 ? position < 50 : heading > 0;
      _strokeEnds.clear();
    }
    _points = leadIn(actions, now, cut, rate: rate);
  }

  /// Appends strokes until the timeline reaches [until], and returns the new
  /// ones.
  List<FunscriptAction> extendTo(int until, ManualStroke stroke) {
    final added = <FunscriptAction>[];
    while (_points.last.at < until && added.length < maxStrokes) {
      final last = _points.last;
      var target = _targetOf(stroke);
      // At or beyond the end it was heading for, so this stroke turns around.
      final arrived = _upward
          ? last.pos >= target - _arrivalTolerance
          : last.pos <= target + _arrivalTolerance;
      if (arrived) {
        _turn();
        target = _targetOf(stroke);
      }
      final distance = (target - last.pos).abs();
      final seconds = stroke.secondsOf(
        _nextStroke,
        _drift,
        distance,
        upward: _upward,
      );
      final holdMs = stroke.holdMsOf(_nextStroke, _drift, upper: _upward);
      final steps = stroke.smoothReversals ? _easeSteps(distance, seconds) : 1;
      final first = added.length;
      if (first + steps + (holdMs > 0 ? 1 : 0) > maxStrokes) break;
      _appendMove(added, last, target, seconds, steps, stroke.speedLimit);
      if (holdMs > 0) {
        added.add(
          FunscriptAction(
            at: added.last.at + (holdMs * rate).ceil(),
            pos: target,
          ),
        );
      }
      _points.addAll(added.skip(first));
      _strokeEnds.add(_points.last.at);
      _turn();
    }
    return added;
  }

  /// Aim for 40 ms between commands, with at most seven segments. A short
  /// move after a cut may lack enough distinct positions for an eased turn.
  static int _easeSteps(int distance, double seconds) {
    final available = sqrt(distance).floor();
    return available < 3
        ? 1
        : min((seconds * 25).floor().clamp(3, 7), available);
  }

  /// Only the endpoint counts as a reversal for drift, replanning and holds.
  void _appendMove(
    List<FunscriptAction> added,
    FunscriptAction start,
    int target,
    double seconds,
    int steps,
    double speedLimit,
  ) {
    final delta = target - start.pos;
    final duration = seconds * 1000 * rate;
    if (steps == 1) {
      added.add(FunscriptAction(at: start.at + duration.ceil(), pos: target));
      return;
    }

    var previous = start;
    for (var i = 1; i <= steps; i++) {
      final t = i / steps;
      final fraction = t * t * (3 - 2 * t);
      final pos = start.pos + (delta * fraction).round();
      // Rounding a position can otherwise push a segment over the slew limit.
      final minimum = (pos - previous.pos).abs() * 1000 * rate / speedLimit;
      final at = max(
        start.at + (duration * t).ceil(),
        previous.at + minimum.ceil(),
      );
      previous = FunscriptAction(at: at, pos: pos);
      added.add(previous);
    }
  }

  void _turn() {
    _upward = !_upward;
    _nextStroke += 1;
  }

  /// The end the next stroke goes to, which drifts short of the zone's when the
  /// strokes are to vary in length.
  int _targetOf(ManualStroke stroke) {
    final width = stroke.high - stroke.low;
    final most = ManualStroke.maxShortfall(width, stroke.lengthVariation);
    final shortfall = most * _drift.shortfallOf(_nextStroke, upward: _upward);
    return _upward
        ? (stroke.high - shortfall).round()
        : (stroke.low + shortfall).round();
  }

  /// Drops points a device at [now] has long passed.
  void forgetBefore(int now) {
    final first = _firstAtOrAfter(_points, now - _keepBehindMs * rate) - 1;
    if (first > 0) _points.removeRange(0, first);
    _strokeEnds.removeWhere((end) => end <= now);
  }

  /// The way back from [actions] onto [script], cutting over at [cut].
  ///
  /// The two are rarely in the same place, so the points end where the script
  /// can be met without moving faster than [maxSpeed]. The script takes over
  /// with its first action after `resumeAfter`.
  static ({List<FunscriptAction> points, int resumeAfter}) rejoin({
    required List<FunscriptAction> actions,
    required List<FunscriptAction> script,
    required int now,
    required int cut,
    required double rate,
    required double maxSpeed,
  }) {
    final points = leadIn(actions, now, cut, rate: rate);
    final from = points.last.pos;
    var realMs = 0;
    int meetAt;
    double position;
    do {
      realMs += _rejoinStepMs;
      meetAt = cut + (realMs * rate).round();
      position = positionAt(script, meetAt);
    } while ((position - from).abs() > maxSpeed * realMs / 1000);
    points.add(FunscriptAction(at: meetAt, pos: position.round()));
    return (points: points, resumeAfter: meetAt);
  }

  /// How fast [script] has been moving over the last few seconds before [now],
  /// in positions per second of real time, or null when it has been still.
  static double? recentSpeed(
    List<FunscriptAction> script,
    int now,
    double rate,
  ) {
    const windowMs = 4000;
    final from = now - windowMs * rate;
    var distance = 0.0;
    var movingMs = 0.0;
    var i = _firstAtOrAfter(script, from);
    if (i == 0) i = 1;
    for (; i < script.length && script[i - 1].at < now; i++) {
      final a = script[i - 1];
      final b = script[i];
      // Only the part of the move inside the window counts.
      final start = a.at < from ? from : a.at.toDouble();
      final end = b.at > now ? now.toDouble() : b.at.toDouble();
      final share = (end - start) / (b.at - a.at);
      final travel = (b.pos - a.pos).abs() * share;
      final ms = (end - start) / rate;
      if (ms <= 0) continue;
      // A creep or a hold is a rest between strokes, not a slow stroke.
      if (travel / ms * 1000 < ManualControl.minSpeed / 2) continue;
      distance += travel;
      movingMs += ms;
    }
    // Too little motion to call it a rhythm.
    if (distance < 20 || movingMs == 0) return null;
    return distance / movingMs * 1000;
  }
}
