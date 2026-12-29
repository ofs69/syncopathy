import 'dart:math';

import 'package:signals/signals.dart';
import 'package:syncopathy/model/json/manual_settings.dart';
import 'package:syncopathy/model/manual_drift.dart';
import 'package:syncopathy/model/manual_presets.dart';
import 'package:syncopathy/model/manual_trace.dart';
import 'package:syncopathy/funscript_algo.dart';

/// Where the device's motion comes from.
enum MotionSource {
  /// The funscript of the open media, on the media's clock.
  script,

  /// Up-and-down strokes the user steers by hand, on a clock of their own.
  manual,
}

/// What is commanding the device right now: the chosen [MotionSource], unless
/// Home Mode has parked the device over the top of it.
enum DeviceDriver { script, manual, home }

enum ManualSpeedLimit { slew, motor }

/// The strokes manual control asks for, in the same 0-100 positions a processed
/// funscript uses.
class ManualStroke {
  const ManualStroke({
    required this.low,
    required this.high,
    required this.speed,
    this.smoothReversals = false,
    this.speedLimit = ManualControl.maxSpeed,
    this.balance = 0,
    this.holdLowMs = 0,
    this.holdHighMs = 0,
    this.lengthVariation = 0,
    this.paceVariation = 0,
    this.balanceVariation = 0,
    this.holdVariation = 0,
  }) : assert(low < high),
       assert(speed > 0),
       assert(balance > -1 && balance < 1),
       assert(lengthVariation >= 0 && lengthVariation <= maxVariation),
       assert(paceVariation >= 0 && paceVariation <= maxVariation),
       assert(balanceVariation >= 0 && balanceVariation <= maxVariation),
       assert(holdVariation >= 0 && holdVariation <= maxVariation);

  final int low;
  final int high;

  /// Manual depth is relative to the device's configured stroke range.
  static int devicePosition(int depth, int min, int max) =>
      (min + depth * (max - min) / 100).round();

  /// Positions per second, averaged over the way up and the way down.
  final double speed;
  final bool smoothReversals;

  /// What neither way may exceed, whatever the [balance] and [paceVariation]
  /// ask.
  final double speedLimit;

  /// How unevenly the time is shared: above 0 the way up is the slower one,
  /// below 0 the way down.
  final double balance;

  /// How long to rest at either end.
  final int holdLowMs;
  final int holdHighMs;

  /// How far the strokes drift in length, in pace, in [balance] and in their
  /// rests, from 0 to [maxVariation].
  static const double maxVariation = ManualControl.maxVariationPercent / 100;
  final double lengthVariation;
  final double paceVariation;
  final double balanceVariation;
  final double holdVariation;

  /// Preserve the original scale through 100%. Above it, use the remaining
  /// room down to the minimum stroke width.
  static double maxShortfall(int width, double variation) {
    final available = max(0, width - ManualControl.minZoneWidth).toDouble();
    final normal = min(width * 0.8, available);
    if (variation <= 1) return normal * variation;
    return normal + (available - normal) * (variation - 1) / (maxVariation - 1);
  }

  /// How much slower or quicker a stroke can be at 100% variation.
  static const double maxPaceChange = 0.6;

  /// How long to rest after [stroke] in the [drift].
  int holdMsOf(int stroke, ManualDrift drift, {required bool upper}) {
    final holdMs = upper ? holdHighMs : holdLowMs;
    final change = holdVariation * drift.holdOf(stroke, upper: upper);
    return (holdMs * max(0, 1 + change)).round();
  }

  /// How long [stroke] in the [drift] takes to travel [distance].
  double secondsOf(
    int stroke,
    ManualDrift drift,
    num distance, {
    required bool upward,
  }) {
    const most = ManualControl.maxBalance / 100;
    return secondsFor(
      distance,
      upward: upward,
      pace: 1 + paceVariation * maxPaceChange * drift.paceOf(stroke),
      balance: (balance + balanceVariation * most * drift.balanceOf(stroke))
          .clamp(-most, most),
    );
  }

