# Handy Bluetooth field notes

These observations come from one Handy in Bluetooth pairing mode on Windows on 2026-12-15. The firmware version was unavailable. The test drove the Flutter app's Simple Mode connection controls with in-memory settings, a paused empty player and Home Mode off. It used the real HSP backend, protobuf worker and Windows Bluetooth plugin. No media or script was loaded.

## Discovery and reconnects

| Universal BLE | Cycle | First matching scan result | GATT ready | App ready | Mean clock round trip |
| --- | --- | ---: | ---: | ---: | ---: |
| 2.3.0 | Baseline connect | 19.73 s | 22.04 s | 24.57 s | 82 ms |
| 2.3.0 | Baseline reconnect | 17.86 s | 20.18 s | 22.65 s | 83 ms |
| 3.1.0 | First connect | 0.16 s | 2.48 s | 5.10 s | 82 ms |
| 3.1.0 | First reconnect | 29.89 s | 34.48 s | 37.06 s | 83 ms |
| 3.1.0 | Second connect | 15.54 s | 17.86 s | 20.43 s | 82 ms |
| 3.1.0 | Second reconnect | 3.68 s | 6.06 s | 8.63 s | 82 ms |

Scan and GATT times start at the beginning of the scan. App readiness includes the simulated button press, polling for the UI state and clock synchronization. The app deliberately waits one second between connection and GATT discovery. These small samples show variability and do not establish a speed advantage for either plugin version.

- An earlier 2.3.0 scan expired after 30 seconds. On the first 3.1.0 reconnect, the initial connection attempt failed after the device finally appeared. The second attempt succeeded on the same scan result. The old 30-second deadline would have expired during connection. The Windows deadline is now 45 seconds, including GATT discovery. The trace cannot distinguish a delay in advertising from a delay in Windows reporting the device.
- All four 3.1.0 cycles reached the connected UI, displayed matching power readings in Settings and the toolbar tooltip, and cleared them on disconnect. The HSP state check returned stopped with zero points each time. Setup included clock synchronization, a buffer flush and an empty stream setup. No stroke-range write, position command or playback request was observed.
- Windows negotiated an ATT MTU of 512 in both cycles that queried it. The device also advertised 512 in `CapabilitiesGet`. That field is a maximum. A different host can negotiate a smaller value.

### Five-second flashing after disconnect

After the final 3.1.0 session, the operator saw the Handy flashing and the Windows Bluetooth count briefly dropping from one to zero about every five seconds. The app trace ended in a deliberate disconnect and clean exit. No Syncopathy or hardware-test process was running when checked. The test used the default of automatic reconnect disabled.

The first 42-second passive watch and a 33-second active scan saw no matching advertisements or connected Handy. A separate 40-second Windows event watch saw other BLE traffic but no matching Handy advertisements or device events. Over another 36 seconds, the Windows connected-device watchers reported zero BLE and Classic connections and no changes. These observations did not identify a reconnecting client. The Windows UI count alone cannot identify the device or establish a GATT connection.

**Advertising resumed without user intervention.** The operator did not restart or change the Handy. With Syncopathy still closed, a later Windows scan detected the Handy service UUID within 117 ms of starting. Over 100 seconds it received 3,417 matching packets, including 2,287 with the service UUID. No gap between matching packets exceeded 500 ms. The app did not reconnect. The gap between observation windows means we did not capture the transition or identify its cause. No recovery procedure was tested.

If this recurs, keep the app closed and correlate the device's indicator with timestamped service advertisements and Windows connection events. Check whether the count still changes while the Handy is powered off. Keep the symptom separate from the slow discovery measurements above until the same transition is captured.

## RPC behavior observed on the device

The initial probe sent one request at a time through the Flutter BLE adapter and protobuf worker. Sizes include the RPC envelope. Field numbers come from [handy_rpc.proto](../protos/handy_rpc.proto).

