import 'package:json_annotation/json_annotation.dart';
import 'package:syncopathy/model/manual_control.dart';

part 'manual_settings.g.dart';

/// Everything about how manual strokes feel.
@JsonSerializable()
class ManualSettings {
  const ManualSettings({
    this.speedPercent = ManualControl.defaultSpeedPercent,
    this.zoneLow = 0,
    this.zoneHigh = 100,
    this.smoothReversals = false,
    this.balance = 0,
    this.holdLowMs = 0,
    this.holdHighMs = 0,
    this.lengthVariation = 0,
    this.paceVariation = 0,
    this.balanceVariation = 0,
    this.holdVariation = 0,
  });

  factory ManualSettings.fromJson(Map<String, dynamic> json) =>
      _$ManualSettingsFromJson(json);

  final int speedPercent;
  final int zoneLow;
  final int zoneHigh;
  final bool smoothReversals;
  final int balance;
  final int holdLowMs;
  final int holdHighMs;
  final int lengthVariation;
  final int paceVariation;
  final int balanceVariation;
  final int holdVariation;

  Map<String, dynamic> toJson() => _$ManualSettingsToJson(this);

  Object get _values => (
    speedPercent,
    zoneLow,
    zoneHigh,
    smoothReversals,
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
      other is ManualSettings && other._values == _values;

  @override
  int get hashCode => _values.hashCode;

  @override
  String toString() => 'ManualSettings$_values';
}

/// Strokes the user has saved under a name.
@JsonSerializable(explicitToJson: true)
class ManualPreset {
  const ManualPreset({
    required this.id,
    required this.name,
    required this.settings,
  });

  factory ManualPreset.fromJson(Map<String, dynamic> json) =>
      _$ManualPresetFromJson(json);

  final String id;
  final String name;
  final ManualSettings settings;

  Map<String, dynamic> toJson() => _$ManualPresetToJson(this);
}
