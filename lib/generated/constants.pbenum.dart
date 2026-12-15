// This is a generated file - do not edit.
//
// Generated from constants.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// NB! The codes are not in order, but in groups
class HandyErrorCodes extends $pb.ProtobufEnum {
  static const HandyErrorCodes HANDY_ERROR_CODE_PROTO2_LEGACY_COMP_DO_NOT_USE =
      HandyErrorCodes._(
          0,
          _omitEnumNames
              ? ''
              : 'HANDY_ERROR_CODE_PROTO2_LEGACY_COMP_DO_NOT_USE');
  static const HandyErrorCodes ERROR_UNKNOWN_REQUEST_TYPE = HandyErrorCodes._(
      100000, _omitEnumNames ? '' : 'ERROR_UNKNOWN_REQUEST_TYPE');
  static const HandyErrorCodes ERROR_UNKNOWN_RESPONSE_TYPE = HandyErrorCodes._(
      100001, _omitEnumNames ? '' : 'ERROR_UNKNOWN_RESPONSE_TYPE');
  static const HandyErrorCodes ERROR_UNKNOWN_COMMAND =
      HandyErrorCodes._(100002, _omitEnumNames ? '' : 'ERROR_UNKNOWN_COMMAND');
  static const HandyErrorCodes ERROR_NOT_IMPLEMENTED =
      HandyErrorCodes._(100003, _omitEnumNames ? '' : 'ERROR_NOT_IMPLEMENTED');
  static const HandyErrorCodes ERROR_WRONG_MODE =
      HandyErrorCodes._(100004, _omitEnumNames ? '' : 'ERROR_WRONG_MODE');
  static const HandyErrorCodes ERROR_TEMP_HIGH =
      HandyErrorCodes._(100005, _omitEnumNames ? '' : 'ERROR_TEMP_HIGH');
  static const HandyErrorCodes ERROR_SLIDER_BLOCKED =
      HandyErrorCodes._(100006, _omitEnumNames ? '' : 'ERROR_SLIDER_BLOCKED');
  static const HandyErrorCodes ERROR_UNKNOWN_MODE_ERROR = HandyErrorCodes._(
      100007, _omitEnumNames ? '' : 'ERROR_UNKNOWN_MODE_ERROR');
  static const HandyErrorCodes ERROR_TIME_NOT_SYNCED =
      HandyErrorCodes._(100008, _omitEnumNames ? '' : 'ERROR_TIME_NOT_SYNCED');
  static const HandyErrorCodes ERROR_NEGATIVE_NETWORK_DELAY = HandyErrorCodes._(
      100009, _omitEnumNames ? '' : 'ERROR_NEGATIVE_NETWORK_DELAY');
  static const HandyErrorCodes ERROR_MESSAGE_SIZE_TOO_BIG = HandyErrorCodes._(
      100010, _omitEnumNames ? '' : 'ERROR_MESSAGE_SIZE_TOO_BIG');
  static const HandyErrorCodes ERROR_MESSAGE_NOT_CONNECTED = HandyErrorCodes._(
      100011, _omitEnumNames ? '' : 'ERROR_MESSAGE_NOT_CONNECTED');
  static const HandyErrorCodes ERROR_MESSAGE_GENERIC_SERVER_ERROR =
      HandyErrorCodes._(
          100012, _omitEnumNames ? '' : 'ERROR_MESSAGE_GENERIC_SERVER_ERROR');
  static const HandyErrorCodes ERROR_MESSAGE_QUEUE_FULL = HandyErrorCodes._(
      100014, _omitEnumNames ? '' : 'ERROR_MESSAGE_QUEUE_FULL');
  static const HandyErrorCodes ERROR_OTA_STARTED =
      HandyErrorCodes._(100013, _omitEnumNames ? '' : 'ERROR_OTA_STARTED');
  static const HandyErrorCodes ERROR_OTA_QUEUE_WRITE_FAILURE =
      HandyErrorCodes._(
          100015, _omitEnumNames ? '' : 'ERROR_OTA_QUEUE_WRITE_FAILURE');
  static const HandyErrorCodes ERROR_OTA_ERROR =
      HandyErrorCodes._(100016, _omitEnumNames ? '' : 'ERROR_OTA_ERROR');
  static const HandyErrorCodes ERROR_OTA_MEM_ERROR =
      HandyErrorCodes._(100024, _omitEnumNames ? '' : 'ERROR_OTA_MEM_ERROR');
  static const HandyErrorCodes ERROR_OTA_NOT_STARTED =
      HandyErrorCodes._(100025, _omitEnumNames ? '' : 'ERROR_OTA_NOT_STARTED');
  static const HandyErrorCodes ERROR_OTA_OFFSET_MISMATCH = HandyErrorCodes._(
      100039, _omitEnumNames ? '' : 'ERROR_OTA_OFFSET_MISMATCH');
  static const HandyErrorCodes ERROR_OTA_TOTAL_SIZE_MISMATCH =
      HandyErrorCodes._(
          100040, _omitEnumNames ? '' : 'ERROR_OTA_TOTAL_SIZE_MISMATCH');
  static const HandyErrorCodes ERROR_FUNCTION_NOT_SUPPORTED = HandyErrorCodes._(
      100017, _omitEnumNames ? '' : 'ERROR_FUNCTION_NOT_SUPPORTED');
  static const HandyErrorCodes ERROR_RPC_MSG_POOL_FULL = HandyErrorCodes._(
      100019, _omitEnumNames ? '' : 'ERROR_RPC_MSG_POOL_FULL');
  static const HandyErrorCodes ERROR_RPC_FAILED_TO_UNPACK = HandyErrorCodes._(
      100020, _omitEnumNames ? '' : 'ERROR_RPC_FAILED_TO_UNPACK');
  static const HandyErrorCodes ERROR_RPC_NOT_ALLOWED_WITH_THIS_TRANSPORT_MODE =
      HandyErrorCodes._(
          100021,
          _omitEnumNames
              ? ''
              : 'ERROR_RPC_NOT_ALLOWED_WITH_THIS_TRANSPORT_MODE');
  static const HandyErrorCodes ERROR_RPC_NETWORK_DELAY_TOO_BIG =
      HandyErrorCodes._(
          100022, _omitEnumNames ? '' : 'ERROR_RPC_NETWORK_DELAY_TOO_BIG');
  static const HandyErrorCodes ERROR_RPC_NOT_INITIALIZED = HandyErrorCodes._(
      100029, _omitEnumNames ? '' : 'ERROR_RPC_NOT_INITIALIZED');
  static const HandyErrorCodes ERROR_RPC_HANDLER_QUEUE_FULL = HandyErrorCodes._(
      100030, _omitEnumNames ? '' : 'ERROR_RPC_HANDLER_QUEUE_FULL');
  static const HandyErrorCodes ERROR_RPC_SEND_TIMEOUT =
      HandyErrorCodes._(100031, _omitEnumNames ? '' : 'ERROR_RPC_SEND_TIMEOUT');
  static const HandyErrorCodes ERROR_FAIL =
      HandyErrorCodes._(100023, _omitEnumNames ? '' : 'ERROR_FAIL');
  static const HandyErrorCodes ERROR_HALL_SENSOR_ERROR = HandyErrorCodes._(
      100026, _omitEnumNames ? '' : 'ERROR_HALL_SENSOR_ERROR');
  static const HandyErrorCodes ERROR_OVERCLOCKING_NOT_SUPPORTED =
      HandyErrorCodes._(
          100027, _omitEnumNames ? '' : 'ERROR_OVERCLOCKING_NOT_SUPPORTED');
  static const HandyErrorCodes ERROR_OVERCLOCKING_IS_NOT_ENABLED =
      HandyErrorCodes._(
          100028, _omitEnumNames ? '' : 'ERROR_OVERCLOCKING_IS_NOT_ENABLED');
  static const HandyErrorCodes ERROR_MODE_CHANGE_NOT_ALLOWED_WHEN_DISABLED =
      HandyErrorCodes._(100032,
          _omitEnumNames ? '' : 'ERROR_MODE_CHANGE_NOT_ALLOWED_WHEN_DISABLED');
  static const HandyErrorCodes ERROR_SERVER_DEVICE_NOT_CONNECTED_TO_SERVER =
      HandyErrorCodes._(100033,
          _omitEnumNames ? '' : 'ERROR_SERVER_DEVICE_NOT_CONNECTED_TO_SERVER');
  static const HandyErrorCodes ERROR_SERVER_NOT_ALLOWED = HandyErrorCodes._(
      100034, _omitEnumNames ? '' : 'ERROR_SERVER_NOT_ALLOWED');

  /// Power OTA errors
  static const HandyErrorCodes ERROR_OTA_ERR_NO_OTA_PARTITION =
      HandyErrorCodes._(
          200001, _omitEnumNames ? '' : 'ERROR_OTA_ERR_NO_OTA_PARTITION');
  static const HandyErrorCodes ERROR_OTA_ERR_INVALID_BIN = HandyErrorCodes._(
      20000, _omitEnumNames ? '' : 'ERROR_OTA_ERR_INVALID_BIN');
  static const HandyErrorCodes ERROR_OTA_ERR_INVALID_PARAM = HandyErrorCodes._(
      200003, _omitEnumNames ? '' : 'ERROR_OTA_ERR_INVALID_PARAM');
  static const HandyErrorCodes ERROR_OTA_ERR_NEW_OTA_HAS_PREVIOUSLY_FAILED =
      HandyErrorCodes._(200004,
          _omitEnumNames ? '' : 'ERROR_OTA_ERR_NEW_OTA_HAS_PREVIOUSLY_FAILED');
  static const HandyErrorCodes ERROR_OTA_ERR_NEW_OTA_SAME_AS_CURRENT =
      HandyErrorCodes._(200005,
          _omitEnumNames ? '' : 'ERROR_OTA_ERR_NEW_OTA_SAME_AS_CURRENT');
  static const HandyErrorCodes ERROR_OTA_ERR_WRONG_FLASH_ENCRYPTION =
      HandyErrorCodes._(
          200006, _omitEnumNames ? '' : 'ERROR_OTA_ERR_WRONG_FLASH_ENCRYPTION');

