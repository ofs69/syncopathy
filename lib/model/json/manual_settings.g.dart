// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'manual_settings.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ManualSettings _$ManualSettingsFromJson(Map<String, dynamic> json) =>
    ManualSettings(
      speedPercent:
          (json['speedPercent'] as num?)?.toInt() ??
          ManualControl.defaultSpeedPercent,
      zoneLow: (json['zoneLow'] as num?)?.toInt() ?? 0,
      zoneHigh: (json['zoneHigh'] as num?)?.toInt() ?? 100,
      smoothReversals: json['smoothReversals'] as bool? ?? false,
      balance: (json['balance'] as num?)?.toInt() ?? 0,
      holdLowMs: (json['holdLowMs'] as num?)?.toInt() ?? 0,
      holdHighMs: (json['holdHighMs'] as num?)?.toInt() ?? 0,
      lengthVariation: (json['lengthVariation'] as num?)?.toInt() ?? 0,
      paceVariation: (json['paceVariation'] as num?)?.toInt() ?? 0,
      balanceVariation: (json['balanceVariation'] as num?)?.toInt() ?? 0,
      holdVariation: (json['holdVariation'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$ManualSettingsToJson(ManualSettings instance) =>
    <String, dynamic>{
      'speedPercent': instance.speedPercent,
      'zoneLow': instance.zoneLow,
      'zoneHigh': instance.zoneHigh,
      'smoothReversals': instance.smoothReversals,
      'balance': instance.balance,
      'holdLowMs': instance.holdLowMs,
      'holdHighMs': instance.holdHighMs,
      'lengthVariation': instance.lengthVariation,
      'paceVariation': instance.paceVariation,
      'balanceVariation': instance.balanceVariation,
      'holdVariation': instance.holdVariation,
    };

ManualPreset _$ManualPresetFromJson(Map<String, dynamic> json) => ManualPreset(
  id: json['id'] as String,
  name: json['name'] as String,
  settings: ManualSettings.fromJson(json['settings'] as Map<String, dynamic>),
);

Map<String, dynamic> _$ManualPresetToJson(ManualPreset instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'settings': instance.settings.toJson(),
    };
