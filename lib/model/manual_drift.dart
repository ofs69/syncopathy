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
      _pace = _Wave(random),
      _balance = _Wave(random),
      _holdHigh = _Wave(random),
      _holdLow = _Wave(random);

  final _Wave _high;
  final _Wave _low;
  final _Wave _pace;
  final _Wave _balance;
  final _Wave _holdHigh;
  final _Wave _holdLow;

  /// How far short of the end of the zone a stroke stops, from 0 to 1. For one
  /// stroke and the next, which goes the other way, that adds up to no more
  /// than 1, so the two ends never meet.
  double shortfallOf(int stroke, {required bool upward}) {
    final (own, other) = upward ? (_high, _low) : (_low, _high);
    final shortfall = own.at(stroke);
    final most = max(other.at(stroke - 1), other.at(stroke + 1));
    return shortfall / max(1, shortfall + most);
  }

  /// From -1 for the slowest to 1 for the quickest.
  double paceOf(int stroke) => _pace.around(stroke);

  /// From -1 for the most time spent on the way down to 1 for the way up.
  double balanceOf(int stroke) => _balance.around(stroke);

  /// From -1 for the shortest rest after a stroke to 1 for the longest.
  double holdOf(int stroke, {required bool upper}) =>
      (upper ? _holdHigh : _holdLow).around(stroke);
}

/// Swings between 0 and 1, never quite as far or as long as the time before.
class _Wave {
  _Wave(this._random) : _up = _random.nextBool() {
    // The first stroke is 0, and looks back at the one before it.
    _add(-1 - _random.nextInt(_shortest));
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

  /// The same swing, between -1 and 1.
  double around(int stroke) => 2 * at(stroke) - 1;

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