  static const $core.List<HandyErrorCodes> values = <HandyErrorCodes>[
    HANDY_ERROR_CODE_PROTO2_LEGACY_COMP_DO_NOT_USE,
    ERROR_UNKNOWN_REQUEST_TYPE,
    ERROR_UNKNOWN_RESPONSE_TYPE,
    ERROR_UNKNOWN_COMMAND,
    ERROR_NOT_IMPLEMENTED,
    ERROR_WRONG_MODE,
    ERROR_TEMP_HIGH,
    ERROR_SLIDER_BLOCKED,
    ERROR_UNKNOWN_MODE_ERROR,
    ERROR_TIME_NOT_SYNCED,
    ERROR_NEGATIVE_NETWORK_DELAY,
    ERROR_MESSAGE_SIZE_TOO_BIG,
    ERROR_MESSAGE_NOT_CONNECTED,
    ERROR_MESSAGE_GENERIC_SERVER_ERROR,
    ERROR_MESSAGE_QUEUE_FULL,
    ERROR_OTA_STARTED,
    ERROR_OTA_QUEUE_WRITE_FAILURE,
    ERROR_OTA_ERROR,
    ERROR_OTA_MEM_ERROR,
    ERROR_OTA_NOT_STARTED,
    ERROR_OTA_OFFSET_MISMATCH,
    ERROR_OTA_TOTAL_SIZE_MISMATCH,
    ERROR_FUNCTION_NOT_SUPPORTED,
    ERROR_RPC_MSG_POOL_FULL,
    ERROR_RPC_FAILED_TO_UNPACK,
    ERROR_RPC_NOT_ALLOWED_WITH_THIS_TRANSPORT_MODE,
    ERROR_RPC_NETWORK_DELAY_TOO_BIG,
    ERROR_RPC_NOT_INITIALIZED,
    ERROR_RPC_HANDLER_QUEUE_FULL,
    ERROR_RPC_SEND_TIMEOUT,
    ERROR_FAIL,
    ERROR_HALL_SENSOR_ERROR,
    ERROR_OVERCLOCKING_NOT_SUPPORTED,
    ERROR_OVERCLOCKING_IS_NOT_ENABLED,
    ERROR_MODE_CHANGE_NOT_ALLOWED_WHEN_DISABLED,
    ERROR_SERVER_DEVICE_NOT_CONNECTED_TO_SERVER,
    ERROR_SERVER_NOT_ALLOWED,
    ERROR_OTA_ERR_NO_OTA_PARTITION,
    ERROR_OTA_ERR_INVALID_BIN,
    ERROR_OTA_ERR_INVALID_PARAM,
    ERROR_OTA_ERR_NEW_OTA_HAS_PREVIOUSLY_FAILED,
    ERROR_OTA_ERR_NEW_OTA_SAME_AS_CURRENT,
    ERROR_OTA_ERR_WRONG_FLASH_ENCRYPTION,
  ];

  static final $core.Map<$core.int, HandyErrorCodes> _byValue =
      $pb.ProtobufEnum.initByValue(values);
  static HandyErrorCodes? valueOf($core.int value) => _byValue[value];

  const HandyErrorCodes._(super.value, super.name);
}

/// /////////////////////// Mode related constants /////////////////////////
class Mode extends $pb.ProtobufEnum {
  static const Mode MODE_HAMP = Mode._(0, _omitEnumNames ? '' : 'MODE_HAMP');
  static const Mode MODE_HSSP = Mode._(1, _omitEnumNames ? '' : 'MODE_HSSP');
  static const Mode MODE_HDSP = Mode._(2, _omitEnumNames ? '' : 'MODE_HDSP');
  static const Mode MODE_MAINTENANCE =
      Mode._(3, _omitEnumNames ? '' : 'MODE_MAINTENANCE');
  static const Mode MODE_HSP = Mode._(4, _omitEnumNames ? '' : 'MODE_HSP');
  static const Mode MODE_OTA = Mode._(5, _omitEnumNames ? '' : 'MODE_OTA');
  static const Mode MODE_BUTTON =
      Mode._(6, _omitEnumNames ? '' : 'MODE_BUTTON');
  static const Mode MODE_IDLE = Mode._(7, _omitEnumNames ? '' : 'MODE_IDLE');
  static const Mode MODE_HVP = Mode._(8, _omitEnumNames ? '' : 'MODE_HVP');
  static const Mode MODE_HRPP = Mode._(9, _omitEnumNames ? '' : 'MODE_HRPP');
  static const Mode MODE_DISABLED =
      Mode._(10, _omitEnumNames ? '' : 'MODE_DISABLED');

  static const $core.List<Mode> values = <Mode>[
    MODE_HAMP,
    MODE_HSSP,
    MODE_HDSP,
    MODE_MAINTENANCE,
    MODE_HSP,
    MODE_OTA,
    MODE_BUTTON,
    MODE_IDLE,
    MODE_HVP,
    MODE_HRPP,
    MODE_DISABLED,
  ];

  static final $core.List<Mode?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 10);
  static Mode? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Mode._(super.value, super.name);
}

class HampPlayState extends $pb.ProtobufEnum {
  static const HampPlayState HAMP_STATE_STOPPED =
      HampPlayState._(0, _omitEnumNames ? '' : 'HAMP_STATE_STOPPED');
  static const HampPlayState HAMP_STATE_RUNNING =
      HampPlayState._(1, _omitEnumNames ? '' : 'HAMP_STATE_RUNNING');

  static const $core.List<HampPlayState> values = <HampPlayState>[
    HAMP_STATE_STOPPED,
    HAMP_STATE_RUNNING,
  ];

  static final $core.List<HampPlayState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 1);
  static HampPlayState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HampPlayState._(super.value, super.name);
}

class HrppPatternType extends $pb.ProtobufEnum {
  static const HrppPatternType HRPP_PATTERN_TYPE_UNSPECIFIED =
      HrppPatternType._(
          0, _omitEnumNames ? '' : 'HRPP_PATTERN_TYPE_UNSPECIFIED');
  static const HrppPatternType HRPP_PATTERN_TYPE_SCRIPT =
      HrppPatternType._(1, _omitEnumNames ? '' : 'HRPP_PATTERN_TYPE_SCRIPT');
  static const HrppPatternType HRPP_PATTERN_TYPE_WAVE =
      HrppPatternType._(2, _omitEnumNames ? '' : 'HRPP_PATTERN_TYPE_WAVE');

  static const $core.List<HrppPatternType> values = <HrppPatternType>[
    HRPP_PATTERN_TYPE_UNSPECIFIED,
    HRPP_PATTERN_TYPE_SCRIPT,
    HRPP_PATTERN_TYPE_WAVE,
  ];

  static final $core.List<HrppPatternType?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static HrppPatternType? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HrppPatternType._(super.value, super.name);
}

/// Must match hdyHrppPlayState_t //PRIVATE
class HrppPlayState extends $pb.ProtobufEnum {
  static const HrppPlayState HRPP_PLAY_STATE_UNSPECIFIED =
      HrppPlayState._(0, _omitEnumNames ? '' : 'HRPP_PLAY_STATE_UNSPECIFIED');
  static const HrppPlayState HRPP_PLAY_STATE_STOPPED =
      HrppPlayState._(1, _omitEnumNames ? '' : 'HRPP_PLAY_STATE_STOPPED');
  static const HrppPlayState HRPP_PLAY_STATE_PLAYING =
      HrppPlayState._(2, _omitEnumNames ? '' : 'HRPP_PLAY_STATE_PLAYING');
  static const HrppPlayState HRPP_PLAY_STATE_PAUSED =
      HrppPlayState._(3, _omitEnumNames ? '' : 'HRPP_PLAY_STATE_PAUSED');

  static const $core.List<HrppPlayState> values = <HrppPlayState>[
    HRPP_PLAY_STATE_UNSPECIFIED,
    HRPP_PLAY_STATE_STOPPED,
    HRPP_PLAY_STATE_PLAYING,
    HRPP_PLAY_STATE_PAUSED,
  ];

  static final $core.List<HrppPlayState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static HrppPlayState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HrppPlayState._(super.value, super.name);
}

