# Syncopathy on Windows — Handy Bluetooth handoff

Continue on `codex/handy-ble-linux`. Keep the investigation on this branch until the owner decides what to merge. Read the [Windows comparison](docs/handy-bluetooth.md#controlled-browser-comparison-on-44) and [CachyOS results](docs/handy-bluetooth.md#cachyos-comparison-2026-12-15) before testing.

## What changed on 2026-12-15

The owner dual-booted **the same computer with the same Bluetooth antenna** into CachyOS. The [three-transport comparison](docs/handy-bluetooth.md#three-transport-rpc-comparison) verified **24 of 24 read-only RPC replies** from the same Handy. All three clients confirmed the firmware version previously seen on Windows, `4.4.0+ff286564`. Each received the complete 11-byte profile and 372-byte regulator replies. There were no RPC errors or timeouts.

| CachyOS client | Matched replies | Median latency | First fresh advertising update | BlueZ reconnections in 31 s |
| --- | ---: | ---: | ---: | ---: |
| Chromium, plain JavaScript | 8/8 | 50 ms | 208 ms | 0 |
| Flutter Web, Universal BLE 3.1.0 | 8/8 | 49.5 ms | 35 ms | 0 |
| Native Flutter, Universal BLE 3.1.0 | 8/8 | 49.5 ms | 210 ms | 0 |

Each client made one connection. Latency runs from write start to matching RX. Advertising delays start at BlueZ disconnection. Plain JavaScript also received an **unclassified 17-byte event** immediately after the HSP state reply. Count extra events separately and decode their type in memory if they recur. Neither Flutter client saw an extra event.

The [earlier single-read controls](docs/handy-bluetooth.md#single-read-controls) put `SliderStrokeGet` first. It returned 26 bytes in 60 ms on Linux JavaScript, 62 ms on native Linux and 116 ms on native Windows. All four Windows browser checks received zero notifications. The watcher recorded 21 endpoint reappearances for Universal BLE 2.3.0, zero for 3.1.0, seven for the 3.1.0 direct picker and 17 for plain JavaScript. Windows endpoint events and BlueZ connection changes are different measurements. Neither identifies the initiator.

The Linux browser tests used Arch Chromium 159.0.8154.58, a disposable profile, renderer sandbox enabled and `--enable-experimental-web-platform-features`. The regular browser also exposed Web Bluetooth on localhost. A fresh headless Flutter profile without the flag did not. Both live web clients used the disposable desktop profile. [Chrome's platform guidance](https://developer.chrome.com/docs/capabilities/bluetooth) distinguishes Linux and Windows. API availability alone cannot predict notification delivery.

The owner reported earlier Windows web playback on firmware 4.3. The current evidence leaves the OS Bluetooth stack, driver, browser build, flags and firmware interaction open. One Windows timeout occurred without cycling. Investigate notification delivery and teardown separately. Keep the 4.4 firmware minimum and script speed off by default.

## Native HSP playback findings

The [Linux playback traces](docs/handy-bluetooth.md#native-flutter-playback-trace) cover three separately authorized runs on the real Handy. A temporary Flutter harness drove Syncopathy's native HSP backend with a generated video. Only the read-only comparison above covered web clients. Windows browser playback remains unverified on this firmware.

- In the [short controls](docs/traces/2026-12-15-linux-hsp-excerpts.md), a paused seek waited for play. Resuming sent a new `HspPlay`. Seeking during playback sent `HspPause` then `HspPlay`. Changing scripts replaced the stream while the video kept playing. Stop retained buffered points until flush cleared them.
- In the [two-minute run](docs/traces/2026-12-15-linux-hsp-two-minutes.md), the owner saw movement during A. The Handy reported 23.7 mm and 24.0 mm spans on the two limited excerpts. The player switched at 60 seconds and received the playing reply 135 ms later. All 684 requests matched, including 48 HSP exchanges and 578 slider reads. Final reads confirmed stopped playback, zero points and zero speed. BlueZ saw no reconnect in 31 seconds.
- **Offline follow-up.** Compare startup with a stopped device reporting stream 0 versus a retained nonzero stream. The synthetic run sent one setup before load. Both real-script runs sent two and received both echoes. Check the [stream guard](lib/player/handy_native_hsp_mixin.dart) and [Bluetooth initialization](lib/player/handy_native_hsp_bt_backend.dart) in a simulated regression test before changing setup behavior. Match overlapping setup replies by method and echoed stream ID. Multiple commands share RPC ID `2147483647`. Keep unsolicited notifications separate.

## Boundaries for the next session

- Never read, list, search, copy or otherwise access Syncopathy runtime application data, including Windows AppData or Linux application-support, configuration and data directories. Use isolated probes without app initialization, user settings or media.
- Start offline. Before live testing, confirm the owner has the intended Handy in Bluetooth pairing mode with other clients disconnected. The owner selects the device in the browser. Hardware testing is read-only. The Linux approvals for playback and clock synchronization ended with those tests. The two private source scripts are excluded from Git and are unnecessary for the Windows controls.
- No playback, homing, calibration, firmware changes, clock writes, range writes or automatic reconnects. Do not load `mixed_reversals.funscript`. Stop on cycling and wait for stable advertising before a new attempt. Report bugs promptly.
- Keep device identifiers, connection keys, unrelated BLE traffic and raw capture files out of the repository and reports. Decode replies in memory. Avoid changing the owner's usual browser profile or system settings.

## Next Windows session

1. **Record the baseline.** Check the branch and commit, Windows build, Bluetooth driver version, browser product and exact build, sandbox status, active flags and profile type. Use the same computer, antenna and Handy if available. Match the Linux Chromium version as closely as practical and record differences. Start with a disposable desktop profile and Windows defaults. If testing a flag later, change only that variable.

2. **Start independent observation.** Run the [Windows watcher](tool/handy_ble/watch.ps1) from the repository root in Windows PowerShell. Serve only the probe directory in a second terminal. The browser check needs no Flutter setup.

   ```powershell
   .\tool\handy_ble\watch.ps1 -Seconds 180
   ```

   ```powershell
   py -3 -m http.server 51850 --bind 127.0.0.1 --directory tool/handy_ble
   ```

   Wait for `Handy service seen` and two consecutive five-second samples with increasing service packet counts and no Handy connection. Watch the matched endpoint events separately from total BLE counts. Unmatched events can occur before the watcher learns the address. Allow observation to continue through teardown and recovery.

3. **Repeat plain JavaScript first.** Open [the local probe](http://127.0.0.1:51850/web_bluetooth_probe.html). If Web Bluetooth is unavailable, record that separately from a notification timeout. Ask the owner to click **Connect once** and choose the intended Handy. Each single-read control should connect once, wait one second, discover TX/RX, attach the listener, await subscription, write once without a GATT response, listen for five seconds, unsubscribe and disconnect. Stop the local server when finished.

   The [checked-in HTML](tool/handy_ble/web_bluetooth_probe.html) counts events only. Before testing, add a temporary in-memory decoder and a write-start timestamp to reproduce the Linux validation. Check the [RPC schema](protos/handy_rpc.proto) for response type, ID 1, no error and the expected result field. Record discovery, subscription, write start and completion, first RX latency, lengths, event count, decoded result and any errors. An unsolicited event or successful write alone cannot confirm a reply.

4. **Compare reply sizes if the range read stays silent.** After stable advertising returns, use a separate owner-selected connection for the smaller read. Keep origin, browser, profile, flags, timing and write mode unchanged. The two read-only requests below were verified against the branch's protobuf schema.

   | Request | ID 1 request bytes | Response field | Prior Windows native length |
   | --- | --- | --- | --- |
   | `SliderStrokeGet` | `08 01 12 05 10 01 c2 34 00` | 840 | 26 bytes |
   | `SlideProfileGet` | `08 01 12 05 10 01 9a 7e 00` | 2019 | 11 bytes |

   If only the shorter reply arrives, investigate size-dependent delivery. Browser MTU cannot be inferred from native MTU. If both stay silent, compare with a fresh isolated Windows native control before changing Syncopathy. If the range reply arrives, compare the browser build and flags with earlier Windows runs, then proceed to the sequence below.

   The [Linux probe](tool/handy_ble/linux_read_once_test.dart) is a protocol reference. Its live path requires Linux. Windows experiments under `build/` are local and may be absent. For a Windows control use a separate Flutter Windows target with [BluetoothAdapter](lib/player/bluetooth_connector.dart), [HandyBle UUIDs](lib/player/handy_ble.dart) and `RpcMessage.fromBuffer`. Avoid the retrying connector and `HandyBle.init()`, which synchronizes the clock. Use one scan and one connection per run, with cleanup in `finally`. Keep the initial controls to one read each.

5. **Compare the full sequence if the standalone range read succeeds.** Follow the [Linux order, IDs and timing](docs/handy-bluetooth.md#three-transport-rpc-comparison) on plain JavaScript, Flutter Web with Universal BLE 3.1.0 and native Windows. The checked-in probes cover one read only. Prepare isolated clients and verify all eight requests offline before connecting. Begin with `PublicInfoGet`, then range and capabilities. Send one request at a time, wait 250 ms after each matched reply, and stop on timeout, a firmware mismatch or link loss. Record reply lengths, errors and extra events separately. The Linux 372-byte result shows that this firmware can deliver a large reply through Web Bluetooth on that host. Delivery of that reply through a Windows browser remains unverified.

6. **Record teardown independently for every run.** Note local disconnect time, first Windows removal, matched reappearances, last removal, return to steady advertising and observation duration. If cycling starts, stop active tests and observe passively. Append a dated Windows section to the [field notes](docs/handy-bluetooth.md) with results, limits and next steps.

## Verification

For code changes, reproduce any app bug in a regression test first. Check `flutter doctor -v` and `flutter devices`, then use locked dependencies. The Linux probe's default test is offline. Simulated tests do not establish hardware support.

```powershell
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter test tool/handy_ble/linux_read_once_test.dart
flutter test --platform chrome test/player/handy_ble_lifecycle_test.dart test/player/handy_firmware_test.dart test/player/handy_telemetry_test.dart test/player/ble_write_order_test.dart test/player/hsp_firmware_test.dart
```

CachyOS used Flutter 3.50.3 and Dart 3.14.3. Analysis, the offline probe and all 28 simulated Chromium tests passed. The full Linux suite had 797 passes, six skips and three failures in [HereSphere filename resolution](test/heresphere_media_resolver_test.dart). Those Windows-path cases also failed in isolation on Linux. Keep them separate from BLE results.
