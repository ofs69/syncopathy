import 'dart:async';

import 'package:signals/signals.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/model/battery_model.dart';

/// Optional BLE reads must never hold up clock sync or playback.
class HandyTelemetry {
  HandyTelemetry(this._request);

  final Future<Response?> Function(Request) _request;
  final power = signal<PowerStatus?>(null);
  final details = signal<String>('');
  ResponseCapabilitiesGet? _caps;
  Timer? _timer;
  bool _disposed = false;
  int _misses = 0;

  void start(ResponseCapabilitiesGet caps) {
    _caps = caps;
    if (caps.battery || caps.usbVoltageMeasure) unawaited(_poll());
    unawaited(_readDetails(caps));
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }

  void batteryChanged(BatteryState state) {
    final caps = _caps;
    if (_disposed || caps == null) return;
    _misses = 0;
    power.value = powerStatus(caps, state);
  }

  Future<Response?> _read(Request request) async {
    if (_disposed) return null;
    try {
      final reply = await _request(request);
      if (_disposed || reply == null || reply.hasError()) return null;
      return reply;
    } on TimeoutException {
      Logger.debug('Handy ${request.whichParams().name} timed out');
      return null;
    }
  }

  Future<void> _poll() async {
    final result = await _read(Request(requestBatteryGet: RequestBatteryGet()));
    if (_disposed) return;
    if (result != null && result.responseBatteryGet.hasState()) {
      batteryChanged(result.responseBatteryGet.state);
    } else if (++_misses >= 3) {
      power.value = null;
    }
    // Schedule after completion so a slow request can't overlap the next one.
    _timer = Timer(Duration(seconds: _misses >= 3 ? 15 : 3), _poll);
  }

  Future<void> _readDetails(ResponseCapabilitiesGet caps) async {
    // Older firmware answers PublicInfoGet with ERROR_UNKNOWN_REQUEST_TYPE.
    // Avoid probing further 4.4 features or falling back to private identifiers.
    final reply = await _read(
      Request(requestPublicInfoGet: RequestPublicInfoGet()),
    );
    if (reply == null || !reply.hasResponsePublicInfoGet()) return;
    final info = reply.responsePublicInfoGet;
    final lines = [
      if (info.fwVersion.isNotEmpty) 'Firmware ${info.fwVersion}',
      if (info.hwModelNumber != 0)
        'Model ${info.hwModelNumber}.${info.hwModelVariantNumber}',
    ];
    details.value = lines.join(' · ');
    if (caps.slider == 0) return;
    final profileReply = await _read(
      Request(requestSlideProfileGet: RequestSlideProfileGet()),
    );
    if (profileReply == null || !profileReply.hasResponseSlideProfileGet()) {
      return;
    }
    final selected = profileReply.responseSlideProfileGet;
    final name = selected.profile.name
        .replaceFirst('SLIDE_PROFILE_', '')
        .replaceAll('_', ' ')
        .toLowerCase();
    final profile =
        'Slide profile $name${selected.modified ? " (modified)" : ""}';
    final header = [if (lines.isNotEmpty) lines.join(' · '), profile];
    details.value = header.join('\n');
    final cal = await _read(
      Request(requestFfCalibrationGet: RequestFfCalibrationGet()),
    );
    if (cal == null || !cal.responseFfCalibrationGet.hasState()) return;
    final state = cal.responseFfCalibrationGet.state;
    final active =
        state.applied &&
        (state.profileMask & (1 << selected.profile.value)) != 0;
    header.add(
      state.running
          ? 'Maintenance in progress'
          : active
          ? 'Calibration active for this profile'
          : 'Calibration inactive for this profile',
    );
    details.value = header.join('\n');
  }
}