/// Adden in FW 4.2
class HrppPatternAccess extends $pb.ProtobufEnum {
  static const HrppPatternAccess HRPP_PATTERN_ACCESS_UNSPECIFIED =
      HrppPatternAccess._(
          0, _omitEnumNames ? '' : 'HRPP_PATTERN_ACCESS_UNSPECIFIED');
  static const HrppPatternAccess HRPP_PATTERN_ACCESS_PUBLIC =
      HrppPatternAccess._(
          1, _omitEnumNames ? '' : 'HRPP_PATTERN_ACCESS_PUBLIC');
  static const HrppPatternAccess HRPP_PATTERN_ACCESS_PRIVATE =
      HrppPatternAccess._(
          2, _omitEnumNames ? '' : 'HRPP_PATTERN_ACCESS_PRIVATE');
  static const HrppPatternAccess HRPP_PATTERN_ACCESS_PREMIUM =
      HrppPatternAccess._(
          3, _omitEnumNames ? '' : 'HRPP_PATTERN_ACCESS_PREMIUM');

  static const $core.List<HrppPatternAccess> values = <HrppPatternAccess>[
    HRPP_PATTERN_ACCESS_UNSPECIFIED,
    HRPP_PATTERN_ACCESS_PUBLIC,
    HRPP_PATTERN_ACCESS_PRIVATE,
    HRPP_PATTERN_ACCESS_PREMIUM,
  ];

  static final $core.List<HrppPatternAccess?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static HrppPatternAccess? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HrppPatternAccess._(super.value, super.name);
}

class HdspPlayState extends $pb.ProtobufEnum {
  static const HdspPlayState HDSP_STATE_STOPPED =
      HdspPlayState._(0, _omitEnumNames ? '' : 'HDSP_STATE_STOPPED');
  static const HdspPlayState HDSP_STATE_MOVING =
      HdspPlayState._(1, _omitEnumNames ? '' : 'HDSP_STATE_MOVING');
  static const HdspPlayState HDSP_STATE_REACHED =
      HdspPlayState._(2, _omitEnumNames ? '' : 'HDSP_STATE_REACHED');

  static const $core.List<HdspPlayState> values = <HdspPlayState>[
    HDSP_STATE_STOPPED,
    HDSP_STATE_MOVING,
    HDSP_STATE_REACHED,
  ];

  static final $core.List<HdspPlayState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static HdspPlayState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HdspPlayState._(super.value, super.name);
}

/// /////////////////////// HSP constants /////////////////////////
class HspPlayState extends $pb.ProtobufEnum {
  static const HspPlayState HSP_STATE_NOT_INITIALIZED =
      HspPlayState._(0, _omitEnumNames ? '' : 'HSP_STATE_NOT_INITIALIZED');
  static const HspPlayState HSP_STATE_PLAYING =
      HspPlayState._(1, _omitEnumNames ? '' : 'HSP_STATE_PLAYING');
  static const HspPlayState HSP_STATE_STOPPED =
      HspPlayState._(2, _omitEnumNames ? '' : 'HSP_STATE_STOPPED');
  static const HspPlayState HSP_STATE_PAUSED =
      HspPlayState._(3, _omitEnumNames ? '' : 'HSP_STATE_PAUSED');
  static const HspPlayState HSP_STATE_STARVING =
      HspPlayState._(4, _omitEnumNames ? '' : 'HSP_STATE_STARVING');

  static const $core.List<HspPlayState> values = <HspPlayState>[
    HSP_STATE_NOT_INITIALIZED,
    HSP_STATE_PLAYING,
    HSP_STATE_STOPPED,
    HSP_STATE_PAUSED,
    HSP_STATE_STARVING,
  ];

  static final $core.List<HspPlayState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static HspPlayState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HspPlayState._(super.value, super.name);
}

/// /////////////////////// Button constants /////////////////////////
class Button extends $pb.ProtobufEnum {
  static const Button BUTTON_ON =
      Button._(0, _omitEnumNames ? '' : 'BUTTON_ON');
  static const Button BUTTON_UP =
      Button._(1, _omitEnumNames ? '' : 'BUTTON_UP');
  static const Button BUTTON_LEFT =
      Button._(2, _omitEnumNames ? '' : 'BUTTON_LEFT');
  static const Button BUTTON_RIGHT =
      Button._(3, _omitEnumNames ? '' : 'BUTTON_RIGHT');
  static const Button BUTTON_DOWN =
      Button._(4, _omitEnumNames ? '' : 'BUTTON_DOWN');
  static const Button BUTTON_WIFI =
      Button._(5, _omitEnumNames ? '' : 'BUTTON_WIFI');

  static const $core.List<Button> values = <Button>[
    BUTTON_ON,
    BUTTON_UP,
    BUTTON_LEFT,
    BUTTON_RIGHT,
    BUTTON_DOWN,
    BUTTON_WIFI,
  ];

  static final $core.List<Button?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static Button? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Button._(super.value, super.name);
}

class ButtonEvent extends $pb.ProtobufEnum {
  static const ButtonEvent BUTTON_EVENT_PRESSED =
      ButtonEvent._(0, _omitEnumNames ? '' : 'BUTTON_EVENT_PRESSED');
  static const ButtonEvent BUTTON_EVENT_RELEASED =
      ButtonEvent._(1, _omitEnumNames ? '' : 'BUTTON_EVENT_RELEASED');
  static const ButtonEvent BUTTON_EVENT_SHORTPRESS =
      ButtonEvent._(2, _omitEnumNames ? '' : 'BUTTON_EVENT_SHORTPRESS');
  static const ButtonEvent BUTTON_EVENT_LONGPRESS_START =
      ButtonEvent._(3, _omitEnumNames ? '' : 'BUTTON_EVENT_LONGPRESS_START');
  static const ButtonEvent BUTTON_EVENT_LONGPRESS_STEP =
      ButtonEvent._(4, _omitEnumNames ? '' : 'BUTTON_EVENT_LONGPRESS_STEP');
  static const ButtonEvent BUTTON_EVENT_LONGPRESS_STOP =
      ButtonEvent._(5, _omitEnumNames ? '' : 'BUTTON_EVENT_LONGPRESS_STOP');

  static const $core.List<ButtonEvent> values = <ButtonEvent>[
    BUTTON_EVENT_PRESSED,
    BUTTON_EVENT_RELEASED,
    BUTTON_EVENT_SHORTPRESS,
    BUTTON_EVENT_LONGPRESS_START,
    BUTTON_EVENT_LONGPRESS_STEP,
    BUTTON_EVENT_LONGPRESS_STOP,
  ];

  static final $core.List<ButtonEvent?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static ButtonEvent? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ButtonEvent._(super.value, super.name);
}

///
/// Exact copy of ESP-IDF 6.0 wifi_auth_mode_t (the firmware sends the IDF value as is).
/// NB! Before FW4.4 the proto stopped at AUTH_MAX = 10, but IDF 5+ already sent 10 = WPA3-Enterprise 192-bit;
/// AUTH_MAX is 17 now and never sent (it is IDF's end marker).
class AuthModes extends $pb.ProtobufEnum {
  static const AuthModes AUTH_OPEN =
      AuthModes._(0, _omitEnumNames ? '' : 'AUTH_OPEN');
  static const AuthModes AUTH_WEP =
      AuthModes._(1, _omitEnumNames ? '' : 'AUTH_WEP');
  static const AuthModes AUTH_WPA_PSK =
      AuthModes._(2, _omitEnumNames ? '' : 'AUTH_WPA_PSK');
  static const AuthModes AUTH_WPA2_PSK =
      AuthModes._(3, _omitEnumNames ? '' : 'AUTH_WPA2_PSK');
  static const AuthModes AUTH_WPA_WPA2_PSK =
      AuthModes._(4, _omitEnumNames ? '' : 'AUTH_WPA_WPA2_PSK');
  static const AuthModes AUTH_WPA2_ENTERPRISE =
      AuthModes._(5, _omitEnumNames ? '' : 'AUTH_WPA2_ENTERPRISE');
  static const AuthModes AUTH_WPA3_PSK =
      AuthModes._(6, _omitEnumNames ? '' : 'AUTH_WPA3_PSK');
  static const AuthModes AUTH_WPA2_WPA3_PSK =
      AuthModes._(7, _omitEnumNames ? '' : 'AUTH_WPA2_WPA3_PSK');
  static const AuthModes AUTH_WAPI_PSK =
      AuthModes._(8, _omitEnumNames ? '' : 'AUTH_WAPI_PSK');
  static const AuthModes AUTH_OWE =
      AuthModes._(9, _omitEnumNames ? '' : 'AUTH_OWE');
  static const AuthModes AUTH_WPA3_ENT_192 =
      AuthModes._(10, _omitEnumNames ? '' : 'AUTH_WPA3_ENT_192');
  static const AuthModes AUTH_DUMMY_1 =
      AuthModes._(11, _omitEnumNames ? '' : 'AUTH_DUMMY_1');
  static const AuthModes AUTH_DUMMY_2 =
      AuthModes._(12, _omitEnumNames ? '' : 'AUTH_DUMMY_2');
  static const AuthModes AUTH_DPP =
      AuthModes._(13, _omitEnumNames ? '' : 'AUTH_DPP');
  static const AuthModes AUTH_WPA3_ENTERPRISE =
      AuthModes._(14, _omitEnumNames ? '' : 'AUTH_WPA3_ENTERPRISE');
  static const AuthModes AUTH_WPA2_WPA3_ENTERPRISE =
      AuthModes._(15, _omitEnumNames ? '' : 'AUTH_WPA2_WPA3_ENTERPRISE');
  static const AuthModes AUTH_WPA_ENTERPRISE =
      AuthModes._(16, _omitEnumNames ? '' : 'AUTH_WPA_ENTERPRISE');
  static const AuthModes AUTH_MAX =
      AuthModes._(17, _omitEnumNames ? '' : 'AUTH_MAX');

