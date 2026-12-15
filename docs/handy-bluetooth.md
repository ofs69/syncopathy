# Handy Bluetooth field notes

These observations come from one Handy in Bluetooth pairing mode on Windows on 2026-12-15. The owner identified the original firmware as 4.3. After the update, public RPC reported `4.4.0+ff286564`, model 4.0. Idle tests used the Flutter app's Simple Mode controls, in-memory settings, a paused empty player and Home Mode off. Separate probes used the app's BLE transport and protobuf worker.

## Supported firmware

Syncopathy requires **4.4 or newer** for direct Handy connections on desktop and in the browser. The older measurements below are historical. The Bluetooth handshake now starts with `PublicInfoGet` before reading the range or synchronizing clocks. A device that rejects that request needs an update. A missing notification is reported as a transport failure. A missing or malformed version also blocks setup. The app reuses the verified response for telemetry.

The Wi-Fi backend checks `/info` first and waits for both server and device clock synchronization before publishing a ready connection. The [Handy v3 API](https://www.handyfeeling.com/api/handy-rest/v3/docs/spec.yaml) defines the synchronous `GET /hstp/clocksync?s=true` request. Previously the connected-state check skipped that request during initialization. [Firmware tests](../test/player/handy_firmware_test.dart) cover Wi-Fi using simulated responses. Offline playback and Buttplug do not use this check.

## Discovery and reconnects on 4.3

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

### Firmware 4.4 follow-up

All three idle Simple Mode cycles on Universal BLE 3.1.0 reached the connected UI, displayed firmware, profile, calibration and battery status, then cleared the power indicator on disconnect. The first matching scan results arrived after 0.18, 28.51 and 0.22 seconds. The UI was ready after 5.10, 33.51 and 5.09 seconds. The mean clock round trips were 81, 82 and 82 ms. A subsequent scan timed out at 45 seconds. A later retry found the service in 113 ms.

The operator saw the flashing again. Windows reported four brief BLE connections during a 14.35 s gap in Handy advertising. The operator confirmed spontaneous recovery. For the following checks a passive watcher matched the Windows connected-device list to the Handy's advertised service address in memory.

| Transport | First Windows removal | Subsequent appearances | Final Windows removal |
| --- | --- | ---: | --- |
| Native, stopped buffer test, no MTU query | 14:45:08.216 | 24 | 14:46:33.412 |
| Web Bluetooth, setup timed out | 14:50:09.002 | 6 | 14:50:30.303 |
| Web Bluetooth, traced read retry | 14:52:53.766 | 0 | 14:52:53.766 |
| Web Bluetooth, write mode comparison | 14:54:42.967 | 26 | 14:56:15.265 |
| Native, interrupted approach | 15:04:40.517 | 15 | 15:05:33.681 |
| Native, completed center playback | 15:07:07.543 | 16 | 15:08:04.483 |
| Native, video clock and center playback | 15:18:49.734 | 14 | 15:19:39.463 |
| Native, video clock and mixed reversals | 15:23:50.143 | 7 | 15:24:14.983 |
| Web A, 2.3.0 scan | 15:43:26.405 | 21 | 15:44:41.889 |
| Web B, 3.1.0 scan | 15:45:13.507 | 0 | 15:45:13.507 |
| Web C, 3.1.0 direct picker | 15:45:39.977 | 7 | 15:46:04.750 |
| Web D, plain JavaScript | 15:46:55.377 | 17 | 15:47:57.524 |

The native runner returned from disconnect at 14:44:54.972 and exited. Windows first removed the Handy 13.2 s later and last removed it 98.4 s after the local disconnect. Typically the same Handy reappeared within 0.1–0.2 s and disappeared about 3.5 s later. Advertisements resumed and the device stayed off the connected list for the remainder of each watch. These are Windows endpoint events. They do not prove a new GATT session or identify the initiator. Neither playback nor the optional MTU probe was necessary to reproduce the symptom.

The owner also tested another Bluetooth host and reports that the cycling occurs only on Windows. The leading hypothesis is an interaction between the Handy firmware and the Windows Bluetooth stack. The observations do not isolate which side initiates the transitions or establish whether the missing browser replies share this cause.

Universal BLE 3.1.0 for Windows schedules WinRT cleanup in `DisposeConnectionAsync` and reports a local disconnect before that work necessarily completes. [Microsoft's GATT client documentation](https://learn.microsoft.com/en-us/windows/apps/develop/devices-sensors/gatt-client) describes delayed link release after all clients release their references. This explains why app and Windows timestamps can differ. The repeating transitions remain unexplained.

To reproduce, start `./tool/handy_ble/watch.ps1 -Seconds 180` in Windows PowerShell before connecting. Wait for a service advertisement, connect once, disconnect and leave the app idle. The watcher compiles into `build/handy_ble`, observes passively and logs no device identifiers. An unmatched endpoint may have connected before the watcher learned its address. Passive scans can have gaps even when Windows reports no connection.

### Web Bluetooth on Windows

The first three user-selected connections reached GATT discovery. None completed RPC setup. In the two instrumented runs the browser enabled notifications, accepted a nine-byte `SliderStrokeGet` request and never delivered a characteristic change event. A subsequent `CapabilitiesGet` also timed out. The final check matched the initial request against the expected protobuf bytes and verified the TX and RX UUIDs. The TX characteristic advertised both write modes and RX advertised notify. Acknowledged, unacknowledged and legacy writes of the same read request, followed by renewing the subscription and trying again, produced zero browser notifications. No playback command was issued.

Browser write completion alone cannot establish that the Handy processed the RPC. The missing event precedes Dart decoding. The tests do not locate the loss between the device, Windows and the browser. The app keeps its normal write mode and reports a missing reply separately from failed discovery.

#### Working browser baseline and migration review

The owner reported successful Windows Web Bluetooth playback on the deployed build with firmware 4.3. The [deployment log](https://github.com/ofs69/syncopathy-web/actions/runs/49523406486) identifies Syncopathy `776c38ba` and Universal BLE 2.3.0. The first failed local probes used 3.1.0 and firmware 4.4. Both lockfiles resolve `flutter_web_bluetooth` 1.2.0. Neither the plugin nor the firmware has been isolated as the cause.

- The [2.3.0](https://pub.dev/packages/universal_ble/versions/2.3.0) and [3.1.0](https://pub.dev/packages/universal_ble/versions/3.1.0) client instructions agree on the relevant sequence. Syncopathy includes the Handy service in the chooser filter, resolves both characteristics under that service, listens on RX, awaits notification subscription and then writes to TX. Web Bluetooth controls MTU negotiation. The 3.1.0 subscription flag reflects local bookkeeping after the platform call succeeds. Only an incoming event establishes delivery.
- In the two published source archives, `UniversalBleWeb.setNotifiable` and `writeValue` are identical. The [3.x changes](https://pub.dev/packages/universal_ble/versions/3.1.0/changelog) include advertisement cleanup before connection, cancellation handling, and protection against stale discovery results. Web already serializes commands per device with the automatic queue. The direct `requestDevice` picker bypasses advertisement watching but uses the same browser chooser and GATT methods.

#### Controlled browser comparison on 4.4

The four checks used one local origin, one Windows host and the same Handy. The operator selected the device once per check. Between runs the page waited for two successive five-second Windows samples with fresh service advertisements and no connected BLE devices. Each check connected once, waited one second, resolved TX and RX, subscribed to notifications, and submitted exactly one `SliderStrokeGet` without a GATT write response. The browser verified the nine outgoing bytes `08 01 12 05 10 01 c2 34 00` and listened on the subscribed characteristic for five seconds. The tests sent no movement, settings, or clock commands.

| Check | Client | Browser RX events | Dart RX events | Windows reappearances after disconnect |
| --- | --- | ---: | ---: | ---: |
| A | Universal BLE 2.3.0, scan | 0 | 0 | 21 |
| B | Universal BLE 3.1.0, scan | 0 | 0 | 0 |
| C | Universal BLE 3.1.0, direct picker | 0 | 0 | 7 |
| D | Plain JavaScript Web Bluetooth | 0 | — | 17 |

The two Flutter builds used the global queue and identical dependency versions apart from Universal BLE. All four clients decoded a simulated response in headless Chrome. On hardware, all four notification subscriptions and writes resolved successfully but none produced a browser RX event. In a separate Windows native run the same request received a 26-byte reply in 116 ms. B timed out without subsequent cycling. D reproduced both symptoms with no Flutter or plugin code loaded.

A plugin rollback alone is unlikely to restore delivery. The earlier success on 4.3 is operator-reported. No controlled firmware downgrade was attempted. The next comparison would run the [standalone browser probe](../tool/handy_ble/web_bluetooth_probe.html) on another host with the same firmware. Serve the directory on localhost or HTTPS, open the page in a Web Bluetooth browser, and choose the device once. The probe counts raw events without storing identifiers or checking reply contents. A separate small-response comparison could use `SlideProfileGet` (11 bytes on native). The current results do not establish an MTU problem.

#### Firmware evidence

The [public RPC protocol](https://gitlab.com/sweettechas/public/handy-public-rpc) exposes the installed build and feature flags through `PublicInfoGet`. `FwStatusGet` is a server-side update verdict. Neither returns a firmware image. `NotificationBleStatusChanged` contains only the BLE state. The detailed disconnect field in `NotificationConnectedChanged` describes server sessions, so it cannot identify who terminated a local GATT link. The [manufacturer's update guide](https://intercom.help/ohdoki/en/articles/12161275-updating-your-handy-2) describes updating over Wi-Fi. No public image or source for `4.4.0+ff286564` was found in the [vendor's public projects](https://gitlab.com/sweettechas/public).

## RPC behavior on 4.3 before the firmware requirement

The initial probe sent one request at a time through the Flutter BLE adapter and protobuf worker. Sizes include the RPC envelope. Field numbers come from [handy_rpc.proto](../protos/handy_rpc.proto).

| Request | Field | Reply | Handling |
| --- | ---: | --- | --- |
| `CapabilitiesGet` | 713 | 35 bytes | One slider and a battery. USB voltage and temperature capabilities were false. |
| `BatteryGet` | 710 | 31 bytes | Battery percentage and pack voltage were populated. Both unsupported measurements read zero. |
| `PublicInfoGet` | 718 | 36 bytes, error 100000 | The current app stops setup here. |
| `SlideProfileGet` | 2019 | 36 bytes, error 100000 | Hide profile details. |
| `FfCalibrationGet` | 859 | 36 bytes, error 100000 | Hide calibration details. |
| `SettingsRegulatorGet` | 2015 | 36 bytes, error 100000 | Excluded from the normal connection sequence. |
| `HspStateGet` | 867 | 28 bytes in the probe, 30 after stream setup | The link still answered after all four unsupported requests. |

**An unknown RPC can return a valid response with no result.** The reply carried the correct request ID, `whichResult() == notSet` and `error.code == 100000` (`ERROR_UNKNOWN_REQUEST_TYPE`). Check the error and result before using protobuf defaults. This does not tell us the exact firmware revision. Do not query private identifiers to work around a missing public response.

**Power reads can be slower than clock reads.** Ten battery reads across the four 3.1.0 cycles took 119–187 ms. The average clock round trip was 82–83 ms per cycle. Keep battery polling separate from clock setup and schedule each poll after the preceding one completes. A missing reply should not disable polling permanently.

## RPC behavior on 4.4

| Request | Reply size | Result on this device |
| --- | ---: | --- |
| `CapabilitiesGet` | 43 bytes | One slider, battery, USB voltage and battery temperature supported. Maximum MTU 512, also observed on Windows. |
| `BatteryGet` | 31 bytes | Battery percentage and pack voltage populated. No charger. USB voltage and temperature getters returned zero. The UI showed neither measurement. |
| `PublicInfoGet` | 41 bytes | Firmware and model available without a private identifier. |
| `SlideProfileGet` | 11 bytes | Balanced, unmodified, also the boot profile. |
| `FfCalibrationGet` | 24 bytes | Inactive, empty profile mask, no earlier run reported. |
| `SettingsRegulatorGet` | 372 bytes | Default settings, catch-up factor 1.25. Probe only. |
| `HspStateGet` | 33 bytes before setup | Stopped. After setup the reported capacity was 100,000 points. |

With playback stopped, three batches of 15 points produced totals of 15, 30 and 45. The echoed tail indices were 15, 30 and 45 with thresholds of 0, 15 and 30. These are the values sent by the client. A flush returned the buffer to zero. Slider feedback remained at 6.67 mm and zero speed. Jitter filtering and script-speed mode were off after setup.

**Script timing and measured speed.** The reported stroke was 3.00–120.66 mm. After a 600 ms hold at the lower end, the first scripted change was from 0% to 3% over 1 s, about 3.53 mm/s on average. One `SliderStateGet` sample reported 5.67 mm and 37.22 mm/s. The harness stopped and flushed the script. It verified zero points and zero speed at 6.67 mm, a total displacement of 3.67 mm.

The harness used a conservative 12 mm/s abort threshold. This was below the approximate 15 mm/s minimum speed mentioned in the [jitter filter comments](../protos/messages.proto). That threshold can interrupt ordinary short movements. A single sample above it does not establish a sustained speed or a firmware fault. No settings, calibration or range changes were made.

### Native playback on 4.4

The follow-up used the Windows Flutter app's native Bluetooth HSP backend with a synthetic media clock and in-memory actions. Home Mode, automatic reconnect and looping were off. The test read slider position and speed separately from the HSP state. Each script had a finite end.

- The first approach used roughly 2% increments every 330 ms. Feedback advanced in steps, mostly with zero speed at the sample instant. One reading of 67.64 mm/s triggered the harness's 55 mm/s stop check. The device confirmed an empty buffer and zero speed at 25.67 mm. Windows cycled after disconnect and the Handy resumed advertising at 15:05:33.
- A new session verified the same starting position. A shorter approach with fewer intermediate targets and a nominal speed of about 17 mm/s reached 61.67 mm. The same 55 mm/s check remained in place. Like the earlier cutoff, it acts only after a reading arrives.
- The center script requested 48–52% travel. Both passes measured 59.33–64.33 mm, a span of 5.00 mm. The device paused at the midpoint, stayed paused through a seek to 10 seconds, and resumed at 0.75×. The backend resumed by sending a new `HspPlay` at the seek target. This did not test the standalone `HspResume` RPC.
- The center buffer grew from 30 to 48 points. All 50 center playback samples reported playing, with no observed starvation or disconnect. At least 2.46 seconds of script time remained buffered in those samples. The final stop and flush left zero points, zero speed and a position of 61.67 mm. The largest sampled speed during this successful session was 37.35 mm/s. Sampling roughly every 300 ms can miss entire movements, so this is not a peak speed measurement.

| Center playback | State reads | Device clock minus midpoint of read, median | Median read span in script time |
| --- | ---: | ---: | ---: |
| 1× | 22 | +60 ms | 119 ms |
| 0.75× | 28 | +44 ms | 90 ms |

Clock setup measured an 82 ms average round trip. All eight clock correction commands across the approach and two passes received responses. The observed offsets are close to half the read span. The exact instant when the firmware sampled the clock is unknown. These measurements do not justify adding a fixed playback offset or establish video-to-motion latency. Long-run drift, starvation under load and physical looping remain untested.

The connection stayed up throughout the successful session. The app returned from disconnect at 15:06:47. Windows first removed the Handy about 20 seconds later, then reported 16 reappearances. Advertising resumed at 15:08:05, about 78 seconds after local teardown. No additional connection attempt was made by the test.

### Video playback and script speed on 4.4

The Windows Flutter probe used the native HSP backend and the media-kit clock of a decoded 45-second 480×270 video at 30 fps. A short 48–52% run verified the mode echo, pause, seek and 0.75× resume. The comparison below used a separate connection with the [mixed reversal script](../tool/handy_ble/mixed_reversals.funscript) processed by `FunscriptAlgorithms.processForHandy` at 1×. It contains asymmetric movements, 310 ms wide reversals, a 155–180 ms burst, pauses and a variable finish. The 3.00–120.66 mm stroke maps 40–60% to 50.06–73.60 mm. Scripted moving speeds were 28.0–76.1 mm/s. Measured speed can exceed the scripted average.

Setup reset script speed to off before each pass. For the middle two passes the probe enabled it on the stopped stream and checked the reply. All 16 HSP state reads reported playing at 1× in the intended mode. The device clock was a median 54 ms ahead of the video midpoint over reads spanning a median 116 ms. Sampling time within that interval is unknown.

| Pass | Mode | Moving samples | Mean absolute error | Error in shared time bins | Highest sampled speed |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | Default | 56 | 0.56 mm | 0.61 mm | 90.8 mm/s |
| 2 | Script speed | 56 | 0.51 mm | 0.55 mm | 94.2 mm/s |
| 3 | Script speed | 57 | 0.46 mm | 0.49 mm | 89.3 mm/s |
| 4 | Default | 56 | 0.42 mm | 0.41 mm | 87.7 mm/s |

**Method.** `SlideSnapshotGet` can return a valid, unchanged regulator tick at rest, even from a previous script. Of 323 reads, 242 had distinct `timeUs` values. Keep valid, fresh ticks in the four moving sections (1800–3490, 4050–6330, 6930–8090 and 8500–10200 ms), allowing 100 ms of clock skew around the video read. For each of the 225 remaining ticks, compare reported position with the authored position interpolated at that tick's `currentTimeMs`. Convert percent to mm using `3 + 1.1766 × percent`. Using the firmware's internal `expectedPos` as the reference could hide changes to the trajectory. Average absolute errors within 150 ms bins anchored at each section start, then weight the 44 bins represented in all four passes equally.

**Decision.** Leave script speed off by default. The later pass tracked closer in both pairs, so the apparent benefit reversed with order. Using 120 or 200 ms bins gave the same ordering. With roughly 120 ms between reads, only 6 of 21 reversals had a sample within ±40 ms on every pass. These measurements cannot establish peak speed, exact turnaround positions, or physical latency relative to a displayed frame. A stronger test would counterbalance which mode starts across independent sessions and record higher-rate position feedback against a visible video time reference.

All four stops returned zero points. The last read confirmed 61.67 mm, zero speed and script speed off. The app disconnected at 15:23:47. Windows reported seven subsequent reappearances, with advertising again at 15:24:16. No automatic reconnect, Home Mode, calibration or range changes were used.

## Compatibility rules and regression tests

These rules come from the [message definitions](../protos/messages.proto), the plugin and synthetic tests.

- On USB-only hardware, a zero battery level can mean the device has no battery. Gate percentage, temperature and USB supply values on their capabilities. A connected charger can be idle. Use `charging` for the charging indicator.
- For a supported slide profile, check both `applied` and bit `1 << profile.value` in `profile_mask`. A saved calibration can be inactive for the current profile. A zero last-run timestamp gives no evidence of a successful run.
- A single ATT notification has at most `MTU - 3` bytes of value payload, or 509 bytes at MTU 512. The protocol warns that oversized diagnostic notifications can arrive truncated. No truncation was seen here. A synthetic truncated frame followed by a valid frame checks decoder recovery. Web Bluetooth exposes no negotiated MTU.
- Universal BLE 3's automatic queue permits parallel writes on Windows and macOS. Syncopathy selects `QueueType.perDevice` to preserve HSP command order for writes without a GATT response. The [queue test](../test/player/ble_write_order_test.dart) holds one write open and verifies that another device can proceed while the next write to the same device waits.
- In Universal BLE 3.1.0, `rx.notifications.unsubscribe()` and `rx.unsubscribe()` both disable the same GATT subscription. Calling the first once was sufficient in the second pair of hardware cycles.
- [Telemetry tests](../test/player/handy_telemetry_test.dart) cover partial support, timeout recovery, stale readings, USB-only power, calibration masks and malformed frames. The automated Chrome suite uses simulated responses.
- [BLE lifecycle tests](../test/player/handy_ble_lifecycle_test.dart) simulate a successful write without a notification and a write failure before any platform disconnect event. In the latter case the link must clear its connected signal even though teardown cancels the subscription to platform connection changes.
- [HSP firmware tests](../test/player/hsp_firmware_test.dart) and [playback tests](../test/hsp_video_switch_test.dart) cover stopped buffer snapshots, filtered clock corrections, rate changes on resume, seeking, looping, starvation and delayed commands after disposal. The simulated clock does not model motor response. Sustained playback, drift and starvation under load still need physical verification.

## Reading a trace

Build with `--dart-define=TRACE_HANDY_BLE=true` to enable the optional trace. The Windows MTU query runs only with tracing enabled. The regular app uses its normal startup settings. For a stationary hardware test, use an isolated session with Home Mode and auto-home disabled and no script loaded.

Compare `BLE scan candidate`, `BLE scan connected` and `BLE scan GATT ready` before investigating RPC latency. The scan clock resets each time. `BLE RX` reports the incoming frame length before asynchronous decoding. A request timing includes serialization, queueing, the round trip and decoding. Notifications and multiple replies can interleave, so adjacent length and timing lines alone cannot identify a request. Match the response ID in the decoder. A `BLE TX` entry for a fire-and-forget command records submission only.

The trace also names notifications, command results, errors and clock correction targets. Multiple commands share a fire-and-forget ID. A response name alone cannot identify an individual write. `BLE disconnect returned` means the plugin returned control to the app. Use the Windows watcher to check endpoint status.

Record the OS, plugin version, capability flags, request name, result or error code, and timing for future comparisons. Keep device addresses, names, connection keys and raw payloads out of shared traces.
