# Syncopathy on Linux — Handy Bluetooth handoff

This handoff is for `codex/handy-ble-linux`. Read the [hardware field notes](docs/handy-bluetooth.md#controlled-browser-comparison-on-44) before testing. Keep this investigation on the branch until the owner decides what to merge.

## What to establish

On CachyOS, does the same Handy running `4.4.0+ff286564` return a stroke-range reply through browser Web Bluetooth and native Linux BLE? After each test, does the device stay disconnected and resume advertising? Measure those outcomes separately.

The owner reported that deployed Syncopathy with Universal BLE 2.3.0 worked on Windows with firmware 4.3. On 4.4, native Windows received a 26-byte reply in 116 ms. Universal BLE 2.3.0, 3.1.0, its direct picker and plain JavaScript all received zero browser notifications. One timeout had no subsequent Windows cycling. Other runs showed repeated endpoint changes after the client exited, then spontaneous recovery. Neither the initiator nor a firmware regression has been established.

The branch includes the RPC update (`bbdd2849`), Universal BLE 3.1 migration (`fb719807`), firmware floor, fixes and probes (`cf309f0a`). Keep 4.4 as the minimum for direct Handy connections. Leave script speed off by default. Local Windows experiments under `build/` are absent from this checkout.

## Boundaries for the next session

- Never read, list, search, copy or otherwise access Syncopathy runtime application data, including Linux application-support, configuration and data directories. Use isolated probes without app initialization, user settings or media.
- Start with offline checks. Before live testing, confirm the owner has the intended device in Bluetooth mode and other clients are disconnected. The owner selects the device in the browser. Hardware testing is read-only. Previous movement approval was for a different session.
- No playback, homing, calibration, firmware changes, clock writes, range writes or automatic reconnects. Do not load `mixed_reversals.funscript` for connectivity testing. Stop on cycling and wait for stable advertising before a new attempt. Report bugs promptly.
- Keep device identifiers, connection keys, unrelated BLE traffic and raw capture files out of the repository and reports.

## Test order

1. **Check the environment.** Record the branch, commit, OS, kernel, BlueZ and browser versions. Check Bluetooth availability with `systemctl is-active bluetooth`. Record whether the browser is sandboxed. The standalone check only needs Python 3 and a Web Bluetooth browser, so Flutter setup need not delay it.

2. **Run the plain browser check first.** From the repository root, serve only the probe directory.

   ```sh
   python3 -m http.server 51850 --bind 127.0.0.1 --directory tool/handy_ble
   ```

   Open [the local probe](http://127.0.0.1:51850/web_bluetooth_probe.html). If Web Bluetooth is unavailable, record that separately from a timeout. [Chrome's Linux guidance](https://developer.chrome.com/docs/capabilities/bluetooth) describes the experimental web platform features flag. Use a disposable browser profile if needed. Avoid changing the owner's normal browser settings.

   Ask the owner to click **Connect once** and choose the Handy. Record the page's timing lines, RX event count, byte lengths and any errors. The page observes events for five seconds and disconnects. It does not decode replies. Stop the local server when finished.

3. **Run the native control.** Check `flutter doctor -v`, `flutter devices` and `flutter pub get`. Use the locked versions. The committed browser probe and Windows watcher do not provide a native Linux runner. Create a small isolated Flutter Linux target using the public BLE calls in [BluetoothAdapter](lib/player/bluetooth_connector.dart) and UUIDs in [HandyBle](lib/player/handy_ble.dart). Use one scan, one connection, no retries. Avoid the normal app entry point and `HandyBle.init()`, which also synchronizes the device clock.

   Wait one second after connection, discover TX/RX, attach the RX listener, await notification subscription, then send just `08 01 12 05 10 01 c2 34 00` to TX with `withResponse: false`. This is the same `SliderStrokeGet` request as the browser probe. Allow five seconds. Decode with `RpcMessage.fromBuffer` and check response type, ID 1, no error, and `hasResponseSliderStrokeGet()`. Always unsubscribe and disconnect in cleanup. Confirm teardown independently of the app.

4. **Compare results.** For each transport, record discovery, subscription, write completion, first RX latency and length, decoded result where available, disconnect time, reappearances and return to steady advertising. If the browser receives events, verify the reply ID and result before declaring success. If native succeeds and the browser stays silent, compare a separate read-only `SlideProfileGet` (11-byte native Windows reply) to investigate response size. Do not infer the browser MTU from native values. If neither transport works, check the Linux adapter, BlueZ and other active clients before changing Syncopathy.

5. **Record and verify.** Append a dated Linux section to [the field notes](docs/handy-bluetooth.md) with observations, limits and next steps. Reproduce any app bug in a regression test before changing behavior. Run the following from the project root for code changes. Simulated tests do not establish hardware support.

   ```sh
   flutter analyze
   flutter test
   flutter test --platform chrome test/player/handy_ble_lifecycle_test.dart test/player/handy_firmware_test.dart test/player/handy_telemetry_test.dart test/player/ble_write_order_test.dart test/player/hsp_firmware_test.dart
   ```