| Request | Field | Reply | Handling |
| --- | ---: | --- | --- |
| `CapabilitiesGet` | 713 | 35 bytes | One slider and a battery. USB voltage and temperature capabilities were false. |
| `BatteryGet` | 710 | 31 bytes | Battery percentage and pack voltage were populated. Both unsupported measurements read zero. |
| `PublicInfoGet` | 718 | 36 bytes, error 100000 | Skip the remaining optional probes for this connection. |
| `SlideProfileGet` | 2019 | 36 bytes, error 100000 | Hide profile details. |
| `FfCalibrationGet` | 859 | 36 bytes, error 100000 | Hide calibration details. |
| `SettingsRegulatorGet` | 2015 | 36 bytes, error 100000 | Excluded from the normal connection sequence. |
| `HspStateGet` | 867 | 28 bytes in the probe, 30 after stream setup | The link still answered after all four unsupported requests. |

**An unknown RPC can return a valid response with no result.** The reply carried the correct request ID, `whichResult() == notSet` and `error.code == 100000` (`ERROR_UNKNOWN_REQUEST_TYPE`). Check the error and result before using protobuf defaults. This does not tell us the exact firmware revision. Do not query private identifiers to work around a missing public response.

**Power reads can be slower than clock reads.** Ten battery reads across the four 3.1.0 cycles took 119–187 ms. The average clock round trip was 82–83 ms per cycle. Keep battery polling separate from clock setup and schedule each poll after the preceding one completes. A missing reply should not disable polling permanently.

## Compatibility rules and regression tests

These rules come from the [message definitions](../protos/messages.proto), the plugin and synthetic tests. The device did not exercise the successful firmware 4.4 paths.

- On USB-only hardware, a zero battery level can mean the device has no battery. Gate percentage, temperature and USB supply values on their capabilities. A connected charger can be idle. Use `charging` for the charging indicator.
- For a supported slide profile, check both `applied` and bit `1 << profile.value` in `profile_mask`. A saved calibration can be inactive for the current profile. A zero last-run timestamp gives no evidence of a successful run.
- A single ATT notification has at most `MTU - 3` bytes of value payload, or 509 bytes at MTU 512. The protocol warns that oversized diagnostic notifications can arrive truncated. No truncation was seen here. A synthetic truncated frame followed by a valid frame checks decoder recovery. Web Bluetooth exposes no negotiated MTU.
- Universal BLE 3's automatic queue permits parallel writes on Windows and macOS. Syncopathy selects `QueueType.perDevice` to preserve HSP command order for writes without a GATT response. The [queue test](../test/player/ble_write_order_test.dart) holds one write open and verifies that another device can proceed while the next write to the same device waits.
- In Universal BLE 3.1.0, `rx.notifications.unsubscribe()` and `rx.unsubscribe()` both disable the same GATT subscription. Calling the first once was sufficient in the second pair of hardware cycles.
- [Telemetry tests](../test/player/handy_telemetry_test.dart) cover partial support, timeout recovery, stale readings, USB-only power, calibration masks and malformed frames. The Chrome suite uses simulated responses. Physical Web Bluetooth, motion and synchronization during playback remain unverified.

## Reading a trace

Build with `--dart-define=TRACE_HANDY_BLE=true` to enable the optional trace. The Windows MTU query runs only with tracing enabled. The regular app uses its normal startup settings. For a stationary hardware test, use an isolated session with Home Mode and auto-home disabled and no script loaded.

Compare `BLE scan candidate`, `BLE scan connected` and `BLE scan GATT ready` before investigating RPC latency. The scan clock resets each time. `BLE RX` reports the incoming frame length before asynchronous decoding. A request timing includes serialization, queueing, the round trip and decoding. Notifications and multiple replies can interleave, so adjacent length and timing lines alone cannot identify a request. Match the response ID in the decoder. A `BLE TX` entry for a fire-and-forget command records submission only.

Record the OS, plugin version, capability flags, request name, result or error code, and timing for future comparisons. Keep device addresses, names, connection keys and raw payloads out of shared traces.
