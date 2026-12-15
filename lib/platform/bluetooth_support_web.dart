import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;

/// Probe the API without requesting a device or permission.
bool get bluetoothSupported {
  try {
    final bluetooth = web.window.navigator.getProperty<JSObject?>(
      'bluetooth'.toJS,
    );
    return bluetooth != null &&
        !bluetooth.getProperty<JSAny?>('requestDevice'.toJS).isUndefinedOrNull;
  } catch (_) {
    return false;
  }
}