  static const $core.List<AuthModes> values = <AuthModes>[
    AUTH_OPEN,
    AUTH_WEP,
    AUTH_WPA_PSK,
    AUTH_WPA2_PSK,
    AUTH_WPA_WPA2_PSK,
    AUTH_WPA2_ENTERPRISE,
    AUTH_WPA3_PSK,
    AUTH_WPA2_WPA3_PSK,
    AUTH_WAPI_PSK,
    AUTH_OWE,
    AUTH_WPA3_ENT_192,
    AUTH_DUMMY_1,
    AUTH_DUMMY_2,
    AUTH_DPP,
    AUTH_WPA3_ENTERPRISE,
    AUTH_WPA2_WPA3_ENTERPRISE,
    AUTH_WPA_ENTERPRISE,
    AUTH_MAX,
  ];

  static final $core.List<AuthModes?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 17);
  static AuthModes? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AuthModes._(super.value, super.name);
}

/// Matches hdyWifiConnectionStatus_t (does not matches the legacy protobuf enum from espresif)
class WifiState extends $pb.ProtobufEnum {
  static const WifiState WIFI_STATE_DISCONNECTED =
      WifiState._(0, _omitEnumNames ? '' : 'WIFI_STATE_DISCONNECTED');
  static const WifiState WIFI_STATE_CONNECTED =
      WifiState._(1, _omitEnumNames ? '' : 'WIFI_STATE_CONNECTED');
  static const WifiState WIFI_STATE_CONNECTING =
      WifiState._(2, _omitEnumNames ? '' : 'WIFI_STATE_CONNECTING');
  static const WifiState WIFI_STATE_RECONNECTING =
      WifiState._(3, _omitEnumNames ? '' : 'WIFI_STATE_RECONNECTING');
  static const WifiState WIFI_STATE_FAILED_TO_CONNECT =
      WifiState._(4, _omitEnumNames ? '' : 'WIFI_STATE_FAILED_TO_CONNECT');
  static const WifiState WIFI_STATE_DISCONNECTING =
      WifiState._(5, _omitEnumNames ? '' : 'WIFI_STATE_DISCONNECTING');

  static const $core.List<WifiState> values = <WifiState>[
    WIFI_STATE_DISCONNECTED,
    WIFI_STATE_CONNECTED,
    WIFI_STATE_CONNECTING,
    WIFI_STATE_RECONNECTING,
    WIFI_STATE_FAILED_TO_CONNECT,
    WIFI_STATE_DISCONNECTING,
  ];

  static final $core.List<WifiState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static WifiState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const WifiState._(super.value, super.name);
}

