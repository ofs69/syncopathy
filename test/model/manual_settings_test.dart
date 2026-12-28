import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/model/json/manual_settings.dart';
import 'package:syncopathy/model/json/settings.dart';

void main() {
  test('strokes and presets survive being stored', () {
    const strokes = ManualSettings(
      speedPercent: 40,
      zoneLow: 10,
      smoothReversals: true,
      balance: -80,
      holdVariation: 150,
    );
    final stored = jsonEncode(
      Settings(
        manual: strokes,
        manualPresets: const [
          ManualPreset(id: 'a', name: 'Slow', settings: strokes),
        ],
        manualPresetId: 'a',
      ).toJson(),
    );
    final loaded = Settings.fromJson(
      jsonDecode(stored) as Map<String, dynamic>,
    );
    expect(loaded.manual, strokes);
    expect(loaded.manualPresets.single.name, 'Slow');
    expect(loaded.manualPresets.single.settings, strokes);
    expect(loaded.manualPresetId, 'a');
    // Settings stored before there were any.
    expect(Settings.fromJson({}).manual, const ManualSettings());
    expect(
      ManualSettings.fromJson({'speedPercent': 40}).smoothReversals,
      isFalse,
    );
  });
}
