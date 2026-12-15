import 'bluetooth_support_stub.dart'
    if (dart.library.js_interop) 'bluetooth_support_web.dart'
    as platform;

bool get bluetoothSupported => platform.bluetoothSupported;

const bluetoothUnavailable =
    'Web Bluetooth is unavailable in this browser. Try Chrome or Edge on a supported device, or choose another connection in Settings.';
