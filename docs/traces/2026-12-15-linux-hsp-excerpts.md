# Handy playback with two real funscript excerpts · CachyOS · 15 December 2026

**The owner did not observe movement.** The connected device reported position spans of 23.7 mm on A and 23.3 mm on B during playback at approximately 18:37:42–18:37:59 CET. During the paused seek it reported 14.3 mm. After stopping it reported 17.3 mm with an empty buffer and zero speed. A single matching advertiser was visible. There was no independent visual confirmation of device identity or slider travel.

[Decoded events](2026-12-15-linux-hsp-excerpts.jsonl) · [Earlier synthetic run](2026-12-15-linux-hsp.md) · [Field notes](../handy-bluetooth.md#native-flutter-playback-trace)

![Slider readings during playback, seeks, script switch and stop](2026-12-15-linux-hsp-excerpts.svg)

## Motion during each phase

The table includes reads submitted after the corresponding HSP acknowledgement and completed before the next action. The pause interval includes the paused seek. The chart includes transition samples as well. Lines join observations for readability. The shading shows the nominal range across both excerpts.

| After acknowledgement | Samples | Position (mm) | Highest reported speed (mm/s) |
| --- | ---: | ---: | ---: |
| Play A | 26 | 7.7–31.3 | 47.3 |
| Pause and seek to 8 s | 11 | 14.3 | 0 |
| Resume A | 19 | 10.0–31.3 | 44.0 |
| Seek to 14 s during A | 19 | 7.7–31.3 | 40.2 |
| Play B | 32 | 7.7–31.0 | 42.5 |
| Flush through final check | 5 | 17.3 | 0 |

The requested range was 4–24% of the reported 3.00–120.66 mm stroke, or 7.71–31.24 mm. The fastest adjacent scripted segments were about 30.4 mm/s on A and 38.5 mm/s on B. An instantaneous speed sample can exceed the average speed between targets. These readings describe device telemetry. They cannot establish visible motion, frame-by-frame tracking or peak motor speed.

## Commands and replies

**166 requests received 166 matching replies** with no RPC errors. They included 22 HSP exchanges and 120 slider reads. One additional 52-byte `HspThresholdReached` notification arrived during B at event 314. The final point had already been uploaded. No further upload or starvation report followed.

- The initial state read reported stopped stream 3, retained from the previous connection. During initialization the backend sent two `HspSetup` requests less than a millisecond apart, for streams 1 and 2. Both replies arrived. A used stream 3 and B used stream 4.
- The seek to 8 seconds while paused produced no HSP write until `HspPlay(8033)`. During the playing seek, a clock correction sent before the seek returned after the seek action. The Handy then acknowledged pause and play at the new time.
- The script switch at video time 17,200 ms produced setup, a 39-point replacement upload and play. The playing reply arrived 143 ms after the switch action. The video stayed in play throughout.
- The stop reply retained 39 points and the flush reply reported zero. A slider query already in flight before those replies returned 40.0 mm/s. The next reply, 212 ms after the stop action, reported zero. All subsequent speed readings were zero.

Elapsed time is measured from the test stopwatch start before scanning. Video time is the latest media-kit sample at write submission. Latency runs from the application write hook to the receive hook. The last column is the returned HSP clock. Empty stopped streams reported large clock values unrelated to the video position.

| TX → RX | Elapsed s | Video ms | Action | Request | Reply ms | State | Stream | Points | Device ms |
| --- | ---: | ---: | --- | --- | ---: | --- | ---: | ---: | ---: |
| 35 → 38 | 5.522 | 1000 | connecting | `HspStateGet` | 62.7 | STOPPED | 3 | 0 | 3513337 |
| 44 → 47 | 5.646 | 1000 | connecting | `HspFlush` | 53.9 | STOPPED | 3 | 0 | 3513445 |
| 45 → 48 | 5.646 | 1000 | connecting | `HspSetup` stream 1 | 53.9 | STOPPED | 1 | 0 | 3513448 |
| 46 → 49 | 5.647 | 1000 | connecting | `HspSetup` stream 2 | 55.6 | STOPPED | 2 | 0 | 3513451 |
| 51 → 53 | 6.250 | 1000 | load A | `HspSetup` stream 3 | 50.4 | STOPPED | 3 | 0 | 3514046 |
| 52 → 54 | 6.252 | 1000 | load A | `HspAdd` 36 points, replace | 78.9 | STOPPED | 3 | 36 | 3514075 |
| 59 → 61 | 7.156 | 1033 | play A | `HspPlay` 1033 ms | 75.7 | PLAYING | 3 | 36 | 1110 |
| 74 → 76 | 8.190 | 2066 | play A | `HspCurrentTimeSet` 2066 ms, filter 0.9 | 60.5 | PLAYING | 3 | 36 | 2130 |
| 106 → 107 | 10.220 | 4099 | play A | `HspCurrentTimeSet` 4099 ms, filter 0.5 | 70.3 | PLAYING | 3 | 36 | 4170 |
| 124 → 126 | 11.255 | 5133 | pause | `HspPause` | 54.9 | PAUSED | 3 | 36 | 5192 |
| 157 → 159 | 13.208 | 8033 | resume A | `HspPlay` 8033 ms | 84.0 | PLAYING | 3 | 36 | 8118 |
| 200 → 205 | 16.241 | 11066 | resume A | `HspCurrentTimeSet` 11066 ms, filter 0.5 | 80.1 | PLAYING | 3 | 36 | 11147 |
| 207 → 209 | 16.340 | 14033 | seek playing | `HspPause` | 40.4 | PAUSED | 3 | 36 | 11207 |
| 210 → 212 | 16.381 | 14066 | seek playing | `HspPlay` 14066 ms | 89.6 | PLAYING | 3 | 36 | 14158 |
| 256 → 259 | 19.508 | 17200 | switch A to B | `HspSetup` stream 4 | 51.6 | STOPPED | 4 | 0 | 3527306 |
| 257 → 260 | 19.509 | 17200 | switch A to B | `HspAdd` 39 points, replace | 51.5 | STOPPED | 4 | 39 | 3527314 |
| 261 → 263 | 19.561 | 17233 | switch A to B | `HspPlay` 17233 ms | 89.4 | PLAYING | 4 | 39 | 17323 |
| 277 → 279 | 20.574 | 18266 | switch A to B | `HspCurrentTimeSet` 18266 ms, filter 0.9 | 66.1 | PLAYING | 4 | 39 | 18331 |
| 308 → 310 | 22.607 | 20300 | switch A to B | `HspCurrentTimeSet` 20300 ms, filter 0.5 | 73.2 | PLAYING | 4 | 39 | 20373 |
| 339 → 343 | 24.509 | 22200 | stop and unload B | `HspStop` | 60.9 | STOPPED | 4 | 39 | 22264 |
| 340 → 344 | 24.509 | 22200 | stop and unload B | `HspFlush` | 60.7 | STOPPED | 4 | 0 | 3532319 |
| 355 → 356 | 25.312 | 22200 | final check | `HspStateGet` | 40.0 | STOPPED | 4 | 0 | 3533094 |

## Scope and recording method

An isolated Flutter test with application code matching `ae7276d29573` used the [project parser](../../lib/model/funscript.dart), [processForHandy](../../lib/funscript_algo.dart), [native HSP backend](../../lib/player/handy_native_hsp_bt_backend.dart), [HandyBle](../../lib/player/handy_ble.dart) and a headless media-kit player decoding a generated 45-second 30 fps clip. The physical Handy confirmed firmware `4.4.0+ff286564`. The test used the normal clock sync, 1× playback, script speed off and looping off. Timed controls and changes to the active script signal bypassed the UI, library and user settings. No range writes, homing, calibration changes or automatic reconnects were used.

The supplied files contained 72,578 and 25,877 actions. Two active 24-second windows contributed 35 and 53 actions respectively. Each window started at a source action and retained its relative timing. Processing remapped positions to 4–24%, limited adjacent changes to 35 percentage points per second and added an end point at 24,050 ms. The two windows were chosen for visible reversals and a small change at the switch. Playback covered only part of each excerpt. Added slider polling changes BLE traffic compared with ordinary use.

An initial attempt ended before upload or play. The test harness had assumed a fixed stream number for A. The extra setup during initialization invalidated that assumption. After verifying stop and disconnect, the harness was corrected to check outgoing points against the selected script and pair setup replies by echoed stream. Both setup replies and both uploads were checked offline before the successful attempt. Only the successful connection appears in the log.

Each of the 361 decoded events has a sequence number, monotonic microsecond timestamp and latest player time in milliseconds. Each `rx` references its `txSeq`. Matching used RPC ID and method, plus stream ID for setup. `check` events are local checks. The record omits source names, script point arrays, device identifiers and raw payloads.

BlueZ saw the first fresh advertising update 233 ms after the successful disconnect. Three five-second samples each saw one matching source. No reconnect was observed within 31 seconds.
