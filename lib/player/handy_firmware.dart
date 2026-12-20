import 'package:pub_semver/pub_semver.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';

const minimumHandyFirmware = '4.4';
const handyFirmwareRequirement =
    'Requires the latest Handy $minimumHandyFirmware firmware or newer.';

class HandyFirmwareException implements Exception {
  const HandyFirmwareException(this.message);
  const HandyFirmwareException.unverified()
    : message =
          'Could not verify the Handy firmware. $handyFirmwareRequirement Check the device and reconnect.';
  const HandyFirmwareException.unsupported()
    : message =
          'Update your Handy before connecting. $handyFirmwareRequirement';

  final String message;

  @override
  String toString() => message;
}

ResponsePublicInfoGet verifiedHandyInfo(Response? reply) {
  // Firmware 4.3 does not implement the public version query.
  if (reply?.error.code == HandyErrorCodes.ERROR_UNKNOWN_REQUEST_TYPE.value) {
    throw const HandyFirmwareException.unsupported();
  }
  if (reply == null || reply.hasError() || !reply.hasResponsePublicInfoGet()) {
    throw const HandyFirmwareException.unverified();
  }
  final info = reply.responsePublicInfoGet;
  requireHandyFirmware(info.fwVersion);
  return info;
}

/// Bluetooth, LAN and the Handy Web API must identify a supported device
/// before clock sync, range changes or a playback session can begin.
void requireHandyFirmware(String reported) {
  final raw = reported.trim().replaceFirst(RegExp(r'^[vV]'), '');
  final version = RegExp(r'^\d+\.\d+$').hasMatch(raw) ? '$raw.0' : raw;
  final Version parsed;
  try {
    parsed = Version.parse(version);
  } on FormatException {
    throw const HandyFirmwareException.unverified();
  }
  if (parsed < Version.parse('$minimumHandyFirmware.0')) {
    throw HandyFirmwareException(
      'Handy firmware $raw is unsupported. $handyFirmwareRequirement',
    );
  }
}
