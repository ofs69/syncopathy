import 'dart:async';

import 'package:clock/clock.dart';
import 'package:syncopathy/helper/throttler.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/player/manual_motion.dart';

/// Sends manual strokes to a device that takes one move at a time, each as it
/// falls due. The device finishes the move it was given and then rests, so it
/// comes to a stop by itself when the app goes away.
class ManualCommandFeed {
  ManualCommandFeed({
    required this.move,
    required ManualStroke stroke,
    ManualMotion? motion,
  }) : _stroke = stroke,
       _motion = motion ?? ManualMotion();

  /// Sends the device to a 0-100 position over the given milliseconds.
  final void Function(int position, int durationMs) move;

  static const int _updateIntervalMs = 100;

  /// How long a device in an unknown place gets to reach the starting end.
  static const int _settleMs = 800;

  /// Shorter than this is no move but a jolt.
  static const int _shortestMoveMs = 20;

  final ManualMotion _motion;
  final Throttler _updates = Throttler(milliseconds: _updateIntervalMs);
  final Stopwatch _elapsed = clock.stopwatch()..start();
  ManualStroke _stroke;
  Timer? _next;

  int get nowMs => _elapsed.elapsedMilliseconds;

  List<FunscriptAction> get points => _motion.points;

  ({int stroke, bool upward}) get next => _motion.next;

  /// The number of the stroke under way.
  int get strokeNow => _motion.strokeAt(nowMs);

  /// Where the device is, 0-100.
  double get position => ManualMotion.positionAt(points, nowMs);

  /// Starts from a device at rest at [position], or at an unknown position.
  void start(int? position) {
    if (position == null) {
      _motion.start(_stroke.low, holdMs: _settleMs);
    } else {
      _motion.start(position);
    }
    _step();
  }

  /// Takes over from a script that is at [now] on its own clock.
  void takeOver(List<FunscriptAction> script, int now) {
    _motion.continueFrom(
      [
        for (final a in script)
          // The strokes before this one no longer matter, and neither does
          // anything the script would do after taking over.
          if ((a.at - now).abs() < 60000)
            FunscriptAction(at: a.at - now, pos: a.pos),
      ],
      0,
      0,
    );
    _step();
  }

  void update(ManualStroke stroke) {
    if (stroke == _stroke) return;
    _stroke = stroke;
    _updates.run(() {
      final now = nowMs;
      _motion.continueFrom(_motion.points, now, now);
      _step();
    });
  }

  /// Sends the move that is under way at this moment and waits for its end.
  void _step() {
    _next?.cancel();
    final now = nowMs;
    // A late timer goes on from the present instead of catching up.
    if (_motion.points.last.at < now - _settleMs) {
      _motion.continueFrom(_motion.points, now, now);
    }
    _motion
      ..forgetBefore(now)
      ..extendTo(now + _shortestMoveMs, _stroke);
    final target = _motion.points.firstWhere(
      (p) => p.at >= now + _shortestMoveMs,
    );
    move(target.pos, target.at - now);
    _next = Timer(Duration(milliseconds: target.at - now), _step);
  }

  void dispose() {
    _next?.cancel();
    _updates.dispose();
    _elapsed.stop();
  }
}
