import 'package:pub_semver/pub_semver.dart';

const minimumHandyFirmware = '4.4';
const handyFirmwareRequirement =
    'Requires Handy firmware $minimumHandyFirmware or later.';

class HandyFirmwareException implements Exception {
  const HandyFirmwareException(this.message);
  const HandyFirmwareException.unverified()
    : message =
          'Could not verify the Handy firmware. $handyFirmwareRequirement Check the device and reconnect.';
  const HandyFirmwareException.unsupported()
    : message =
          'Update the Handy to firmware $minimumHandyFirmware or later before connecting.';

  final String message;

  @override
  String toString() => message;
}

/// Both Bluetooth and the Handy Web API must identify a supported device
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
      'Handy firmware $raw is unsupported. Update to $minimumHandyFirmware or later before connecting.',
    );
  }
}
