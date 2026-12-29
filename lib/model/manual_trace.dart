import 'package:clock/clock.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_drift.dart';

/// The path of a device that went back to following its script: manual strokes,
/// then the way over to the script, all in script time. The script itself goes
/// on with its first action after [resumeAfter].
typedef ManualHandover = ({
  int at,
  List<FunscriptAction> path,
  int resumeAfter,
});

/// What manual control has the device do, recorded for the graph: the last few
/// seconds and the strokes that are planned.
///
/// Runs on a clock of its own that stands still while the device does. The
/// video's would not do, because manual strokes go on while it is paused.
class ManualTrace {
  /// How much of the past is kept. Has to fill the left half of the graph at
  /// its widest.
  static const int _keepMs = 6000;

  final Stopwatch _elapsed = clock.stopwatch();

  /// Positions on this clock. Always a new list, so it can be compared by
  /// identity.
  final Signal<List<FunscriptAction>> points = signal(const []);

  /// Whether the strokes are being made, and the clock is running.
  final Signal<bool> running = signal(false);

  /// Set for the graph of a script that has just taken over again.
  final Signal<ManualHandover?> handover = signal(null);

  /// Outlives the strokes, so they do not begin the same way at every start.
  final ManualDrift drift = ManualDrift();

  /// How the strokes go on after [points]. The way is open while they stand
  /// still.
  ({int stroke, bool? upward}) get next => _next;
  ({int stroke, bool? upward}) _next = (stroke: 0, upward: null);

  int get nowMs => _elapsed.elapsedMilliseconds;

  /// Forgets the strokes made earlier.
  void clear() {
    _elapsed.stop();
    _next = (stroke: _next.stroke, upward: null);
    batch(() {
      points.value = const [];
      running.value = false;
      handover.value = null;
    });
  }

  /// Puts the last seconds of a [script] that is at [now] in front of the
  /// strokes that take over from it.
  void takeOver(List<FunscriptAction> script, int now, double rate) {
    clear();
    points.value = _mapped(
      [
        for (final a in script)
          if (a.at < now && a.at >= now - 2 * _keepMs * rate) a,
      ],
      now,
      rate,
    );
  }

  /// Records [plan], which is at [now] on a clock running at [rate], as the way
  /// from here on, with the strokes after it going on as in [next].
  void plan(
    List<FunscriptAction> plan,
    int now,
    double rate, {
    required ({int stroke, bool upward}) next,
  }) {
    _next = next;
    final here = nowMs;
    _elapsed.start();
    final points = <FunscriptAction>[
      for (final a in this.points.value)
        if (a.at < here) a,
    ];
    // Up to here the new plan is the path that led here, which is known.
    for (final a in _mapped(plan, now, rate)) {
      final isNew = points.isEmpty || a.at >= here && a.at > points.last.at;
      if (isNew) points.add(a);
    }
    final old = points.lastIndexWhere((a) => a.at < here - _keepMs);
    batch(() {
      this.points.value = old > 0 ? points.sublist(old) : points;
      running.value = true;
    });
  }

  /// The device has come to rest at [position], in the middle of [stroke] if
  /// that is known.
  void stop(num position, {int? stroke}) {
    _elapsed.stop();
    _next = (stroke: stroke ?? _next.stroke, upward: null);
    final here = nowMs;
    batch(() {
      points.value = [
        for (final a in points.value)
          if (a.at < here) a,
        FunscriptAction(at: here, pos: position.round()),
      ];
      running.value = false;
    });
  }

  /// The script, now at [now], takes over by way of [path].
  void handBack({
    required int now,
    required double rate,
    required List<FunscriptAction> path,
    required int resumeAfter,
  }) {
    final here = nowMs;
    final before = [
      for (final a in points.value)
        FunscriptAction(at: now + ((a.at - here) * rate).round(), pos: a.pos),
    ];
    handover.value = (
      at: now,
      path: [
        for (final a in before)
          if (a.at <= now) a,
        for (final a in path)
          if (a.at > now) a,
      ],
      resumeAfter: resumeAfter,
    );
  }

  List<FunscriptAction> _mapped(
    List<FunscriptAction> actions,
    int now,
    double rate,
  ) => [
    for (final a in actions)
      FunscriptAction(at: nowMs + ((a.at - now) / rate).round(), pos: a.pos),
  ];
}