  /// For cubic easing 3t² - 2t³, peak speed is 1.5 times the average and
  /// peak acceleration is 6 times distance divided by duration squared.
  ({double slew, double motor}) _minimumTimes(double distance) {
    if (smoothReversals) {
      return (
        slew: 1.5 * distance / speedLimit,
        motor: max(
          1.5 * distance / FunscriptAlgorithms.maxSpeed,
          sqrt(6 * distance / FunscriptAlgorithms.acceleration),
        ),
      );
    }
    return (
      slew: distance / speedLimit,
      motor: FunscriptAlgorithms.kinematicMinTime(distance),
    );
  }

  /// How long the device needs to travel [distance]. Never less than the motor
  /// can do, so the rhythm shown is the rhythm felt.
  double secondsFor(
    num distance, {
    required bool upward,
    double pace = 1,
    double? balance,
  }) {
    balance ??= this.balance;
    final minimum = _minimumTimes(distance.toDouble());
    return [
      distance /
          max(speed * pace, min(speed, ManualControl.minSpeed)) *
          (upward ? 1 + balance : 1 - balance),
      minimum.slew,
      minimum.motor,
    ].reduce(max);
  }

  /// What slows the quicker leg of the displayed rhythm, before random variation.
  /// [requestedSpeed] is the slider speed before the slew limit was applied.
  ManualSpeedLimit? limitingFactor(double requestedSpeed) {
    final distance = (high - low).toDouble();
    final requestedTime = distance / requestedSpeed * (1 - balance.abs());
    final minimum = _minimumTimes(distance);
    if (requestedTime >= max(minimum.slew, minimum.motor)) return null;
    return minimum.slew > minimum.motor
        ? ManualSpeedLimit.slew
        : ManualSpeedLimit.motor;
  }

  /// Full up-and-down strokes per minute.
  double get strokesPerMinute {
    final distance = high - low;
    return 60 /
        (secondsFor(distance, upward: true) +
            secondsFor(distance, upward: false) +
            (holdLowMs + holdHighMs) / 1000);
  }

  Object get _values => (
    low,
    high,
    speed,
    smoothReversals,
    speedLimit,
    balance,
    holdLowMs,
    holdHighMs,
    lengthVariation,
    paceVariation,
    balanceVariation,
    holdVariation,
  );

  @override
  bool operator ==(Object other) =>
      other is ManualStroke && other._values == _values;

  @override
  int get hashCode => _values.hashCode;

  @override
  String toString() => 'ManualStroke$_values';
}

/// The state behind the manual control panel, the Manual tab, the shortcuts and
/// the device backends.
///
/// How the strokes feel is stored with the settings. Whether they are being
/// made is not: neither a restart nor a reconnect may set the device moving, so
/// [source] and [running] live for the session only, and [running] is cleared
/// whenever the connection is lost.
class ManualControl {
  /// The slowest motion the motor can sustain and the fastest manual control
  /// asks for, in positions per second: the ends of the speed slider.
  static const double minSpeed = FunscriptAlgorithms.minSpeed;
  static const double maxSpeed = FunscriptAlgorithms.maxSpeed;

  /// Narrower than this is a buzz rather than a stroke.
  static const int minZoneWidth = 10;

  /// How far one key press moves the speed or the zone.
  static const int step = 5;

  static const int defaultSpeedPercent = 20;

  /// Bounds of [balance]: the slow way gets up to nine times as long as the
  /// quick one. Further than that the motor could not keep up at any speed
  /// worth having.
  static const int maxBalance = 80;
  static const int maxHoldMs = 1000;
  static const int maxVariationPercent = 150;

  final Signal<MotionSource> source = signal(MotionSource.script);

  /// Whether the strokes are being made without a device, to be seen in the
  /// graph. Kept apart from [running], so that a device that connects does not
  /// find itself being moved.
  final Signal<bool> rehearsing = signal(false);

  /// Whether strokes are being made, with a device or without.
  late final ReadonlySignal<bool> moving = computed(
    () => running.value || rehearsing.value,
  );

  /// Whether manual strokes are being sent. Only meaningful while [active].
  final Signal<bool> running = signal(false);

  /// Position of the speed slider, 0-100.
  final Signal<int> speedPercent = signal(defaultSpeedPercent);

  /// The part of the stroke range to move in.
  final Signal<({int low, int high})> zone = signal((low: 0, high: 100));

  /// How the time is shared between the two ways, in percent: above 0 the way up
  /// is slower, below 0 the way down.
  final Signal<int> balance = signal(0);
  final Signal<bool> smoothReversals = signal(false);

