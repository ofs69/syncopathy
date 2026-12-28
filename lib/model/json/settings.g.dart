// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'settings.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Settings _$SettingsFromJson(Map<String, dynamic> json) => Settings(
  min: (json['min'] as num?)?.toInt() ?? 0,
  max: (json['max'] as num?)?.toInt() ?? 100,
  offsetMs: (json['offsetMs'] as num?)?.toInt() ?? 0,
  mediaPaths:
      (json['mediaPaths'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  slewMaxRateOfChange: (json['slewMaxRateOfChange'] as num?)?.toDouble() ?? 400,
  rdpEpsilon: (json['rdpEpsilon'] as num?)?.toDouble() ?? 7,
  remapFullRange: json['remapFullRange'] as bool? ?? true,
  skipToAction: json['skipToAction'] as bool? ?? true,
  embeddedVideoPlayer: json['embeddedVideoPlayer'] as bool? ?? false,
  autoSwitchToVideoPlayerTab:
      json['autoSwitchToVideoPlayerTab'] as bool? ?? false,
  invert: json['invert'] as bool? ?? false,
  playerBackendType:
      $enumDecodeNullable(
        _$PlayerBackendTypeEnumMap,
        json['playerBackendType'],
        unknownValue: PlayerBackendType.handyStrokerStreamingBluetooth,
      ) ??
      PlayerBackendType.handyStrokerStreamingBluetooth,
  autoReconnect: json['autoReconnect'] as bool? ?? false,
  autoHomeOnPause: json['autoHomeOnPause'] as bool? ?? false,
  homeMoveDurationMs:
      (json['homeMoveDurationMs'] as num?)?.toInt() ??
      HomeTarget.defaultMoveDurationMs,
  manual: json['manual'] == null
      ? const ManualSettings()
      : ManualSettings.fromJson(json['manual'] as Map<String, dynamic>),
  manualPresets:
      (json['manualPresets'] as List<dynamic>?)
          ?.map((e) => ManualPreset.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  manualPresetId: json['manualPresetId'] as String?,
  manualMatchScriptSpeed: json['manualMatchScriptSpeed'] as bool? ?? true,
  manualReturnOnNewMedia: json['manualReturnOnNewMedia'] as bool? ?? false,
  funscriptGraphEnabled: json['funscriptGraphEnabled'] as bool? ?? true,
  hwdecMode: $enumDecodeNullable(
    _$HwdecModeEnumMap,
    json['hwdecMode'],
    unknownValue: HwdecMode.autoCopy,
  ),
  customShortcuts:
      (json['customShortcuts'] as Map<String, dynamic>?)?.map(
        (k, e) =>
            MapEntry(k, ShortcutBinding.fromJson(e as Map<String, dynamic>)),
      ) ??
      const {},
  hereSphereEnabled: json['hereSphereEnabled'] as bool? ?? false,
  hereSpherePort: (json['hereSpherePort'] as num?)?.toInt() ?? 9678,
  hereSphereBindAddress: json['hereSphereBindAddress'] as String? ?? '0.0.0.0',
  hereSphereDeviceOwner:
      $enumDecodeNullable(
        _$HereSphereDeviceOwnerEnumMap,
        json['hereSphereDeviceOwner'],
        unknownValue: HereSphereDeviceOwner.syncopathy,
      ) ??
      HereSphereDeviceOwner.syncopathy,
  hereSphereTimestampHost:
      json['hereSphereTimestampHost'] as String? ?? '127.0.0.1',
  hereSphereTimestampPort:
      (json['hereSphereTimestampPort'] as num?)?.toInt() ?? 23554,
  hereSphereTimestampAutoDetect:
      json['hereSphereTimestampAutoDetect'] as bool? ?? true,
  hereSphereAllowRemoteControl:
      json['hereSphereAllowRemoteControl'] as bool? ?? false,
  hereSphereDecorateThumbnails:
      json['hereSphereDecorateThumbnails'] as bool? ?? true,
  hereSphereUsername: json['hereSphereUsername'] as String? ?? 'syncopathy',
  hereSpherePasswordHash: json['hereSpherePasswordHash'] as String? ?? '',
  videoFrameVrEnabled: json['videoFrameVrEnabled'] as bool? ?? false,
  videoFrameVrPort: (json['videoFrameVrPort'] as num?)?.toInt() ?? 9679,
  videoFrameVrBindAddress:
      json['videoFrameVrBindAddress'] as String? ?? '0.0.0.0',
  videoFrameVrAccessCode: json['videoFrameVrAccessCode'] as String? ?? '',
  videoFrameVrAllowRemoteControl:
      json['videoFrameVrAllowRemoteControl'] as bool? ?? false,
  videoFrameVrDecorateThumbnails:
      json['videoFrameVrDecorateThumbnails'] as bool? ?? true,
);

Map<String, dynamic> _$SettingsToJson(Settings instance) => <String, dynamic>{
  'min': instance.min,
  'max': instance.max,
  'offsetMs': instance.offsetMs,
  'mediaPaths': instance.mediaPaths,
  'slewMaxRateOfChange': instance.slewMaxRateOfChange,
  'rdpEpsilon': instance.rdpEpsilon,
  'remapFullRange': instance.remapFullRange,
  'skipToAction': instance.skipToAction,
  'embeddedVideoPlayer': instance.embeddedVideoPlayer,
  'autoSwitchToVideoPlayerTab': instance.autoSwitchToVideoPlayerTab,
  'invert': instance.invert,
  'playerBackendType': _$PlayerBackendTypeEnumMap[instance.playerBackendType]!,
  'autoReconnect': instance.autoReconnect,
  'autoHomeOnPause': instance.autoHomeOnPause,
  'homeMoveDurationMs': instance.homeMoveDurationMs,
  'manual': instance.manual.toJson(),
  'manualPresets': instance.manualPresets.map((e) => e.toJson()).toList(),
  'manualPresetId': instance.manualPresetId,
  'manualMatchScriptSpeed': instance.manualMatchScriptSpeed,
  'manualReturnOnNewMedia': instance.manualReturnOnNewMedia,
  'funscriptGraphEnabled': instance.funscriptGraphEnabled,
  'hwdecMode': _$HwdecModeEnumMap[instance.hwdecMode]!,
  'customShortcuts': instance.customShortcuts.map(
    (k, e) => MapEntry(k, e.toJson()),
  ),
  'hereSphereEnabled': instance.hereSphereEnabled,
  'hereSpherePort': instance.hereSpherePort,
  'hereSphereBindAddress': instance.hereSphereBindAddress,
  'hereSphereDeviceOwner':
      _$HereSphereDeviceOwnerEnumMap[instance.hereSphereDeviceOwner]!,
  'hereSphereTimestampAutoDetect': instance.hereSphereTimestampAutoDetect,
  'hereSphereTimestampHost': instance.hereSphereTimestampHost,
  'hereSphereTimestampPort': instance.hereSphereTimestampPort,
  'hereSphereAllowRemoteControl': instance.hereSphereAllowRemoteControl,
  'hereSphereDecorateThumbnails': instance.hereSphereDecorateThumbnails,
  'hereSphereUsername': instance.hereSphereUsername,
  'hereSpherePasswordHash': instance.hereSpherePasswordHash,
  'videoFrameVrEnabled': instance.videoFrameVrEnabled,
  'videoFrameVrPort': instance.videoFrameVrPort,
  'videoFrameVrBindAddress': instance.videoFrameVrBindAddress,
  'videoFrameVrAccessCode': instance.videoFrameVrAccessCode,
  'videoFrameVrAllowRemoteControl': instance.videoFrameVrAllowRemoteControl,
  'videoFrameVrDecorateThumbnails': instance.videoFrameVrDecorateThumbnails,
};

const _$SettingsJsonSchema = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'min': {'type': 'integer', 'default': 0},
    'max': {'type': 'integer', 'default': 100},
    'offsetMs': {'type': 'integer', 'default': 0},
    'mediaPaths': {
      'type': 'array',
      'items': {'type': 'string'},
      'default': [],
    },
    'slewMaxRateOfChange': {'type': 'number', 'default': 400.0},
    'rdpEpsilon': {'type': 'number', 'default': 7.0},
    'remapFullRange': {'type': 'boolean', 'default': true},
    'skipToAction': {'type': 'boolean', 'default': true},
    'embeddedVideoPlayer': {'type': 'boolean', 'default': false},
    'autoSwitchToVideoPlayerTab': {'type': 'boolean', 'default': false},
    'invert': {'type': 'boolean', 'default': false},
    'playerBackendType': {
      'enum': [
        'handyStrokerStreamingBluetooth',
        'handyStrokerStreamingWeb',
        'handyStrokerCommand',
        'buttplugStrokerCommand',
        'handyStrokerStreamingLan',
      ],
      'default': 'handyStrokerStreamingBluetooth',
    },
    'autoReconnect': {'type': 'boolean', 'default': false},
    'autoHomeOnPause': {'type': 'boolean', 'default': false},
    'homeMoveDurationMs': {'type': 'integer', 'default': 600},
    'manual': {
      r'$ref': r'#/$defs/ManualSettings',
      'description':
          'How manual strokes feel. That they were being made is never stored.',
    },
    'manualPresets': {
      'type': 'array',
      'items': {r'$ref': r'#/$defs/ManualPreset'},
      'default': [],
    },
    'manualPresetId': {'type': 'string'},
    'manualMatchScriptSpeed': {'type': 'boolean', 'default': true},
    'manualReturnOnNewMedia': {'type': 'boolean', 'default': false},
    'funscriptGraphEnabled': {'type': 'boolean', 'default': true},
    'hwdecMode': {
      'enum': ['autoCopy', 'autoSafe', 'none'],
    },
    'customShortcuts': {
      'type': 'object',
      'additionalProperties': {r'$ref': r'#/$defs/ShortcutBinding'},
      'default': {},
    },
    'hereSphereEnabled': {
      'type': 'boolean',
      'description':
          'At most one of this and [videoFrameVrEnabled] is on: `SettingsModel` holds\nthem as one choice. Stored apart so that an earlier version, which knows\nonly this one, still reads it.',
      'default': false,
    },
    'hereSpherePort': {'type': 'integer', 'default': 9678},
    'hereSphereBindAddress': {'type': 'string', 'default': '0.0.0.0'},
    'hereSphereDeviceOwner': {
      'enum': ['syncopathy', 'hereSphere'],
      'default': 'syncopathy',
    },
    'hereSphereTimestampAutoDetect': {
      'type': 'boolean',
      'description':
          "Whether to take HereSphere's address from the player that connected,\nrather than one the user typed. On by default: the address is already\nknown, because that player is the one making requests to this server.",
      'default': true,
    },
    'hereSphereTimestampHost': {
      'type': 'string',
      'description':
          'Address of the machine running HereSphere, for the timestamp channel.\nUsed only when auto-detection is off.',
      'default': '127.0.0.1',
    },
    'hereSphereTimestampPort': {'type': 'integer', 'default': 23554},
    'hereSphereAllowRemoteControl': {'type': 'boolean', 'default': false},
    'hereSphereDecorateThumbnails': {
      'type': 'boolean',
      'description':
          "Whether published thumbnails carry the library's badges and a heatmap\nstrip. On by default: the point of the badges is to tell entries apart at\na glance, and that is worth more in a headset than on a desktop.",
      'default': true,
    },
    'hereSphereUsername': {
      'type': 'string',
      'description':
          'Login HereSphere must present. The password is stored only as a salted\nPBKDF2 hash — this file is plain JSON in the application data directory\nand it travels in bug reports.',
      'default': 'syncopathy',
    },
    'hereSpherePasswordHash': {'type': 'string', 'default': ''},
    'videoFrameVrEnabled': {'type': 'boolean', 'default': false},
    'videoFrameVrPort': {'type': 'integer', 'default': 9679},
    'videoFrameVrBindAddress': {'type': 'string', 'default': '0.0.0.0'},
    'videoFrameVrAccessCode': {
      'type': 'string',
      'description':
          'The private part of the address VideoFrameVR opens the library at. Kept\nreadable, unlike [hereSpherePasswordHash], because the address has to be\nshown again for every headset it is entered in.',
      'default': '',
    },
    'videoFrameVrAllowRemoteControl': {'type': 'boolean', 'default': false},
    'videoFrameVrDecorateThumbnails': {'type': 'boolean', 'default': true},
  },
  r'$defs': {
    'ManualSettings': {
      'type': 'object',
      'properties': {
        'speedPercent': {'type': 'integer', 'default': 20},
        'zoneLow': {'type': 'integer', 'default': 0},
        'zoneHigh': {'type': 'integer', 'default': 100},
        'smoothReversals': {'type': 'boolean', 'default': false},
        'balance': {'type': 'integer', 'default': 0},
        'holdLowMs': {'type': 'integer', 'default': 0},
        'holdHighMs': {'type': 'integer', 'default': 0},
        'lengthVariation': {'type': 'integer', 'default': 0},
        'paceVariation': {'type': 'integer', 'default': 0},
        'balanceVariation': {'type': 'integer', 'default': 0},
        'holdVariation': {'type': 'integer', 'default': 0},
      },
    },
    'ManualPreset': {
      'type': 'object',
      'properties': {
        'id': {'type': 'string'},
        'name': {'type': 'string'},
        'settings': {r'$ref': r'#/$defs/ManualSettings'},
      },
      'required': ['id', 'name', 'settings'],
    },
    'ShortcutBinding': {
      'type': 'object',
      'properties': {
        'keyId': {'type': 'integer'},
        'control': {'type': 'boolean', 'default': false},
        'shift': {'type': 'boolean', 'default': false},
        'alt': {'type': 'boolean', 'default': false},
        'meta': {'type': 'boolean', 'default': false},
      },
      'required': ['keyId'],
    },
  },
};

const _$PlayerBackendTypeEnumMap = {
  PlayerBackendType.handyStrokerStreamingBluetooth:
      'handyStrokerStreamingBluetooth',
  PlayerBackendType.handyStrokerStreamingWeb: 'handyStrokerStreamingWeb',
  PlayerBackendType.handyStrokerCommand: 'handyStrokerCommand',
  PlayerBackendType.buttplugStrokerCommand: 'buttplugStrokerCommand',
  PlayerBackendType.handyStrokerStreamingLan: 'handyStrokerStreamingLan',
};

const _$HwdecModeEnumMap = {
  HwdecMode.autoCopy: 'autoCopy',
  HwdecMode.autoSafe: 'autoSafe',
  HwdecMode.none: 'none',
};

const _$HereSphereDeviceOwnerEnumMap = {
  HereSphereDeviceOwner.syncopathy: 'syncopathy',
  HereSphereDeviceOwner.hereSphere: 'hereSphere',
};
