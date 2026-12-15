# Handy Bluetooth field notes

These observations come from one Handy in Bluetooth pairing mode on Windows and [CachyOS](#cachyos-comparison-2026-12-15) on 2026-12-15. The owner identified the original firmware as 4.3. After the update, public RPC reported `4.4.0+ff286564`, model 4.0. Windows idle tests used the Flutter app's Simple Mode controls, in-memory settings, a paused empty player and Home Mode off. Separate probes used the app's BLE transport and protobuf worker.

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

## CachyOS comparison, 2026-12-15

The [single-read controls](#single-read-controls) reproduced the Windows request on two Linux clients. A subsequent [three-transport RPC comparison](#three-transport-rpc-comparison) added Flutter Web and verified 24 replies across eight queries per client.

### Single-read controls

**Both Linux clients received a verified 26-byte stroke-range reply.** The owner confirmed the Windows and CachyOS runs used the same computer and Bluetooth antenna, booted into different operating systems. The Handy was in Bluetooth pairing mode with other clients disconnected. The Windows session identified firmware `4.4.0+ff286564`. The single-read controls skipped the firmware query. The later comparison verified the same build on all three transports.

The test used `codex/handy-ble-linux` at `ae7276d`, CachyOS kernel `7.3.8-1-cachyos`, BlueZ 5.88 with the Bluetooth service active, Chromium 159.0.8154.58 (Arch Linux), Flutter 3.50.3, Dart 3.14.3 and Universal BLE 3.1.0 from the lockfile. Each client connected once, waited one second before discovery, subscribed to RX, sent the same nine-byte `SliderStrokeGet` without a GATT response and listened for five seconds. Neither client started Syncopathy, synchronized clocks, moved the device, changed settings or retried.

| Milestone | Plain JavaScript in Chromium | Native Flutter on Linux |
| --- | ---: | ---: |
| GATT connected | 2,421 ms | 1,557 ms |
| TX/RX resolved and notifications enabled | 3,473 ms | 3,617 ms |
| Write started / completed | 3,473 / 3,474 ms | 3,617 / 3,619 ms |
| First RX from write start | 60 ms | 62 ms |
| Events / verified replies | 1 / 1 | 1 / 1 |
| Local disconnect returned | 8,475 ms | 11,413 ms |
| BlueZ disconnected (local time) | 17:55:11.233 | 17:57:06.223 |
| First fresh advertising update after BlueZ disconnect | 204 ms | 208 ms |
| BlueZ reconnections observed in 30 seconds | 0 | 0 |

Browser elapsed times start at the click and include the owner's chooser time. Native elapsed times start at probe startup. The first matching candidate appeared at 429 ms, followed by a one-second check for multiple candidates. Native discovery finished at 3,562 ms. A temporary in-memory parser on the [browser probe](../tool/handy_ble/web_bluetooth_probe.html) and the generated Dart decoder on Linux both verified response type, ID 1, no error and the stroke-range result. The checked-in HTML alone counts events. The two latency samples do not establish a performance difference.

**Teardown.** The browser finished around 17:55:08.831, about 2.4 seconds before BlueZ reported disconnection. Native disconnect started at 17:57:03.434 and returned at 17:57:06.225, just after the BlueZ event. An independent BlueZ observer watched connection changes and started service-filtered discovery after each disconnect. It saw one fresh RSSI/data update in each 30-second window. Two additional five-second scans per transport each found one fresh matching source and no connection. BlueZ sometimes listed two cached matches. Cached entries alone do not establish reconnection. These observations confirm advertising resumed at the sampled times. They cannot establish continuous packet delivery or exclude later cycling.

**Browser configuration.** [Can I use](https://caniuse.com/web-bluetooth) lists Chrome 159 support. [Chrome's platform guidance](https://developer.chrome.com/docs/capabilities/bluetooth) describes an experimental flag for Linux. The live test used a disposable profile with `--enable-experimental-web-platform-features` and the renderer sandbox enabled. The owner's regular browser exposed the API on localhost too. A separate fresh headless Flutter test profile without that flag did not. Neither availability check requested a device. These profiles differ in more than one respect, so they do not establish the default for every Linux desktop installation.

**Interpretation and next step.** The same antenna and Handy delivered notifications through both Linux paths. In the [Windows comparison](#controlled-browser-comparison-on-44), the native read succeeded while all four browser clients received zero notifications. This narrows the investigation to differences between the host configurations, including the OS Bluetooth stack, driver, browser build and flags. It does not isolate a cause or establish a firmware regression. On Windows, repeat the plain JavaScript read with a matched Chromium version and documented flags, then compare a separate read-only `SlideProfileGet` if the range reply is still missing. Measure reconnections separately.

### Three-transport RPC comparison

**All 24 requests returned a matching response with no RPC errors or timeouts.** Each client independently confirmed firmware `4.4.0+ff286564`, a valid stroke range, one slider, the Balanced profile and stopped HSP playback. The battery and calibration replies both contained state messages. All three clients decoded the 372-byte regulator reply.

The table gives the request order and ID, the received RPC frame length including the envelope, and milliseconds from write start to the matching RX event. All three clients received the same length for each query.

| ID | Read-only RPC | Bytes | Plain JavaScript | Flutter Web | Native Linux |
| ---: | --- | ---: | ---: | ---: | ---: |
| 1 | `PublicInfoGet` | 41 | 61 ms | 62 ms | 61 ms |
| 2 | `SliderStrokeGet` | 26 | 49 ms | 49 ms | 47 ms |
| 3 | `CapabilitiesGet` | 43 | 50 ms | 48 ms | 49 ms |
| 4 | `SlideProfileGet` | 11 | 50 ms | 48 ms | 50 ms |
| 5 | `FfCalibrationGet` | 24 | 50 ms | 52 ms | 50 ms |
| 6 | `BatteryGet` | 31 | 49 ms | 49 ms | 48 ms |
| 7 | `HspStateGet` | 33 | 50 ms | 50 ms | 49 ms |
| 8 | `SettingsRegulatorGet` | 372 | 52 ms | 51 ms | 51 ms |
| | **Median across eight reads** | | **50 ms** | **49.5 ms** | **49.5 ms** |

**Method.** The same CachyOS environment and locked dependencies were used for all three clients. Plain JavaScript used the browser GATT API directly. Flutter Web and native Linux used Universal BLE 3.1.0 through [BluetoothAdapter](../lib/player/bluetooth_connector.dart). The two browser clients used the same localhost origin and disposable Chromium profile with experimental web platform features enabled. The owner selected the Handy in each browser run.

Each isolated client connected once, waited one second before discovery, attached the RX listener and awaited notification subscription. The first three reads followed the application's startup order. The probes sent the [schema-verified requests](../protos/handy_rpc.proto) sequentially without GATT write responses, allowed five seconds per reply and waited 250 ms after each match. They listened for one additional second after the sequence, unsubscribed and disconnected. No retries, app startup, playback, clock synchronization or settings changes occurred.

All three used the generated protobuf decoder in memory, compiled to JavaScript for the standalone browser probe. A match required response type, the expected ID and result field, and no RPC error. Plain JavaScript received nine events, including an extra 17-byte event immediately after the 33-byte HSP state reply. Its type is unknown because the probe only recorded its length. Both Flutter clients received exactly eight events. No raw payloads were retained.

| Teardown measurement | Plain JavaScript | Flutter Web | Native Linux |
| --- | ---: | ---: | ---: |
| Disconnect request to BlueZ disconnection, approximate | 2.34 s | 2.01 s | 1.89 s |
| First fresh advertising update after BlueZ disconnection | 208 ms | 35 ms | 210 ms |
| Five-second scans with a fresh match | 3/3 | 3/3 | 3/3 |
| BlueZ reconnections in 31 seconds | 0 | 0 | 0 |

The browser disconnect calls returned within 1 ms. Native disconnect returned around the BlueZ event. An independent observer monitored connection changes for 31 seconds after each BlueZ disconnection and sampled advertising at approximately 0, 20 and 26 seconds. Each scan saw one fresh matching source. These observations cannot exclude later cycling.

**Limits and Windows follow-up.** Each RPC ran once per transport in fixed order. The first query took 61–62 ms and the others 47–52 ms. The sample cannot separate request order from RPC type or establish a speed advantage. The same firmware and antenna delivered both small and large replies through all three Linux paths. This leaves Windows browser configuration, driver and OS behavior open. Repeat the Windows single-read controls first, then compare the same sequence if delivery succeeds. Decode any extra event separately from matched replies.

The eight-query clients were temporary and have been removed. The checked-in [browser probe](../tool/handy_ble/web_bluetooth_probe.html) and Linux control below exercise the original single range read.

### Native Flutter playback trace

**The owner saw movement during the first minute of the two-minute native run.** The three completed runs below used the same Handy on firmware `4.4.0+ff286564`. Each report links to its decoded event log. Counts include startup, telemetry and final checks.

| Native Linux run | Matched RPCs | HSP exchanges | Slider reads | Switch to playing reply | First advertising update after disconnect |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Synthetic play, pause and seek](traces/2026-12-15-linux-hsp.md) | 44/44 | 20 | 2 | 249 ms | 430 ms |
| [Two real excerpts with pause and seeks](traces/2026-12-15-linux-hsp-excerpts.md) | 166/166 | 22 | 120 | 143 ms | 233 ms |
| [Two minutes with a switch at 60 seconds](traces/2026-12-15-linux-hsp-two-minutes.md) | 684/684 | 48 | 578 | 135 ms | 36 ms |

**Method and limits.** The owner separately authorized limited movement and clock sync. An isolated Flutter harness drove the [native HSP backend](../lib/player/handy_native_hsp_bt_backend.dart), [HandyBle](../lib/player/handy_ble.dart) and a headless media-kit player using generated video. Timed actions controlled the player and selected the active script without the library or UI. The real excerpts passed through [processForHandy](../lib/funscript_algo.dart) at 1× with positions remapped to 4–24% of the stroke. Script speed and looping were off. There were no range writes, homing, calibration changes or automatic reconnects. The temporary instrumentation and private source scripts are excluded. The playback observations apply to native Linux only.

**Playback behavior.** The two short runs exercised both seek paths. A paused seek sent no HSP write until resume, which used `HspPlay` at the new player time. Neither run exercised the standalone `HspResume` RPC. Seeking while playing sent `HspPause` followed by `HspPlay`. In all three runs the video continued through the script change. The Handy replied stopped to `HspSetup` and `HspAdd` with `flush=true`, then playing to `HspPlay`. The table measures the interval from selection to that reply. Mechanical response time was not measured.

**Motion and buffering.** The owner did not notice movement in the short runs. The synthetic run sampled only the endpoints. The short real excerpts produced 23.7 and 23.3 mm of reported travel and a stationary 14.3 mm reading through the paused seek. During the two-minute test the Handy reported spans of 23.7 and 24.0 mm, with 21 uploads and 16 clock corrections. Slider polling adds traffic and cannot establish frame-by-frame tracking. No starvation or RPC error appeared. The short real run received one additional 52-byte `HspThresholdReached` notification after the last upload. The earlier 17-byte browser event remains unidentified.

**Stream IDs and correlation.** The synthetic run began on stopped stream 0 and sent one setup before load. The completed real-script runs began on stopped streams 3 and 4 and each sent two setups before load. Both echoes arrived. The first attempt with real excerpts stopped before upload because the temporary recorder assumed A would always use stream 2. After stop, flush, disconnect and stable advertising, the corrected recorder checked outgoing points against the selected script. It paired setup replies by echoed stream ID as well as RPC ID and method. The backend reuses ID `2147483647` for commands sent without a completion callback. A simulated test with a retained stream and delayed setup echoes could establish whether the second setup is necessary. These observations alone do not justify a wire protocol change.

**Stop and teardown.** The three `HspStop` replies retained 46, 39 and 152 points respectively. Each `HspFlush` reply reported zero. Independent final reads confirmed stopped playback, an empty buffer and zero slider speed. BlueZ saw no reconnect for 31 seconds after each disconnect. Three five-second scans per run each saw one fresh matching source.

### Repeating the isolated Linux control

Run the [Linux probe](../tool/handy_ble/linux_read_once_test.dart) from the project root. With no define it checks the protocol offline. For a live read, first confirm the intended Handy is the only one advertising nearby, other clients are disconnected and advertising is steady. Monitor BlueZ independently. Stop on cycling.

```sh
flutter test --no-pub -r expanded --dart-define=ONE_LIVE_READ=true tool/handy_ble/linux_read_once_test.dart
```

The opt-in probe uses Flutter's Linux test host and the real BlueZ transport. It bypasses the connector's retry loop and `HandyBle.init()`. The live measurement used a temporary version of this probe. The retained version adds offline checks and cleanup handling and was verified offline without a second live connection.

## Windows follow-up after CachyOS, 2026-12-15

**Chrome delivered a verified stroke-range reply on firmware 4.4.** The next two browser connections both timed out on the first request in Syncopathy's startup order. Native Windows received all eight replies and then showed repeated endpoint transitions. A successful RPC exchange and a clean disconnect are separate outcomes.

### Setup and method

The owner confirmed the same Handy, computer and antenna as on CachyOS, with other clients disconnected. The owner restarted the Handy before the first successful connection. An initial chooser attempt ended in `NotFoundError` before selection, with no Windows connection or write. The successful selection followed a page reload.

- Branch `codex/handy-ble-linux` at `a4b1db28`, Windows 11 26H2 build 26300.10251, MediaTek Bluetooth Adapter driver 1.1044.0.556. Flutter 3.50.3, Dart 3.14.3 and locked Universal BLE 3.1.0.
- Google Chrome 159.0.8154.59 on localhost with a disposable profile, `--no-first-run` and `--no-default-browser-check`. No experimental web platform flag or sandbox override. The three observed renderers had no sandbox-disabling flags. CachyOS used Chromium 159.0.8154.58 with experimental web platform features enabled. The earlier Windows A–D comparison lacks an exact browser build and flag record.
- Temporary isolated targets used the generated protobuf decoder in memory. All eight methods, IDs, response filters, wrong-ID, wrong-method and RPC-error controls passed offline. The single range request matched the [original bytes](#controlled-browser-comparison-on-44). Each connection waited one second before discovery, subscribed before writing without a GATT response, and used a five-second reply window. The [eight-read comparison](#three-transport-rpc-comparison) stopped at the first missing reply, with 250 ms between successful exchanges. No automatic retries, clock sync, settings writes, playback or normal app initialization.

### Request results

Times are local. GATT, discovery, subscription and write times below come from the client. Each client resolved both characteristics. RX latency starts at the write.

| Client and first request | GATT connected | TX/RX resolved | Subscribed | First write start / completion | RX events / matched |
| --- | --- | --- | --- | --- | --- |
| JavaScript, range | 17:58:15.505 | 17.336 | 17.365 | 17.366 / 17.367 | 1 / 1, 26 bytes in 38 ms, valid range |
| JavaScript, public info | 17:59:06.147 | 07.153 | 07.224 | 07.225 / 07.226 | 0 / 0, timeout |
| Flutter Web, public info | 18:02:27.630 | 28.642 | 28.709 | 28.709 / 28.711 | 0 / 0, timeout |
| Native Flutter, public info | 18:03:18.396 | 19.422 | 19.529 | 19.531 / 19.534 | 9 / 8, one extra notification |
| JavaScript, repeat range | 18:07:41.495 | 42.505 | 42.573 | 42.574 / 42.575 | 0 / 0, timeout |
| JavaScript, profile | 18:08:23.855 | 24.863 | 24.933 | 24.933 / 24.934 | 0 / 0, timeout |

Only the seconds and milliseconds are shown after the GATT column. The two failed sequences each sent **one** request. Both clients successfully unsubscribed. The timeout occurred before the firmware check could receive a version.

| Native Windows read | Bytes | Latency |
| --- | ---: | ---: |
| `PublicInfoGet` | 41 | 116 ms |
| `SliderStrokeGet` | 26 | 95 ms |
| `CapabilitiesGet` | 43 | 96 ms |
| `SlideProfileGet` | 11 | 96 ms |
| `FfCalibrationGet` | 24 | 97 ms |
| `BatteryGet` | 31 | 105 ms |
| `HspStateGet` | 33 | 106 ms |
| `SettingsRegulatorGet` | 372 | 110 ms |

Native Windows confirmed firmware `4.4.0+ff286564`, a valid range and the Balanced profile. All eight lengths matched CachyOS. Median latency was 101 ms in this one sequence. At 18:03:21.813 the decoder identified a separate 17-byte `NotificationModeChanged` four milliseconds after the HSP state reply. This suggests a possible identity for the same-sized Linux event at the same point in the sequence. Its type on Linux remains unknown.

### Windows endpoint observations

The [passive watcher](../tool/handy_ble/watch.ps1) started at 17:56:49.388. It saw one matching service and increasing packet counts before each connection. The observation column measures time from the first Windows removal through the next matched connection or the end of observation. Reappearances count matched Windows endpoint additions after the initial removal. They cannot establish GATT sessions or identify which side initiated them.

| Client | Local disconnect returned | First removal | Reappearances | Last removal | First fresh advertisement | Observation |
| --- | --- | --- | ---: | --- | --- | ---: |
| JavaScript, range | 17:58:22.465 | 17:58:25.583 | 0 | 17:58:25.583 | 17:58:25.659 | 40.6 s |
| JavaScript, public info | 17:59:12.325 | 17:59:15.384 | 1 | 17:59:18.924 | 17:59:20.926 | 192.2 s |
| Flutter Web, public info | 18:02:33.810 | 18:02:36.868 | 0 | 18:02:36.868 | 18:02:37.138 | 40.3 s |
| Native Flutter, public info | 18:03:23.252 | 18:03:26.309 | 10 | 18:04:02.009 | 18:04:02.211 | 255.2 s |
| JavaScript, repeat range | 18:07:47.674 | 18:07:50.783 | 0 | 18:07:50.783 | 18:07:51.258 | 33.1 s |
| JavaScript, profile | 18:08:30.033 | 18:08:33.092 | 5 | 18:08:51.091 | 18:08:51.305 | 202.0 s |

The owner reported no restart for the repeat range and profile controls and saw the final loop start and stop. No active probe retried. After the last removal the watcher saw a gap of 14.1 s between advertising packets, then increasing packet counts and no further connected endpoint through 18:11:55.101. Allow time for fresh samples even after the first packet.

### Interpretation and driver checks

- The same 26-byte reply succeeded once and later went missing on the same origin and Chrome profile. The 11-byte profile control also timed out. Changing the first RPC or relying on a smaller reply is unlikely to restore reliable delivery. The earlier success followed a device restart. Its discovery phase took roughly 830 ms after the one-second wait, compared with about 6–12 ms on later browser connections. Device state, discovery caching and timing remain confounded.
- Within the live test window, Windows reported no Bluetooth driver errors or corresponding radio faults in the System, Kernel-PnP or USB controller logs checked. Two earlier BTHUSB authentication errors predated the tests and were not attributed to the Handy. The radio reported problem code 0. The Microsoft BTHUSB service and MediaTek lower filter were running. These checks cannot tell whether an ATT notification reached the host or which side initiated disconnection.
- The signed installed driver matches [Gigabyte's MediaTek package for the X870E AORUS ELITE WIFI7](https://www.gigabyte.com/Motherboard/X870E-AORUS-ELITE-WIFI7-rev-10-11/support). The local Windows Update cache offered no matching alternative. [Microsoft Update Catalog 1.1148.0.639](https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid=2e70c87b-3b4c-40f5-b169-0873744b7fe6) lists the same radio model and Windows 11 x64, 26H1 and later. No driver or system setting was changed. Compatibility with this specific board and any benefit remain untested.
- For a future comparison, first record a cold start and a second connection using the same single read on the installed driver. If authorized, use [Microsoft Bluetooth Virtual Sniffer](https://learn.microsoft.com/en-us/windows-hardware/drivers/bluetooth/testing-btp-tools-btvs) to correlate host/controller subscription, write, incoming notification and disconnect events with the probe. Keep sensitive logging off and retain only anonymized timings and outcomes. Compare the same sequence after any separately approved driver change with rollback available. A single success after reboot is insufficient.

### Offline startup comparison

Three temporary simulated tests used the [fake device and production HSP mixin](../test/support/fake_hsp_device.dart) with a stopped state already visible at backend creation, no open script and ordered replies delayed by 100 ms. Stream 0 produced a flush and setup 1. Retained streams 3 and 4 each produced a flush followed by setups 1 and 2. The [stream guard](../lib/player/handy_native_hsp_mixin.dart) requests resynchronization before the [normal connection setup](../lib/player/handy_native_hsp_bt_backend.dart). Each setup had exactly one matching stream echo and all runs settled stopped with no buffered points. This reproduces the Linux pattern under that ordering. It does not establish that skipping either setup is safe. No playback behavior changed.

## Windows after the MediaTek driver update, 2026-12-15

**The second browser connection still failed and the endpoint loop returned.** The owner authorized the driver update, rebooted Windows and restarted the Handy. After boot at 18:16:34, both the signed radio driver and the running MediaTek filter reported 1.1148.0.639. The adapter reported problem code 0. Microsoft BTHUSB and BTHPORT remained on 10.0.26100.8655.

The owner confirmed the same Handy in Bluetooth pairing mode with other clients disconnected. Both controls used plain JavaScript on the same localhost origin in a new disposable Chrome 159.0.8154.59 profile with the previous flags and no sandbox override. The owner selected the Handy separately each time with no restart in between. Each connection waited one second before discovery, subscribed to RX and submitted the same ID 1 `SliderStrokeGet` once without a GATT response. The temporary decoder passed offline checks. The browser listened for five seconds, unsubscribed and disconnected. No app, Flutter BLE plugin, playback, clock sync or settings writes were involved.

| Local time | First connection | Second connection |
| --- | --- | --- |
| GATT connected | 18:20:29.271 | 18:21:16.853 |
| TX/RX resolved | 18:20:31.101 | 18:21:17.862 |
| Subscribed and write started | 18:20:31.130 | 18:21:17.932 |
| Write completed | 18:20:31.131 | 18:21:17.934 |
| Events and result | One verified 26-byte reply in 38 ms, valid range | Zero events, timeout |
| Local disconnect returned | 18:20:36.230 | 18:21:23.032 |
| First Windows removal | 18:20:39.290 | 18:21:26.091 |

The first removal was followed by a fresh advertisement at 18:20:42.653. There were no matched additions until the second manual connection 37.6 s after removal. Both drivers showed a successful initial read with roughly 830 ms of discovery time beyond the one-second wait. Both later range reads failed with about 10 ms of additional time. Discovery caching and timing are possible explanations to investigate. This comparison cannot isolate them or separate the effects of the two restarts.

The owner saw cycling after the second read. Windows recorded **20 matched reappearances** over 73.0 s from first to final removal. One advertisement arrived at 18:21:55.833 during the loop. Windows added the endpoint again 380 ms later. All disposable Chrome processes were gone by 18:21:57.960, followed by 11 more additions. The final removal was at 18:22:39.133. Advertising resumed at 18:22:40.738 and counts increased through 18:23:15.199, with no further additions. The watcher saw no matching errors in the System, Kernel-PnP or USB controller logs checked during that interval. Active testing ended after the two single reads.

The loop can persist after the browser exits. Endpoint events alone cannot tell whether Windows requested a new connection. For the next authorized comparison, correlate a successful and failed read with a local host/controller trace. Check the subscription, outgoing ATT write, incoming notification, disconnect reason and any new LE connection commands. Keep full packet logging and debug mode off. A missing event in a filtered trace is inconclusive.

## Windows host/controller trace, 2026-12-15

**Windows issued the repeated connection commands.** With MediaTek 1.1148.0.639, [Microsoft BTVS](https://learn.microsoft.com/en-us/windows-hardware/drivers/bluetooth/testing-btp-tools-btvs) from Bluetooth Test Platform 1.14.0 captured both a failed Chrome read and a successful native Flutter read. Wireshark 5.0.0's GUI rejected the TCP input on this installation. Its TShark analyzer decoded the local BTVS stream through standard input. The observer matched the advertised service and current connection in memory. Full packet logging and debug mode stayed off. No raw capture was saved.

The Handy remained powered on from the previous tests. The first two probes each opened one connection, waited one second after the client reported connection, subscribed, sent the same nine-byte `SliderStrokeGet` command once without a write response, listened for five seconds, unsubscribed and disconnected. No playback, clock sync or settings changes. Timestamps below are local HCI times except where specified.

| Milestone | Plain JavaScript, Chrome 159.0.8154.59 | Native Flutter, Universal BLE 3.1.0 |
| --- | --- | --- |
| LE connection complete | 18:31:22.381 | 18:33:12.364 |
| Connection reported to client | 18:31:22.383 | 18:33:13.571 |
| Subscription write acknowledged | 18:31:23.461 | 18:33:14.704 |
| Identical ATT write command | 18:31:23.463 | 18:33:14.710 |
| Matched range reply in HCI | None observed | 18:33:14.824, 26 bytes |
| Matched range reply in client | No RX events | One verified reply in 117 ms |
| Client disconnect returned | 18:31:28.562 | 18:33:19.810 |
| Host disconnect command | 18:31:31.583 | 18:33:22.822 |
| Disconnection complete | 18:31:31.621 | 18:33:22.914 |

Both paths exchanged ATT MTU values 527 and 512. Both showed a 15-byte `NotificationBleStatusChanged` before the subscription write, followed by ATT error 0x0E on attribute 0x000F. Both acknowledged notification enable and disable on 0x0013. The range request used 0x0015, and the native reply arrived on 0x0012. The browser timeout has no corresponding response in the filtered host trace. That narrows the investigation but cannot establish what the Handy received or sent over the air.

The native path included additional Read By Type exchanges during discovery. It sent the RPC 2,346 ms after the controller reported connection. Chrome sent it after 1,082 ms. The same client-side delay therefore produced different timings at the controller.

**Timing control.** The third probe used the same Chrome profile and changed the pre-discovery wait to 2.3 s. The controller reported connection at 18:35:16.445, subscription was acknowledged at 18:35:18.845 and the same write followed at 18:35:18.847. Despite the 2,402 ms interval, there was no matching HCI notification or browser event in five seconds. The client began disconnecting at 18:35:23.946 and finished within the same millisecond. This single trial provides no reason to add a fixed wait to Syncopathy.

### Connection commands during teardown

The [Bluetooth HCI specification](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-61/out/en/host-controller-interface/host-controller-interface-functional-specification.html) distinguishes the host's Disconnect command from its controller's Disconnection Complete event. The requested reason was 0x13. The local completion reported 0x16 (local host termination). Every extra connection in the first two runs began with a host LE Extended Create Connection command (0x2043) **0–1 ms** after that completion, at millisecond timestamp precision. The controller then reported a successful connection. Each matched the Windows endpoint watcher.

| Probe | App range writes | Extra connections | First Windows removal | Final removal | Fresh advertisement after final removal |
| --- | ---: | ---: | --- | --- | --- |
| Chrome, 1 s wait | 1 | 11 | 18:31:31.622 | 18:32:10.945 | 18:32:14.032 |
| Native, 1 s wait | 1 | 19 | 18:33:22.914 | 18:34:30.605 | 18:34:30.931 |
| Chrome, 2.3 s wait | 1 | 3 | 18:35:27.005 | 18:35:37.799 | 18:35:37.945 |

In total, three probes accounted for 36 successful connections, 36 host disconnect commands and just three range writes. The delayed test's three extra connections also started 1 ms after each disconnect completed. During the 33 extra connections the trace showed MTU exchange, a BLE status notification and repeated Read By Type requests with [ATT error 0x0E](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core_v7.0/out/en/host/attributeprotocol-att--specification.html) (Unlikely Error) on 0x000F. The same error occurred during the successful native read's setup. The capture did not retain the requested attribute type. It cannot establish that the error triggers reconnects or identify which Windows component requested them. No further additions occurred through 18:36:18.640.

For a future read-only control, record the requested attribute type and range for Read By Type, then compare cached and uncached discovery on Windows with identical connection timing. Check which discovery requests actually reach the controller. A new browser profile alone does not establish a cold Windows GATT cache. Keep recovery monitoring independent of RPC success.

## Windows GATT cache controls, 2026-12-15

**The same WinRT client reproduced both outcomes by changing characteristic discovery.** Both cache-only characteristic lookups timed out. All three trials with fresh characteristic discovery returned a range reply, including the one that refreshed only the two standard services. The Handy service's own characteristics could remain cached in that trial.

### Method

The Windows radio, firmware, driver and analyzer were unchanged. A temporary C# WinRT probe bypassed Syncopathy, Flutter and Chrome. Each process scanned passively for the Handy service, rejected multiple candidates or an existing connection, requested primary services with `GetGattServicesAsync(Uncached)`, then called `GetCharacteristicsAsync` once for each of the three services. Only the characteristic cache mode varied in the first five trials. The observer checked the actual ATT requests because [Windows cache policy](https://learn.microsoft.com/en-us/uwp/api/windows.devices.bluetooth.bluetoothcachemode?view=winrt-26100) allows a cache miss to fall back to a device query.

Subscription was scheduled 1,950 ms after primary discovery returned. The client awaited subscription, issued the same ID 1 `SliderStrokeGet` without a write response, listened for five seconds, unsubscribed and released its WinRT references. Each connection required fresh advertisements and no active endpoint. No cache purge, unpairing, reconnect logic, settings changes, clock sync or movement. The BTVS observer correlated requests and errors by frame number in memory and retained no raw packets.

| Characteristics requested fresh | ATT characteristic queries | Connection to write | Controller reply latency | Extra connections |
| --- | ---: | ---: | ---: | ---: |
| None | 0 | 2,535 ms | Timeout | 23 |
| All services | 6 | 2,526 ms | 114 ms | 7 |
| Handy service only | 2 | 2,527 ms | 113 ms | 1 |
| Standard services only | 4 | 2,526 ms | 114 ms | 15 |
| None, repeated | 0 | 2,528 ms | Timeout | 37 |

The controller saw primary discovery (type 0x2800), identical subscription and range write handles, and the same nine request bytes. A fresh characteristic lookup added two Read By Type requests for 0x2803 per service. The second returned 0x0A (Attribute Not Found) at the end of enumeration. The Handy service covered 0x0010–0xFFFF. The two standard services covered 0x0001–0x0005 and 0x0006–0x000F. The timing column starts at LE connection complete and ends at the ATT write command.

**Decoder detail.** The first fresh run received a 26-byte event in WinRT and the independent HCI decoder matched the response type, ID, field 840 and absence of an RPC error. A temporary strict C# parser rejected it. In both selective runs, the generated Dart decoder verified valid ranges and the strict parser rejected the same events. The envelopes contained response fields 1, 3 and 840. Field 3 is absent from the checked-in `Response` schema. Its meaning is unknown. The first event was not retained for replay. Keep protobuf's normal tolerance for unknown fields.

### Browser control and implications for Syncopathy

The owner selected the same Handy in a fresh Chrome 159.0.8154.59 profile without restarting the device. Plain JavaScript called `getCharacteristics()` on the Handy service and read the notification descriptor (0x2902) before subscribing. Chrome returned both characteristics and the two-byte descriptor. TShark recorded an ATT read and response, but no 0x2803 discovery requests. Windows acknowledged the subscription, and the same range command went out 2,522 ms after connection. No reply was visible in the five-second window at either the controller interface or the browser. The extra descriptor read did not restore delivery.

The [Universal BLE 3.1.0 package](https://pub.dev/packages/universal_ble/versions/3.1.0) already requests uncached primary services and characteristics during native Windows connection. Its web backend delegates discovery to the browser. [Chromium 159's Windows implementation](https://github.com/chromium/chromium/blob/159.0.8154.59/device/bluetooth/bluetooth_gatt_discoverer_winrt.cc) can request uncached services but uses the default characteristic lookup. A plugin fork would still depend on the discovery controls exposed by Chrome. Keep the existing native behavior. No app or plugin changes were made.

### Database Hash and disconnects

The six probes sent six range writes. Windows initiated 88 additional connections. All 182 Read By Type queries for [Database Hash (0x2B2A)](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Assigned_Numbers/out/en/index-en.html), across handles 0x0001–0xFFFF, returned 0x0E on 0x000F. The analyzer matched each error to its request by frame number. Each manual connection had one such query. Each additional connection had two. The hash failure occurred with both successful and failed range reads. It is a reproducible issue to report to the firmware vendor. These traces cannot prove it triggered the reconnects.

| Trial | Client release | First Windows removal | Final removal | First fresh advertisement after final removal |
| --- | --- | --- | --- | --- |
| Cached | 18:41:01.576 | 18:41:04.634 | 18:42:26.917 | 18:42:30.165 |
| All fresh | 18:42:57.018 | 18:43:00.117 | 18:43:24.975 | 18:43:25.177 |
| Handy fresh | 18:43:51.080 | 18:43:54.165 | 18:43:57.712 | 18:43:57.746 |
| Standard fresh | 18:44:25.999 | 18:44:29.056 | 18:45:22.821 | 18:45:22.955 |
| Cached repeat | 18:45:54.860 | 18:45:57.916 | 18:48:10.167 | 18:48:10.297 |
| Chrome descriptor read | 18:48:59.481 | 18:49:02.540 | 18:49:20.600 | 18:49:21.182 |

This was one device and host in a fixed trial order. Fresh discovery correlated with RPC delivery, including when the Handy characteristic handles came from cache. It did not prevent reconnects. A next comparison could isolate the effect of individual ATT discovery procedures and check whether a firmware fix for Database Hash changes Windows teardown behavior.

### Native Windows playback with MediaTek 1.1148.0.639 (2026-12-15)

The owner authorized clock synchronization and a two-minute movement test using the [CachyOS excerpts](traces/2026-12-15-linux-hsp-two-minutes.md). The signed driver and loaded MediaTek filter both reported 1.1148.0.639, on Windows build 26300. An isolated Flutter debug target used the native HSP backend, Universal BLE 3.1.0 and the embedded media-kit renderer. A headless Windows dry run had failed to advance the generated clip. The embedded version decoded a 140 s, 30 fps test video and advanced from 1,000 to 2,200 ms in the offline check.

The harness processed the two private 125 s windows with `Funscript.fromFile` and `processForHandy` (268 and 271 source actions, 4–24%, 30 percentage points/s before rounding, 1×). Temporary instrumentation limited the connector to one attempt per run, checked each outgoing point against the selected limited excerpt and matched responses by method, ID and setup stream echo. It sampled slider state about every 200 ms during playback. Homing, looping, script speed and reconnect were disabled. No range or calibration changes were sent. The measurements below use elapsed time. The Windows wall clock advanced an hour during passive observation after the first run.

**Startup catch-up.** Firmware 4.4.0+ff286564 reported a 3.00–120.66 mm stroke and an initial position of 3.0 mm, versus 17.3 mm on Linux. The first play reply arrived 152 ms after play was requested. At +331 ms the slider reported 15.3 mm and 94.3 mm/s. The observer triggered its 85 mm/s cutoff and unloaded A at +333 ms. Stop retained 45 points and flush cleared them. After a redundant safety stop and flush, fresh reads confirmed stopped, empty and 0 mm/s at 21.0 mm. All 35 requests matched. A slew limit between script points does not constrain the transition from a stationary carriage to the script. A sampled cutoff can only react after the fact. Check the starting gap separately when evaluating gentle starts.

**Unsolicited event.** The 17-byte event 2.8 ms after the first `HspStateGet` reply decoded as `notificationModeChanged`. The timing and size match the previously unclassified Linux JavaScript event, whose bytes were not retained. The Windows observation cannot establish that the Linux event was identical.

**First teardown.** The app requested disconnect at 18:59:57.273 and completed local cleanup 436 ms later. The Windows watcher first removed the endpoint at 19:00:10.832. It counted 71 matched reappearances, including further cycles after the owner briefly restarted the Handy. The final removal at power-off was 257.7 s after the first removal. No new service packets arrived during the loop. The passive watcher recorded Windows endpoint events only. There was no HCI capture during playback.

#### Two-minute comparison after the power cycle

**The second run completed on one connection.** After the owner left the Handy off, service advertisements returned at 20:05:41.944. Two consecutive five-second intervals showed more packets and no active connection. The owner approved one retry with a gradual lead-in if the restart reset the carriage. The initial reading was 3.0 mm at rest, so the harness replaced the first two seconds of A with a start at 4% and a ramp into the excerpt. The remaining A timing and all of B followed the Linux test. Playback switched scripts after 60.006 s and unloaded after 120.001 s.

[Decoded Windows events](traces/2026-12-15-windows-hsp-two-minutes.jsonl) · [Position comparison](traces/2026-12-15-windows-hsp-two-minutes.svg) · [Linux events](traces/2026-12-15-linux-hsp-two-minutes.jsonl)

| Measurement | Native Windows | Native CachyOS |
| --- | ---: | ---: |
| Matched RPC replies | 697/697 | 684/684 |
| Slider reads | 593 | 578 |
| HSP exchanges | 47 | 48 |
| Median / p95 RPC time | 97.5 / 126.0 ms | 54.2 / 65.2 ms |
| Play A to playing reply | 152 ms | 77 ms |
| Switch to B playing reply | 446 ms | 135 ms |
| A samples / span / highest sampled speed | 294 / 24.0 mm / 49.7 mm/s | 284 / 23.7 mm / 50.7 mm/s |
| B samples / span / highest sampled speed | 293 / 23.7 mm / 43.0 mm/s | 285 / 24.0 mm / 49.8 mm/s |
| RPC errors / starvation reports | 0 / 0 | 0 / 0 |

Runtimes use monotonic elapsed time. RPC time runs from the application write to the matching reply, with nearest-rank p95. The sample rows count reads requested after the corresponding playing reply and received before switch or unload. The chart also shows transition samples. A 17-byte `notificationModeChanged` followed the initial HSP state reply again and was counted separately. Windows started on stopped stream 0 and sent one setup before load. Linux started on retained stream 4 and sent two. All 21 upload batches matched in count, timestamp boundaries, flush flag, tail, threshold and byte length. Both runs uploaded 210 points for A and 152 for B and applied 16 playback clock corrections.

**Switch latency.** Windows acknowledged setup at +87 ms and the 45-point replacement at +266 ms. The backend sent play at +267 ms using the advancing video time. Responses at +86, +267 and +447 ms reported zero speed at 21.7 mm. The first changed position arrived at +686 ms on Windows and +255 ms on Linux. Sampling and transport delay limit the precision of motion timing. In each run 37 replies reported playing. The difference between the HSP clock and video time at receipt ranged from −32 to +32 ms on Windows and −8 to +37 ms on Linux. Mechanical tracking accuracy remains unmeasured.

**Stop.** The stop reply retained 152 points. Flush cleared them. Fresh state and position reads confirmed stopped, zero buffered points and 0 mm/s at 13.3 mm on both hosts. One completed run per host, different renderers and a modified opening on Windows limit the comparison. The test does not isolate a driver effect.

**Second teardown.** The app requested disconnect at 20:08:16.488. Local cleanup completed in 430 ms. Windows first removed the endpoint at 20:08:30.048 and added it again 540 ms later. There were 24 reappearances at a median interval of 3.54 s. The last removal was at 20:09:55.969, 85.9 s after the first. Advertisements resumed 254 ms later. The watcher saw increasing packet counts and no further connection for 90 s through 20:11:26.012. The runner had exited before the first removal. No BLE request was sent by the harness during the loop.

**Follow-up.** Separate three questions in future tests. Compare startup with a large initial position gap against a limited lead-in. Measure setup, replacement upload and play separately when switching streams. For teardown, compare controller events with and without the endpoint and advertisement watcher running, keeping the driver, firmware and client fixed. The successful playback run does not explain the host's repeated connections.