  /// How long to rest at either end of the zone, in milliseconds.
  final Signal<int> holdLowMs = signal(0);
  final Signal<int> holdHighMs = signal(0);

  /// How much strokes vary in length, in pace, in [balance] and in their rests,
  /// 0–[maxVariationPercent].
  final Signal<int> lengthVariation = signal(0);
  final Signal<int> paceVariation = signal(0);
  final Signal<int> balanceVariation = signal(0);
  final Signal<int> holdVariation = signal(0);

  /// All of the above.
  late final ReadonlySignal<ManualSettings> settings = computed(() {
    final (:low, :high) = zone.value;
    return ManualSettings(
      speedPercent: speedPercent.value,
      zoneLow: low,
      zoneHigh: high,
      smoothReversals: smoothReversals.value,
      balance: balance.value,
      holdLowMs: holdLowMs.value,
      holdHighMs: holdHighMs.value,
      lengthVariation: lengthVariation.value,
      paceVariation: paceVariation.value,
      balanceVariation: balanceVariation.value,
      holdVariation: holdVariation.value,
    );
  });

  /// Changes everything at once, which the device takes as a single change.
  void apply(ManualSettings settings) => batch(() {
    setSpeedPercent(settings.speedPercent);
    setZone(settings.zoneLow, settings.zoneHigh);
    smoothReversals.value = settings.smoothReversals;
    balance.value = settings.balance.clamp(-maxBalance, maxBalance);
    holdLowMs.value = settings.holdLowMs.clamp(0, maxHoldMs);
    holdHighMs.value = settings.holdHighMs.clamp(0, maxHoldMs);
    lengthVariation.value = settings.lengthVariation.clamp(
      0,
      maxVariationPercent,
    );
    paceVariation.value = settings.paceVariation.clamp(0, maxVariationPercent);
    balanceVariation.value = settings.balanceVariation.clamp(
      0,
      maxVariationPercent,
    );
    holdVariation.value = settings.holdVariation.clamp(0, maxVariationPercent);
  });

  late final ManualPresets presets = ManualPresets(this);

  /// Whether taking over from a playing script keeps its speed. Otherwise the
  /// strokes go straight to the speed that is set.
  final Signal<bool> matchScriptSpeed = signal(true);

  /// Whether opening another video hands the device back to the script.
  final Signal<bool> returnOnNewMedia = signal(false);

  /// The strokes as they are made, for the graph.
  final ManualTrace trace = ManualTrace();

  late final ReadonlySignal<bool> active = computed(
    () => source.value == MotionSource.manual,
  );

  static double speedAt(int percent) =>
      minSpeed + (maxSpeed - minSpeed) * percent / 100;

  void setSpeedPercent(int percent) =>
      speedPercent.value = percent.clamp(0, 100);

  /// Moves the slider to where it asks for [speed].
  void matchSpeed(double speed) => setSpeedPercent(
    ((speed - minSpeed) / (maxSpeed - minSpeed) * 100).round(),
  );

  /// Sets both ends of the zone. When they come closer than [minZoneWidth], the
  /// end that moved is the one that stops.
  void setZone(int low, int high) {
    final previous = zone.value;
    low = low.clamp(0, 100 - minZoneWidth);
    high = high.clamp(minZoneWidth, 100);
    if (high - low < minZoneWidth) {
      if (high == previous.high) {
        low = high - minZoneWidth;
      } else {
        high = low + minZoneWidth;
      }
    }
    zone.value = (low: low, high: high);
  }

  /// Slides the zone along the stroke range, keeping its width.
  void shiftZone(int offset) {
    final (:low, :high) = zone.value;
    final shift = offset.clamp(-low, 100 - high);
    zone.value = (low: low + shift, high: high + shift);
  }

  /// Back to plain, even strokes, leaving speed and zone as they are.
  void resetShape() => batch(() {
    smoothReversals.value = false;
    balance.value = 0;
    holdLowMs.value = 0;
    holdHighMs.value = 0;
  });

  /// Makes every stroke the same again.
  void resetVariation() => batch(() {
    lengthVariation.value = 0;
    paceVariation.value = 0;
    balanceVariation.value = 0;
    holdVariation.value = 0;
  });
}