///
/// Exact copy of ESP-IDF 6.0 wifi_err_reason_t (except for the first one). The firmware sends the IDF value as is.
/// Renamed in FW4.4 to the IDF 6 names (same values): 4 was ASSOC_EXPIRE, 6 NOT_AUTHED, 7 NOT_ASSOCED.
class WifiFailedReason extends $pb.ProtobufEnum {
  static const WifiFailedReason WIFI_REASON_DO_NOT_USE =
      WifiFailedReason._(0, _omitEnumNames ? '' : 'WIFI_REASON_DO_NOT_USE');
  static const WifiFailedReason WIFI_REASON_UNSPECIFIED =
      WifiFailedReason._(1, _omitEnumNames ? '' : 'WIFI_REASON_UNSPECIFIED');
  static const WifiFailedReason WIFI_REASON_AUTH_EXPIRE =
      WifiFailedReason._(2, _omitEnumNames ? '' : 'WIFI_REASON_AUTH_EXPIRE');
  static const WifiFailedReason WIFI_REASON_AUTH_LEAVE =
      WifiFailedReason._(3, _omitEnumNames ? '' : 'WIFI_REASON_AUTH_LEAVE');
  static const WifiFailedReason WIFI_REASON_DISASSOC_DUE_TO_INACTIVITY =
      WifiFailedReason._(
          4, _omitEnumNames ? '' : 'WIFI_REASON_DISASSOC_DUE_TO_INACTIVITY');
  static const WifiFailedReason WIFI_REASON_ASSOC_TOOMANY =
      WifiFailedReason._(5, _omitEnumNames ? '' : 'WIFI_REASON_ASSOC_TOOMANY');
  static const WifiFailedReason WIFI_REASON_CLASS2_FRAME_FROM_NONAUTH_STA =
      WifiFailedReason._(
          6, _omitEnumNames ? '' : 'WIFI_REASON_CLASS2_FRAME_FROM_NONAUTH_STA');
  static const WifiFailedReason WIFI_REASON_CLASS3_FRAME_FROM_NONASSOC_STA =
      WifiFailedReason._(7,
          _omitEnumNames ? '' : 'WIFI_REASON_CLASS3_FRAME_FROM_NONASSOC_STA');
  static const WifiFailedReason WIFI_REASON_ASSOC_LEAVE =
      WifiFailedReason._(8, _omitEnumNames ? '' : 'WIFI_REASON_ASSOC_LEAVE');
  static const WifiFailedReason WIFI_REASON_ASSOC_NOT_AUTHED =
      WifiFailedReason._(
          9, _omitEnumNames ? '' : 'WIFI_REASON_ASSOC_NOT_AUTHED');
  static const WifiFailedReason WIFI_REASON_DISASSOC_PWRCAP_BAD =
      WifiFailedReason._(
          10, _omitEnumNames ? '' : 'WIFI_REASON_DISASSOC_PWRCAP_BAD');
  static const WifiFailedReason WIFI_REASON_DISASSOC_SUPCHAN_BAD =
      WifiFailedReason._(
          11, _omitEnumNames ? '' : 'WIFI_REASON_DISASSOC_SUPCHAN_BAD');
  static const WifiFailedReason WIFI_REASON_BSS_TRANSITION_DISASSOC =
      WifiFailedReason._(
          12, _omitEnumNames ? '' : 'WIFI_REASON_BSS_TRANSITION_DISASSOC');
  static const WifiFailedReason WIFI_REASON_IE_INVALID =
      WifiFailedReason._(13, _omitEnumNames ? '' : 'WIFI_REASON_IE_INVALID');
  static const WifiFailedReason WIFI_REASON_MIC_FAILURE =
      WifiFailedReason._(14, _omitEnumNames ? '' : 'WIFI_REASON_MIC_FAILURE');
  static const WifiFailedReason WIFI_REASON_4WAY_HANDSHAKE_TIMEOUT =
      WifiFailedReason._(
          15, _omitEnumNames ? '' : 'WIFI_REASON_4WAY_HANDSHAKE_TIMEOUT');
  static const WifiFailedReason WIFI_REASON_GROUP_KEY_UPDATE_TIMEOUT =
      WifiFailedReason._(
          16, _omitEnumNames ? '' : 'WIFI_REASON_GROUP_KEY_UPDATE_TIMEOUT');
  static const WifiFailedReason WIFI_REASON_IE_IN_4WAY_DIFFERS =
      WifiFailedReason._(
          17, _omitEnumNames ? '' : 'WIFI_REASON_IE_IN_4WAY_DIFFERS');
  static const WifiFailedReason WIFI_REASON_GROUP_CIPHER_INVALID =
      WifiFailedReason._(
          18, _omitEnumNames ? '' : 'WIFI_REASON_GROUP_CIPHER_INVALID');
  static const WifiFailedReason WIFI_REASON_PAIRWISE_CIPHER_INVALID =
      WifiFailedReason._(
          19, _omitEnumNames ? '' : 'WIFI_REASON_PAIRWISE_CIPHER_INVALID');
  static const WifiFailedReason WIFI_REASON_AKMP_INVALID =
      WifiFailedReason._(20, _omitEnumNames ? '' : 'WIFI_REASON_AKMP_INVALID');
  static const WifiFailedReason WIFI_REASON_UNSUPP_RSN_IE_VERSION =
      WifiFailedReason._(
          21, _omitEnumNames ? '' : 'WIFI_REASON_UNSUPP_RSN_IE_VERSION');
  static const WifiFailedReason WIFI_REASON_INVALID_RSN_IE_CAP =
      WifiFailedReason._(
          22, _omitEnumNames ? '' : 'WIFI_REASON_INVALID_RSN_IE_CAP');
  static const WifiFailedReason WIFI_REASON_802_1X_AUTH_FAILED =
      WifiFailedReason._(
          23, _omitEnumNames ? '' : 'WIFI_REASON_802_1X_AUTH_FAILED');
  static const WifiFailedReason WIFI_REASON_CIPHER_SUITE_REJECTED =
      WifiFailedReason._(
          24, _omitEnumNames ? '' : 'WIFI_REASON_CIPHER_SUITE_REJECTED');
  static const WifiFailedReason WIFI_REASON_TDLS_PEER_UNREACHABLE =
      WifiFailedReason._(
          25, _omitEnumNames ? '' : 'WIFI_REASON_TDLS_PEER_UNREACHABLE');
  static const WifiFailedReason WIFI_REASON_TDLS_UNSPECIFIED =
      WifiFailedReason._(
          26, _omitEnumNames ? '' : 'WIFI_REASON_TDLS_UNSPECIFIED');
  static const WifiFailedReason WIFI_REASON_SSP_REQUESTED_DISASSOC =
      WifiFailedReason._(
          27, _omitEnumNames ? '' : 'WIFI_REASON_SSP_REQUESTED_DISASSOC');
  static const WifiFailedReason WIFI_REASON_NO_SSP_ROAMING_AGREEMENT =
      WifiFailedReason._(
          28, _omitEnumNames ? '' : 'WIFI_REASON_NO_SSP_ROAMING_AGREEMENT');
  static const WifiFailedReason WIFI_REASON_BAD_CIPHER_OR_AKM =
      WifiFailedReason._(
          29, _omitEnumNames ? '' : 'WIFI_REASON_BAD_CIPHER_OR_AKM');
  static const WifiFailedReason WIFI_REASON_NOT_AUTHORIZED_THIS_LOCATION =
      WifiFailedReason._(
          30, _omitEnumNames ? '' : 'WIFI_REASON_NOT_AUTHORIZED_THIS_LOCATION');
  static const WifiFailedReason WIFI_REASON_SERVICE_CHANGE_PERCLUDES_TS =
      WifiFailedReason._(
          31, _omitEnumNames ? '' : 'WIFI_REASON_SERVICE_CHANGE_PERCLUDES_TS');
  static const WifiFailedReason WIFI_REASON_UNSPECIFIED_QOS =
      WifiFailedReason._(
          32, _omitEnumNames ? '' : 'WIFI_REASON_UNSPECIFIED_QOS');
  static const WifiFailedReason WIFI_REASON_NOT_ENOUGH_BANDWIDTH =
      WifiFailedReason._(
          33, _omitEnumNames ? '' : 'WIFI_REASON_NOT_ENOUGH_BANDWIDTH');
  static const WifiFailedReason WIFI_REASON_MISSING_ACKS =
      WifiFailedReason._(34, _omitEnumNames ? '' : 'WIFI_REASON_MISSING_ACKS');
  static const WifiFailedReason WIFI_REASON_EXCEEDED_TXOP =
      WifiFailedReason._(35, _omitEnumNames ? '' : 'WIFI_REASON_EXCEEDED_TXOP');
  static const WifiFailedReason WIFI_REASON_STA_LEAVING =
      WifiFailedReason._(36, _omitEnumNames ? '' : 'WIFI_REASON_STA_LEAVING');
  static const WifiFailedReason WIFI_REASON_END_BA =
      WifiFailedReason._(37, _omitEnumNames ? '' : 'WIFI_REASON_END_BA');
  static const WifiFailedReason WIFI_REASON_UNKNOWN_BA =
      WifiFailedReason._(38, _omitEnumNames ? '' : 'WIFI_REASON_UNKNOWN_BA');
  static const WifiFailedReason WIFI_REASON_TIMEOUT =
      WifiFailedReason._(39, _omitEnumNames ? '' : 'WIFI_REASON_TIMEOUT');
  static const WifiFailedReason WIFI_REASON_PEER_INITIATED = WifiFailedReason._(
      46, _omitEnumNames ? '' : 'WIFI_REASON_PEER_INITIATED');
  static const WifiFailedReason WIFI_REASON_AP_INITIATED =
      WifiFailedReason._(47, _omitEnumNames ? '' : 'WIFI_REASON_AP_INITIATED');
  static const WifiFailedReason WIFI_REASON_INVALID_FT_ACTION_FRAME_COUNT =
      WifiFailedReason._(48,
          _omitEnumNames ? '' : 'WIFI_REASON_INVALID_FT_ACTION_FRAME_COUNT');
  static const WifiFailedReason WIFI_REASON_INVALID_PMKID =
      WifiFailedReason._(49, _omitEnumNames ? '' : 'WIFI_REASON_INVALID_PMKID');
  static const WifiFailedReason WIFI_REASON_INVALID_MDE =
      WifiFailedReason._(50, _omitEnumNames ? '' : 'WIFI_REASON_INVALID_MDE');
  static const WifiFailedReason WIFI_REASON_INVALID_FTE =
      WifiFailedReason._(51, _omitEnumNames ? '' : 'WIFI_REASON_INVALID_FTE');
  static const WifiFailedReason WIFI_REASON_TRANSMISSION_LINK_ESTABLISH_FAILED =
      WifiFailedReason._(
          67,
          _omitEnumNames
              ? ''
              : 'WIFI_REASON_TRANSMISSION_LINK_ESTABLISH_FAILED');
  static const WifiFailedReason WIFI_REASON_ALTERATIVE_CHANNEL_OCCUPIED =
      WifiFailedReason._(
          68, _omitEnumNames ? '' : 'WIFI_REASON_ALTERATIVE_CHANNEL_OCCUPIED');
  static const WifiFailedReason WIFI_REASON_BEACON_TIMEOUT = WifiFailedReason._(
      200, _omitEnumNames ? '' : 'WIFI_REASON_BEACON_TIMEOUT');
  static const WifiFailedReason WIFI_REASON_NO_AP_FOUND =
      WifiFailedReason._(201, _omitEnumNames ? '' : 'WIFI_REASON_NO_AP_FOUND');
  static const WifiFailedReason WIFI_REASON_AUTH_FAIL =
      WifiFailedReason._(202, _omitEnumNames ? '' : 'WIFI_REASON_AUTH_FAIL');
  static const WifiFailedReason WIFI_REASON_ASSOC_FAIL =
      WifiFailedReason._(203, _omitEnumNames ? '' : 'WIFI_REASON_ASSOC_FAIL');
  static const WifiFailedReason WIFI_REASON_HANDSHAKE_TIMEOUT =
      WifiFailedReason._(
          204, _omitEnumNames ? '' : 'WIFI_REASON_HANDSHAKE_TIMEOUT');
  static const WifiFailedReason WIFI_REASON_CONNECTION_FAIL =
      WifiFailedReason._(
          205, _omitEnumNames ? '' : 'WIFI_REASON_CONNECTION_FAIL');
  static const WifiFailedReason WIFI_REASON_AP_TSF_RESET =
      WifiFailedReason._(206, _omitEnumNames ? '' : 'WIFI_REASON_AP_TSF_RESET');
  static const WifiFailedReason WIFI_REASON_ROAMING =
      WifiFailedReason._(207, _omitEnumNames ? '' : 'WIFI_REASON_ROAMING');
  static const WifiFailedReason WIFI_REASON_ASSOC_COMEBACK_TIME_TOO_LONG =
      WifiFailedReason._(208,
          _omitEnumNames ? '' : 'WIFI_REASON_ASSOC_COMEBACK_TIME_TOO_LONG');
  static const WifiFailedReason WIFI_REASON_SA_QUERY_TIMEOUT =
      WifiFailedReason._(
          209, _omitEnumNames ? '' : 'WIFI_REASON_SA_QUERY_TIMEOUT');
  static const WifiFailedReason WIFI_REASON_NO_AP_FOUND_W_COMPATIBLE_SECURITY =
      WifiFailedReason._(
          210,
          _omitEnumNames
              ? ''
              : 'WIFI_REASON_NO_AP_FOUND_W_COMPATIBLE_SECURITY');
  static const WifiFailedReason WIFI_REASON_NO_AP_FOUND_IN_AUTHMODE_THRESHOLD =
      WifiFailedReason._(
          211,
          _omitEnumNames
              ? ''
              : 'WIFI_REASON_NO_AP_FOUND_IN_AUTHMODE_THRESHOLD');
  static const WifiFailedReason WIFI_REASON_NO_AP_FOUND_IN_RSSI_THRESHOLD =
      WifiFailedReason._(212,
          _omitEnumNames ? '' : 'WIFI_REASON_NO_AP_FOUND_IN_RSSI_THRESHOLD');

