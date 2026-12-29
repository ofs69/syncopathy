import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

/// Run each seed in its own widget tree. Replay a failure with
/// --dart-define=STRESS_SEED=42 --dart-define=STRESS_RUNS=1.
void stressWidgets(
  String name,
  Future<void> Function(WidgetStress stress) scenario,
) {
  const first = int.fromEnvironment('STRESS_SEED');
  const runs = int.fromEnvironment('STRESS_RUNS', defaultValue: 3);
  if (runs < 1) throw ArgumentError('STRESS_RUNS must be positive');
  for (var seed = first; seed < first + runs; seed++) {
    testWidgets('$name (seed $seed)', (tester) async {
      await scenario(WidgetStress(tester, seed));
    });
  }
}

/// Use Flutter's virtual clock. Always paint the change before advancing
/// time, otherwise two actions can collapse into a single build.
class WidgetStress {
  WidgetStress(this.tester, int seed) : random = Random(seed);

  final WidgetTester tester;
  final Random random;

  // Mix short bursts with delays around animation boundaries and long gaps.
  int nextDelay(int fadeMs) => switch (random.nextInt(8)) {
    0 => 0,
    1 => 16,
    2 => fadeMs - 1,
    3 => fadeMs,
    4 => random.nextInt(1001),
    _ => 1 + random.nextInt(80),
  };

  Future<void> step(
    String label,
    FutureOr<void> Function() action, {
    required int waitMs,
  }) async {
    printOnFailure(label);
    await action();
    await tester.pump();
    expect(tester.takeException(), isNull, reason: label);
    if (waitMs > 0) {
      await elapse(waitMs);
    }
  }

  Future<void> elapse(int ms) async {
    printOnFailure('+${ms}ms');
    await tester.pump(Duration(milliseconds: ms));
    expect(tester.takeException(), isNull, reason: 'after ${ms}ms');
  }
}
