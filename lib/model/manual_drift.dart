import 'dart:math';

/// How manual strokes come to differ from one another: not by chance from one
/// to the next, but drifting there and back over several, which feels like a
/// rhythm that changes rather than one that stumbles.
///
/// Every stroke, up or down, has a number, and asking for the same one again
/// gives the same answer. So the graph can show strokes that have yet to be
/// planned, and strokes that are planned anew turn out as they would have.
class ManualDrift {
  ManualDrift([Random? random]) : this._(random ?? Random());

  ManualDrift._(Random random)
    : _high = _Wave(random),
      _low = _Wave(random),
      _pace = _Wave(random);

  final _Wave _high;
  final _Wave _low;
  final _Wave _pace;

  /// How far the zone closes in from either end, in shares that add up to no
  /// more than 1.
  ({double high, double low}) shortfallOf(int stroke) {
    final high = _high.at(stroke);
    final low = _low.at(stroke);
    final scale = 1 / max(1, high + low);
    return (high: high * scale, low: low * scale);
  }

  /// From -1 for the slowest to 1 for the quickest.
  double paceOf(int stroke) => 2 * _pace.at(stroke) - 1;
}

/// Swings between 0 and 1, never quite as far or as long as the time before.
class _Wave {
  _Wave(this._random) : _up = _random.nextBool() {
    _add(-_random.nextInt(_shortest));
  }

  /// Up and down strokes from one turn to the next, which makes six to ten
  /// full strokes there and back.
  static const int _shortest = 6;
  static const int _longest = 10;

  /// How far short of either extreme a turn may stay.
  static const double _spread = 0.3;

  final Random _random;
  bool _up;
  final List<({int stroke, double value})> _turns = [];

  void _add(int stroke) {
    final short = _random.nextDouble() * _spread;
    _turns.add((stroke: stroke, value: _up ? 1 - short : short));
    _up = !_up;
  }

  double at(int stroke) {
    while (_turns.last.stroke <= stroke) {
      _add(
        _turns.last.stroke +
            _shortest +
            _random.nextInt(_longest - _shortest + 1),
      );
    }
    // Nearly always among the last few.
    final from = _turns.lastIndexWhere((turn) => turn.stroke <= stroke);
    final a = _turns[from];
    final b = _turns[from + 1];
    final t = (stroke - a.stroke) / (b.stroke - a.stroke);
    return a.value + (b.value - a.value) * (1 - cos(pi * t)) / 2;
  }
}