  static const $core.List<WifiFailedReason> values = <WifiFailedReason>[
    WIFI_REASON_DO_NOT_USE,
    WIFI_REASON_UNSPECIFIED,
    WIFI_REASON_AUTH_EXPIRE,
    WIFI_REASON_AUTH_LEAVE,
    WIFI_REASON_DISASSOC_DUE_TO_INACTIVITY,
    WIFI_REASON_ASSOC_TOOMANY,
    WIFI_REASON_CLASS2_FRAME_FROM_NONAUTH_STA,
    WIFI_REASON_CLASS3_FRAME_FROM_NONASSOC_STA,
    WIFI_REASON_ASSOC_LEAVE,
    WIFI_REASON_ASSOC_NOT_AUTHED,
    WIFI_REASON_DISASSOC_PWRCAP_BAD,
    WIFI_REASON_DISASSOC_SUPCHAN_BAD,
    WIFI_REASON_BSS_TRANSITION_DISASSOC,
    WIFI_REASON_IE_INVALID,
    WIFI_REASON_MIC_FAILURE,
    WIFI_REASON_4WAY_HANDSHAKE_TIMEOUT,
    WIFI_REASON_GROUP_KEY_UPDATE_TIMEOUT,
    WIFI_REASON_IE_IN_4WAY_DIFFERS,
    WIFI_REASON_GROUP_CIPHER_INVALID,
    WIFI_REASON_PAIRWISE_CIPHER_INVALID,
    WIFI_REASON_AKMP_INVALID,
    WIFI_REASON_UNSUPP_RSN_IE_VERSION,
    WIFI_REASON_INVALID_RSN_IE_CAP,
    WIFI_REASON_802_1X_AUTH_FAILED,
    WIFI_REASON_CIPHER_SUITE_REJECTED,
    WIFI_REASON_TDLS_PEER_UNREACHABLE,
    WIFI_REASON_TDLS_UNSPECIFIED,
    WIFI_REASON_SSP_REQUESTED_DISASSOC,
    WIFI_REASON_NO_SSP_ROAMING_AGREEMENT,
    WIFI_REASON_BAD_CIPHER_OR_AKM,
    WIFI_REASON_NOT_AUTHORIZED_THIS_LOCATION,
    WIFI_REASON_SERVICE_CHANGE_PERCLUDES_TS,
    WIFI_REASON_UNSPECIFIED_QOS,
    WIFI_REASON_NOT_ENOUGH_BANDWIDTH,
    WIFI_REASON_MISSING_ACKS,
    WIFI_REASON_EXCEEDED_TXOP,
    WIFI_REASON_STA_LEAVING,
    WIFI_REASON_END_BA,
    WIFI_REASON_UNKNOWN_BA,
    WIFI_REASON_TIMEOUT,
    WIFI_REASON_PEER_INITIATED,
    WIFI_REASON_AP_INITIATED,
    WIFI_REASON_INVALID_FT_ACTION_FRAME_COUNT,
    WIFI_REASON_INVALID_PMKID,
    WIFI_REASON_INVALID_MDE,
    WIFI_REASON_INVALID_FTE,
    WIFI_REASON_TRANSMISSION_LINK_ESTABLISH_FAILED,
    WIFI_REASON_ALTERATIVE_CHANNEL_OCCUPIED,
    WIFI_REASON_BEACON_TIMEOUT,
    WIFI_REASON_NO_AP_FOUND,
    WIFI_REASON_AUTH_FAIL,
    WIFI_REASON_ASSOC_FAIL,
    WIFI_REASON_HANDSHAKE_TIMEOUT,
    WIFI_REASON_CONNECTION_FAIL,
    WIFI_REASON_AP_TSF_RESET,
    WIFI_REASON_ROAMING,
    WIFI_REASON_ASSOC_COMEBACK_TIME_TOO_LONG,
    WIFI_REASON_SA_QUERY_TIMEOUT,
    WIFI_REASON_NO_AP_FOUND_W_COMPATIBLE_SECURITY,
    WIFI_REASON_NO_AP_FOUND_IN_AUTHMODE_THRESHOLD,
    WIFI_REASON_NO_AP_FOUND_IN_RSSI_THRESHOLD,
  ];

  static final $core.Map<$core.int, WifiFailedReason> _byValue =
      $pb.ProtobufEnum.initByValue(values);
  static WifiFailedReason? valueOf($core.int value) => _byValue[value];

  const WifiFailedReason._(super.value, super.name);
}

///
/// Must match typedef enum hdyConfigConnection_t
class ConnectionMode extends $pb.ProtobufEnum {
  static const ConnectionMode CONNECTION_MODE_NOT_SET =
      ConnectionMode._(0, _omitEnumNames ? '' : 'CONNECTION_MODE_NOT_SET');
  static const ConnectionMode CONNECTION_MODE_WIFI =
      ConnectionMode._(1, _omitEnumNames ? '' : 'CONNECTION_MODE_WIFI');
  static const ConnectionMode CONNECTION_MODE_BLE =
      ConnectionMode._(2, _omitEnumNames ? '' : 'CONNECTION_MODE_BLE');
  static const ConnectionMode CONNECTION_MODE_WIFI_AND_BLE =
      ConnectionMode._(3, _omitEnumNames ? '' : 'CONNECTION_MODE_WIFI_AND_BLE');
  static const ConnectionMode CONNECTION_MODE_OFFLINE =
      ConnectionMode._(4, _omitEnumNames ? '' : 'CONNECTION_MODE_OFFLINE');
  static const ConnectionMode CONNECTION_MODE_LEGACY_BLE =
      ConnectionMode._(5, _omitEnumNames ? '' : 'CONNECTION_MODE_LEGACY_BLE');
  static const ConnectionMode CONNECTION_MODE_FACTORY =
      ConnectionMode._(6, _omitEnumNames ? '' : 'CONNECTION_MODE_FACTORY');
  static const ConnectionMode CONNECTION_MODE_AUDIO =
      ConnectionMode._(7, _omitEnumNames ? '' : 'CONNECTION_MODE_AUDIO');

  static const $core.List<ConnectionMode> values = <ConnectionMode>[
    CONNECTION_MODE_NOT_SET,
    CONNECTION_MODE_WIFI,
    CONNECTION_MODE_BLE,
    CONNECTION_MODE_WIFI_AND_BLE,
    CONNECTION_MODE_OFFLINE,
    CONNECTION_MODE_LEGACY_BLE,
    CONNECTION_MODE_FACTORY,
    CONNECTION_MODE_AUDIO,
  ];

  static final $core.List<ConnectionMode?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 7);
  static ConnectionMode? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ConnectionMode._(super.value, super.name);
}

///
/// Must match hdy_socket_server_env_t
/// Added in 4.2
class ServerEnvironment extends $pb.ProtobufEnum {
  static const ServerEnvironment SOCKET_SERVER_ENV_PRODUCTION =
      ServerEnvironment._(
          0, _omitEnumNames ? '' : 'SOCKET_SERVER_ENV_PRODUCTION');
  static const ServerEnvironment SOCKET_SERVER_ENV_STAGING =
      ServerEnvironment._(1, _omitEnumNames ? '' : 'SOCKET_SERVER_ENV_STAGING');
  static const ServerEnvironment SOCKET_SERVER_ENV_DEVELOPMENT =
      ServerEnvironment._(
          2, _omitEnumNames ? '' : 'SOCKET_SERVER_ENV_DEVELOPMENT');
  static const ServerEnvironment SOCKET_SERVER_ENV_CUSTOM =
      ServerEnvironment._(3, _omitEnumNames ? '' : 'SOCKET_SERVER_ENV_CUSTOM');
  static const ServerEnvironment SOCKET_SERVER_ENV_FACTORY =
      ServerEnvironment._(4, _omitEnumNames ? '' : 'SOCKET_SERVER_ENV_FACTORY');

  static const $core.List<ServerEnvironment> values = <ServerEnvironment>[
    SOCKET_SERVER_ENV_PRODUCTION,
    SOCKET_SERVER_ENV_STAGING,
    SOCKET_SERVER_ENV_DEVELOPMENT,
    SOCKET_SERVER_ENV_CUSTOM,
    SOCKET_SERVER_ENV_FACTORY,
  ];

  static final $core.List<ServerEnvironment?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static ServerEnvironment? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ServerEnvironment._(super.value, super.name);
}

/// Added in 4.2
/// Must match hdyConfigCustomServerCertificateType_t
class CustomServerCertificateType extends $pb.ProtobufEnum {
  static const CustomServerCertificateType
      CUSTOM_SERVER_CERTIFICATE_TYPE_UNSPECIFIED =
      CustomServerCertificateType._(0,
          _omitEnumNames ? '' : 'CUSTOM_SERVER_CERTIFICATE_TYPE_UNSPECIFIED');
  static const CustomServerCertificateType CUSTOM_SERVER_CERTIFICATE_TYPE_OPEN =
      CustomServerCertificateType._(
          1, _omitEnumNames ? '' : 'CUSTOM_SERVER_CERTIFICATE_TYPE_OPEN');
  static const CustomServerCertificateType
      CUSTOM_SERVER_CERTIFICATE_TYPE_PUBLIC = CustomServerCertificateType._(
          5, _omitEnumNames ? '' : 'CUSTOM_SERVER_CERTIFICATE_TYPE_PUBLIC');

  static const $core.List<CustomServerCertificateType> values =
      <CustomServerCertificateType>[
    CUSTOM_SERVER_CERTIFICATE_TYPE_UNSPECIFIED,
    CUSTOM_SERVER_CERTIFICATE_TYPE_OPEN,
    CUSTOM_SERVER_CERTIFICATE_TYPE_PUBLIC,
  ];

  static final $core.Map<$core.int, CustomServerCertificateType> _byValue =
      $pb.ProtobufEnum.initByValue(values);
  static CustomServerCertificateType? valueOf($core.int value) =>
      _byValue[value];

  const CustomServerCertificateType._(super.value, super.name);
}

///
/// Must match hdyBleConnectionStatus_t
class BleState extends $pb.ProtobufEnum {
  static const BleState BLE_STATE_NOT_INITIALIZED =
      BleState._(0, _omitEnumNames ? '' : 'BLE_STATE_NOT_INITIALIZED');
  static const BleState BLE_STATE_INITIALIZING =
      BleState._(1, _omitEnumNames ? '' : 'BLE_STATE_INITIALIZING');
  static const BleState BLE_STATE_ADVERTISING =
      BleState._(2, _omitEnumNames ? '' : 'BLE_STATE_ADVERTISING');
  static const BleState BLE_STATE_CONNECTED =
      BleState._(3, _omitEnumNames ? '' : 'BLE_STATE_CONNECTED');

  static const $core.List<BleState> values = <BleState>[
    BLE_STATE_NOT_INITIALIZED,
    BLE_STATE_INITIALIZING,
    BLE_STATE_ADVERTISING,
    BLE_STATE_CONNECTED,
  ];

  static final $core.List<BleState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static BleState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const BleState._(super.value, super.name);
}

