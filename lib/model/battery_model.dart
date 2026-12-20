import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';

class BatteryModel {
  final power = signal<PowerStatus?>(null);
}

/// USB-only models also answer BatteryGet, with zeroes in the battery fields.
typedef PowerStatus = ({
  int? level,
  bool charging,
  bool warning,
  String details,
});

PowerStatus? powerStatus(ResponseCapabilitiesGet caps, BatteryState state) {
  if (!caps.battery && !caps.usbVoltageMeasure) return null;
  final level = caps.battery ? state.level.clamp(0, 100) : null;
  final warnings = [
    if (state.notSupportedCharger) 'Unsupported charger',
    if (state.chargerFaultDetected) 'Charger fault',
    if (state.shutDownVoltageDetected)
      'Shutting down due to low voltage'
    else if (state.lowVoltageDetected)
      'Low voltage',
  ];
  final charging = caps.battery && state.charging;
  final details = [
    ...warnings,
    if (level != null) 'Battery $level%',
    if (charging)
      'Charging'
    else if (caps.battery && state.chargerConnected)
      state.chargingComplete ? 'Fully charged' : 'Charger connected',
    if (caps.battery &&
        state.batteryVoltage.isFinite &&
        state.batteryVoltage > 0)
      'Battery voltage ${state.batteryVoltage.toStringAsFixed(2)} V',
    if (caps.battery &&
        caps.batteryTemperatureMeasure &&
        state.hasBatteryTemperature() &&
        state.batteryTemperature.isFinite)
      'Battery temperature ${state.batteryTemperature.toStringAsFixed(1)} °C',
    if (caps.usbVoltageMeasure &&
        state.usbVoltage.isFinite &&
        state.usbVoltage > 0)
      'USB supply ${state.usbVoltage.toStringAsFixed(2)} V',
  ];
  if (details.isEmpty) return null;
  return (
    level: level,
    charging: charging,
    warning: warnings.isNotEmpty,
    details: details.join('\n'),
  );
}