///  There is no need to set the transportation. This is handled in the FW.
/// /////////////////////// Div constants /////////////////////////
/// Added in FW4.1.0
class BatteryDriver extends $pb.ProtobufEnum {
  static const BatteryDriver BATTERY_DRIVER_NOT_SET =
      BatteryDriver._(0, _omitEnumNames ? '' : 'BATTERY_DRIVER_NOT_SET');
  static const BatteryDriver BATTERY_DRIVER_OH =
      BatteryDriver._(1, _omitEnumNames ? '' : 'BATTERY_DRIVER_OH');
  static const BatteryDriver BATTERY_DRIVER_H2 =
      BatteryDriver._(2, _omitEnumNames ? '' : 'BATTERY_DRIVER_H2');
  static const BatteryDriver BATTERY_DRIVER_H21 =
      BatteryDriver._(3, _omitEnumNames ? '' : 'BATTERY_DRIVER_H21');

  static const $core.List<BatteryDriver> values = <BatteryDriver>[
    BATTERY_DRIVER_NOT_SET,
    BATTERY_DRIVER_OH,
    BATTERY_DRIVER_H2,
    BATTERY_DRIVER_H21,
  ];

  static final $core.List<BatteryDriver?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static BatteryDriver? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const BatteryDriver._(super.value, super.name);
}

/// The SERVER's verdict on the device's firmware: what the device reports,
/// compared against the release this server would serve. The device itself can
/// never compute this - it has no notion of "latest".
/// Values match the online API's FirmwareStatus exactly, so the two surfaces
/// agree. NB! There is no "unknown" member: 0 is a real verdict, so a client
/// must decide "the server answered" from the PRESENCE of ResponseFwStatusGet,
/// never from its value.
class FirmwareStatus extends $pb.ProtobufEnum {
  static const FirmwareStatus FIRMWARE_STATUS_UP_TO_DATE =
      FirmwareStatus._(0, _omitEnumNames ? '' : 'FIRMWARE_STATUS_UP_TO_DATE');
  static const FirmwareStatus FIRMWARE_STATUS_UPDATE_AVAILABLE =
      FirmwareStatus._(
          1, _omitEnumNames ? '' : 'FIRMWARE_STATUS_UPDATE_AVAILABLE');
  static const FirmwareStatus FIRMWARE_STATUS_UPDATE_REQUIRED =
      FirmwareStatus._(
          2, _omitEnumNames ? '' : 'FIRMWARE_STATUS_UPDATE_REQUIRED');

  static const $core.List<FirmwareStatus> values = <FirmwareStatus>[
    FIRMWARE_STATUS_UP_TO_DATE,
    FIRMWARE_STATUS_UPDATE_AVAILABLE,
    FIRMWARE_STATUS_UPDATE_REQUIRED,
  ];

  static final $core.List<FirmwareStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static FirmwareStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const FirmwareStatus._(super.value, super.name);
}

///  The 3 different potential Idle timeout states
/// Added in FW4.1.0
class IdleTimeoutState extends $pb.ProtobufEnum {
  static const IdleTimeoutState IDLE_TIMEOUT_STATE_WARNING =
      IdleTimeoutState._(0, _omitEnumNames ? '' : 'IDLE_TIMEOUT_STATE_WARNING');
  static const IdleTimeoutState IDLE_TIMEOUT_STATE_CANCELLED =
      IdleTimeoutState._(
          1, _omitEnumNames ? '' : 'IDLE_TIMEOUT_STATE_CANCELLED');
  static const IdleTimeoutState IDLE_TIMEOUT_STATE_SLEEPING =
      IdleTimeoutState._(
          2, _omitEnumNames ? '' : 'IDLE_TIMEOUT_STATE_SLEEPING');

  static const $core.List<IdleTimeoutState> values = <IdleTimeoutState>[
    IDLE_TIMEOUT_STATE_WARNING,
    IDLE_TIMEOUT_STATE_CANCELLED,
    IDLE_TIMEOUT_STATE_SLEEPING,
  ];

  static final $core.List<IdleTimeoutState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static IdleTimeoutState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const IdleTimeoutState._(super.value, super.name);
}

///  Used for settings changed notifications
/// Added in FW4.1.0
class SettingType extends $pb.ProtobufEnum {
  static const SettingType SETTINGS_NOT_SET =
      SettingType._(0, _omitEnumNames ? '' : 'SETTINGS_NOT_SET');
  static const SettingType SETTINGS_BASE =
      SettingType._(1, _omitEnumNames ? '' : 'SETTINGS_BASE');
  static const SettingType SETTINGS_SLIDER =
      SettingType._(2, _omitEnumNames ? '' : 'SETTINGS_SLIDER');
  static const SettingType SETTINGS_LRA =
      SettingType._(3, _omitEnumNames ? '' : 'SETTINGS_LRA');
  static const SettingType SETTINGS_ERM =
      SettingType._(4, _omitEnumNames ? '' : 'SETTINGS_ERM');
  static const SettingType SETTINGS_BATTERY =
      SettingType._(5, _omitEnumNames ? '' : 'SETTINGS_BATTERY');
  static const SettingType SETTINGS_SERVER =
      SettingType._(6, _omitEnumNames ? '' : 'SETTINGS_SERVER');
  static const SettingType SETTINGS_SENSOR =
      SettingType._(7, _omitEnumNames ? '' : 'SETTINGS_SENSOR');
  static const SettingType SETTINGS_REGULATOR =
      SettingType._(8, _omitEnumNames ? '' : 'SETTINGS_REGULATOR');
  static const SettingType SETTINGS_HALL =
      SettingType._(9, _omitEnumNames ? '' : 'SETTINGS_HALL');

  static const $core.List<SettingType> values = <SettingType>[
    SETTINGS_NOT_SET,
    SETTINGS_BASE,
    SETTINGS_SLIDER,
    SETTINGS_LRA,
    SETTINGS_ERM,
    SETTINGS_BATTERY,
    SETTINGS_SERVER,
    SETTINGS_SENSOR,
    SETTINGS_REGULATOR,
    SETTINGS_HALL,
  ];

  static final $core.List<SettingType?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 9);
  static SettingType? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SettingType._(super.value, super.name);
}

/// Which strip side rules the master position when both are in contact
/// (RequestSettingsSensorSet). Values match the firmware's hdySensorMaster_t.
/// Added in FW4.3
class SensorMasterRule extends $pb.ProtobufEnum {
  static const SensorMasterRule SENSOR_MASTER_TOP =
      SensorMasterRule._(0, _omitEnumNames ? '' : 'SENSOR_MASTER_TOP');
  static const SensorMasterRule SENSOR_MASTER_BOTTOM =
      SensorMasterRule._(1, _omitEnumNames ? '' : 'SENSOR_MASTER_BOTTOM');
  static const SensorMasterRule SENSOR_MASTER_AVG =
      SensorMasterRule._(2, _omitEnumNames ? '' : 'SENSOR_MASTER_AVG');

  static const $core.List<SensorMasterRule> values = <SensorMasterRule>[
    SENSOR_MASTER_TOP,
    SENSOR_MASTER_BOTTOM,
    SENSOR_MASTER_AVG,
  ];

  static final $core.List<SensorMasterRule?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static SensorMasterRule? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SensorMasterRule._(super.value, super.name);
}

/// Slide diagnostics capture channel (RequestSlideDiag*)
/// Added in FW4.4
class SlideDiagChannel extends $pb.ProtobufEnum {
  static const SlideDiagChannel SLIDE_DIAG_CHANNEL_HALL =
      SlideDiagChannel._(0, _omitEnumNames ? '' : 'SLIDE_DIAG_CHANNEL_HALL');
  static const SlideDiagChannel SLIDE_DIAG_CHANNEL_REGULATOR =
      SlideDiagChannel._(
          1, _omitEnumNames ? '' : 'SLIDE_DIAG_CHANNEL_REGULATOR');
  static const SlideDiagChannel SLIDE_DIAG_CHANNEL_HSP =
      SlideDiagChannel._(2, _omitEnumNames ? '' : 'SLIDE_DIAG_CHANNEL_HSP');
  static const SlideDiagChannel SLIDE_DIAG_CHANNEL_SENSOR =
      SlideDiagChannel._(3, _omitEnumNames ? '' : 'SLIDE_DIAG_CHANNEL_SENSOR');

  static const $core.List<SlideDiagChannel> values = <SlideDiagChannel>[
    SLIDE_DIAG_CHANNEL_HALL,
    SLIDE_DIAG_CHANNEL_REGULATOR,
    SLIDE_DIAG_CHANNEL_HSP,
    SLIDE_DIAG_CHANNEL_SENSOR,
  ];

  static final $core.List<SlideDiagChannel?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static SlideDiagChannel? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SlideDiagChannel._(super.value, super.name);
}

/// Curated slide tuning profiles (RequestSlideProfileGet/Set). Definitions
/// live in firmware (hdy_slide_profiles.c); DIAG_TUNING_GUIDE.md mirrors them.
/// Added in FW4.4
class SlideProfile extends $pb.ProtobufEnum {
  static const SlideProfile SLIDE_PROFILE_BALANCED =
      SlideProfile._(0, _omitEnumNames ? '' : 'SLIDE_PROFILE_BALANCED');
  static const SlideProfile SLIDE_PROFILE_SILENT =
      SlideProfile._(1, _omitEnumNames ? '' : 'SLIDE_PROFILE_SILENT');
  static const SlideProfile SLIDE_PROFILE_SPORT =
      SlideProfile._(2, _omitEnumNames ? '' : 'SLIDE_PROFILE_SPORT');
  static const SlideProfile SLIDE_PROFILE_ACCURACY =
      SlideProfile._(3, _omitEnumNames ? '' : 'SLIDE_PROFILE_ACCURACY');
  static const SlideProfile SLIDE_PROFILE_CUSTOM =
      SlideProfile._(4, _omitEnumNames ? '' : 'SLIDE_PROFILE_CUSTOM');
  static const SlideProfile SLIDE_PROFILE_FLUID =
      SlideProfile._(5, _omitEnumNames ? '' : 'SLIDE_PROFILE_FLUID');

  /// User banks (FW4.4): store the live tuning with SlideProfileStore (854);
  /// selecting a slot loads its saved values (an EMPTY slot behaves as
  /// BALANCED). The curated profiles above are locked - slots are where user
  /// tunings live.
  static const SlideProfile SLIDE_PROFILE_CUSTOM_1 =
      SlideProfile._(6, _omitEnumNames ? '' : 'SLIDE_PROFILE_CUSTOM_1');
  static const SlideProfile SLIDE_PROFILE_CUSTOM_2 =
      SlideProfile._(7, _omitEnumNames ? '' : 'SLIDE_PROFILE_CUSTOM_2');

  /// Bare proportional controller (only kp; feedforward/trim/kick/deadband/
  /// slew and the whole turn pipeline off) - a clean baseline to tune up
  /// from. Locked curated profile, not a user slot. Added in FW4.4.
  /// RAW and PURE are BENCH BASELINES, not user profiles (2026-09-15): PURE cannot hold speed
  /// (98 of 278 mm/s at the fast tier, session AH) and RAW runs on kp alone. Keep them out of the
  /// profile picker; they stay on the wire for tuning tools.
  static const SlideProfile SLIDE_PROFILE_RAW =
      SlideProfile._(8, _omitEnumNames ? '' : 'SLIDE_PROFILE_RAW');

  /// PURE: open loop as a PRESET of existing fields (feedforward_gain 1, offset 0,
  /// every correction and turn stage 0) - target speed goes straight to the motor
  /// with nothing correcting it. The mechanics-only tuning baseline; RAW (bare kp,
  /// no feedforward) is the loop-only one. Turn staging is independent: set the
  /// turn_* params to stage reversals. Locked curated profile. Added in FW4.4.
  static const SlideProfile SLIDE_PROFILE_PURE =
      SlideProfile._(9, _omitEnumNames ? '' : 'SLIDE_PROFILE_PURE');

  static const $core.List<SlideProfile> values = <SlideProfile>[
    SLIDE_PROFILE_BALANCED,
    SLIDE_PROFILE_SILENT,
    SLIDE_PROFILE_SPORT,
    SLIDE_PROFILE_ACCURACY,
    SLIDE_PROFILE_CUSTOM,
    SLIDE_PROFILE_FLUID,
    SLIDE_PROFILE_CUSTOM_1,
    SLIDE_PROFILE_CUSTOM_2,
    SLIDE_PROFILE_RAW,
    SLIDE_PROFILE_PURE,
  ];

  static final $core.List<SlideProfile?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 9);
  static SlideProfile? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SlideProfile._(super.value, super.name);
}

/// Slide diagnostics capture state
/// Added in FW4.4
class SlideDiagState extends $pb.ProtobufEnum {
  static const SlideDiagState SLIDE_DIAG_STATE_DISABLED =
      SlideDiagState._(0, _omitEnumNames ? '' : 'SLIDE_DIAG_STATE_DISABLED');
  static const SlideDiagState SLIDE_DIAG_STATE_RUNNING =
      SlideDiagState._(1, _omitEnumNames ? '' : 'SLIDE_DIAG_STATE_RUNNING');
  static const SlideDiagState SLIDE_DIAG_STATE_STOPPED =
      SlideDiagState._(2, _omitEnumNames ? '' : 'SLIDE_DIAG_STATE_STOPPED');

  static const $core.List<SlideDiagState> values = <SlideDiagState>[
    SLIDE_DIAG_STATE_DISABLED,
    SLIDE_DIAG_STATE_RUNNING,
    SLIDE_DIAG_STATE_STOPPED,
  ];

  static final $core.List<SlideDiagState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static SlideDiagState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SlideDiagState._(super.value, super.name);
}

/// How sensor update notifications are delivered (RequestSensorNotificationSet)
/// Added in FW4.3
class SensorNotificationMode extends $pb.ProtobufEnum {
  static const SensorNotificationMode SENSOR_NOTIFICATION_MODE_ON_CHANGE =
      SensorNotificationMode._(
          0, _omitEnumNames ? '' : 'SENSOR_NOTIFICATION_MODE_ON_CHANGE');
  static const SensorNotificationMode SENSOR_NOTIFICATION_MODE_ON_INTERVAL =
      SensorNotificationMode._(
          1, _omitEnumNames ? '' : 'SENSOR_NOTIFICATION_MODE_ON_INTERVAL');

  static const $core.List<SensorNotificationMode> values =
      <SensorNotificationMode>[
    SENSOR_NOTIFICATION_MODE_ON_CHANGE,
    SENSOR_NOTIFICATION_MODE_ON_INTERVAL,
  ];

  static final $core.List<SensorNotificationMode?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 1);
  static SensorNotificationMode? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SensorNotificationMode._(super.value, super.name);
}

/// ///////////////////////////////////////////////////////////////////////////
/// MEMS force strip (ZSFS1001, S01 ribcage) - WORK IN PROGRESS.
/// NOT FINALIZED: everything from here to the end of the MEMS section (and the
/// MEMS requests 810-818 in messages.proto) may still change or be removed.
/// Nothing here is a committed API yet. Added in FW4.4; public since 2026-10-08
/// ///////////////////////////////////////////////////////////////////////////
/// How the MEMS backend reduces the per-cell force vector to the ONE position
/// SensorState reports (position_abs/position_rel master = side A). Values match
/// the firmware's hdySensorMethod_t. EVERY method is computed every sweep and
/// published in SensorForce.candidate_rel, so a client can compare them live;
/// settings mems_method (2014) picks the one that feeds the position fields.
/// All methods share one mapping from a cell coordinate x (x = h means "at cell
/// h"): rel = (x+1)/count, mm = (offset_um + x*pitch_um)/1000 - so HIGHEST
/// reproduces the IR numbers and switching methods never shifts a reading by a
/// fraction of a pitch. Added 2026-10-06
class MemsPositionMethod extends $pb.ProtobufEnum {
  static const MemsPositionMethod MEMS_POSITION_HIGHEST =
      MemsPositionMethod._(0, _omitEnumNames ? '' : 'MEMS_POSITION_HIGHEST');
  static const MemsPositionMethod MEMS_POSITION_HIGHEST_INTERP =
      MemsPositionMethod._(
          1, _omitEnumNames ? '' : 'MEMS_POSITION_HIGHEST_INTERP');
  static const MemsPositionMethod MEMS_POSITION_CENTROID =
      MemsPositionMethod._(2, _omitEnumNames ? '' : 'MEMS_POSITION_CENTROID');
  static const MemsPositionMethod MEMS_POSITION_PEAK =
      MemsPositionMethod._(3, _omitEnumNames ? '' : 'MEMS_POSITION_PEAK');

  static const $core.List<MemsPositionMethod> values = <MemsPositionMethod>[
    MEMS_POSITION_HIGHEST,
    MEMS_POSITION_HIGHEST_INTERP,
    MEMS_POSITION_CENTROID,
    MEMS_POSITION_PEAK,
  ];

  static final $core.List<MemsPositionMethod?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static MemsPositionMethod? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MemsPositionMethod._(super.value, super.name);
}

class MemsTestType extends $pb.ProtobufEnum {
  static const MemsTestType MEMS_TEST_BENCH =
      MemsTestType._(0, _omitEnumNames ? '' : 'MEMS_TEST_BENCH');
  static const MemsTestType MEMS_TEST_FIFO =
      MemsTestType._(1, _omitEnumNames ? '' : 'MEMS_TEST_FIFO');

  static const $core.List<MemsTestType> values = <MemsTestType>[
    MEMS_TEST_BENCH,
    MEMS_TEST_FIFO,
  ];

  static final $core.List<MemsTestType?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 1);
  static MemsTestType? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MemsTestType._(super.value, super.name);
}

class MemsTestState extends $pb.ProtobufEnum {
  static const MemsTestState MEMS_TEST_STATE_IDLE =
      MemsTestState._(0, _omitEnumNames ? '' : 'MEMS_TEST_STATE_IDLE');
  static const MemsTestState MEMS_TEST_STATE_RUNNING =
      MemsTestState._(1, _omitEnumNames ? '' : 'MEMS_TEST_STATE_RUNNING');
  static const MemsTestState MEMS_TEST_STATE_DONE =
      MemsTestState._(2, _omitEnumNames ? '' : 'MEMS_TEST_STATE_DONE');
  static const MemsTestState MEMS_TEST_STATE_FAILED =
      MemsTestState._(3, _omitEnumNames ? '' : 'MEMS_TEST_STATE_FAILED');

  static const $core.List<MemsTestState> values = <MemsTestState>[
    MEMS_TEST_STATE_IDLE,
    MEMS_TEST_STATE_RUNNING,
    MEMS_TEST_STATE_DONE,
    MEMS_TEST_STATE_FAILED,
  ];

  static final $core.List<MemsTestState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static MemsTestState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MemsTestState._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
