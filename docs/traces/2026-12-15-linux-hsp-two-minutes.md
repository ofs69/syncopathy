# Two-minute Handy playback test · CachyOS · 15 December 2026

**The owner saw movement during A.** The player ran for 120.001 seconds from play to unload and switched from A to B after 60.002 seconds. The Handy reported changing positions during both minutes. All 684 requests received matching replies. No RPC error, starvation report or unsolicited RPC notification was recorded.

[Decoded events](2026-12-15-linux-hsp-two-minutes.jsonl) · [Short pause and seek test](2026-12-15-linux-hsp-excerpts.md) · [Bluetooth field notes](../handy-bluetooth.md#native-flutter-playback-trace)

![Slider position during both minutes](2026-12-15-linux-hsp-two-minutes.svg)

| Script | Playing samples | Position (mm) | Span (mm) | Highest reported speed (mm/s) | Uploads | Points sent |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 284 | 7.7–31.3 | 23.7 | 50.7 | 13 | 210 |
| B | 285 | 7.7–31.7 | 24.0 | 49.8 | 8 | 152 |

The table counts samples requested after each play acknowledgement and returned before switch or stop. The chart includes transition samples and uses reply time. All 578 slider reads are in the log, including initial and final checks. The shaded band is the nominal 4–24% range, or 7.71–31.24 mm. Lines join discrete observations. A sampled speed can exceed the average speed between script points. The readings do not establish frame-by-frame tracking.

## What the backend sent

- **Connection.** The native backend sent two setup commands 97 microseconds apart before loading A. The Handy echoed both stream IDs. The same pattern occurred in the short real-script test. The recorder matched setup replies using the echoed stream ID because both requests shared the same RPC ID.
- **First minute.** Stream 3 began with 30 points and played from video time 1,033 ms. The backend kept uploading more points during playback.
- **Switch.** At video time 61,033 ms the backend sent setup for stream 4 and a 45-point replacement upload spanning 49,383–68,668 ms. The setup and upload replies both reported stopped. The backend sent `HspPlay(61066)` and received a playing reply 135 ms after the switch action. The video stayed in play.
- **Second minute.** Stream 4 received seven further uploads. Across both minutes there were 21 uploads and 16 clock corrections. No pause or seek was requested in this run.
- **Stop.** At video time 121,000 ms the backend sent stop and flush. The stop reply retained 152 points. The flush reply showed zero. Fresh reads confirmed stopped playback, zero points and 0 mm/s at 13.3 mm. BlueZ reported disconnection at 18:44:29 CET and fresh advertising 36 ms later. Each of three five-second scans saw one matching source. No reconnect was observed within 31 seconds.

## All 48 HSP exchanges

Elapsed seconds start before scanning. Video time is the latest player sample at write submission. Latency spans the application write and receive hooks, including queueing. Device time is HSP `currentTime`. Empty stopped streams reported large clock values unrelated to the video. The first column identifies request and response events in the decoded log.

| TX → RX | Elapsed s | Video ms | Action | Request | Reply ms | State | Stream | Points | Device ms |
| --- | ---: | ---: | --- | --- | ---: | --- | ---: | ---: | ---: |
| 35 → 38 | 5.592 | 1000 | connecting | `HspStateGet` | 62.4 | STOPPED | 4 | 0 | 3797318 |
| 44 → 47 | 5.716 | 1000 | connecting | `HspFlush` | 54.5 | STOPPED | 4 | 0 | 3797426 |
| 45 → 48 | 5.716 | 1000 | connecting | `HspSetup` stream 1 | 54.4 | STOPPED | 1 | 0 | 3797429 |
| 46 → 49 | 5.716 | 1000 | connecting | `HspSetup` stream 2 | 54.5 | STOPPED | 2 | 0 | 3797432 |
| 51 → 53 | 6.320 | 1000 | load A | `HspSetup` stream 3 | 48.9 | STOPPED | 3 | 0 | 3798026 |
| 52 → 54 | 6.322 | 1000 | load A | `HspAdd` 30 points, replace | 287.3 | STOPPED | 3 | 30 | 3798266 |
| 59 → 62 | 7.226 | 1033 | play A | `HspPlay` 1033 ms | 73.0 | PLAYING | 3 | 30 | 1111 |
| 60 → 63 | 7.258 | 1066 | play A | `HspAdd` 15 points, append | 160.8 | PLAYING | 3 | 45 | 1229 |
| 72 → 75 | 8.260 | 2066 | play A | `HspAdd` 15 points, append | 60.4 | PLAYING | 3 | 60 | 2135 |
| 73 → 76 | 8.260 | 2066 | play A | `HspCurrentTimeSet` 2066 ms, filter 0.9 | 60.3 | PLAYING | 3 | 60 | 2137 |
| 88 → 90 | 9.260 | 3066 | play A | `HspAdd` 15 points, append | 109.1 | PLAYING | 3 | 75 | 3180 |
| 100 → 102 | 10.261 | 4066 | play A | `HspAdd` 15 points, append | 69.3 | PLAYING | 3 | 90 | 4142 |
| 101 → 103 | 10.292 | 4099 | play A | `HspCurrentTimeSet` 4099 ms, filter 0.5 | 67.5 | PLAYING | 3 | 90 | 4170 |
| 135 → 137 | 13.324 | 7133 | play A | `HspCurrentTimeSet` 7133 ms, filter 0.5 | 65.2 | PLAYING | 3 | 90 | 7201 |
| 158 → 160 | 15.266 | 9066 | play A | `HspAdd` 15 points, append | 193.2 | PLAYING | 3 | 105 | 9271 |
| 209 → 212 | 20.271 | 14066 | play A | `HspAdd` 15 points, append | 197.8 | PLAYING | 3 | 120 | 14280 |
| 242 → 245 | 23.274 | 17066 | play A | `HspAdd` 15 points, append | 134.9 | PLAYING | 3 | 135 | 17223 |
| 243 → 246 | 23.358 | 17166 | play A | `HspCurrentTimeSet` 17166 ms, filter 0.5 | 82.1 | PLAYING | 3 | 135 | 17252 |
| 307 → 309 | 29.280 | 23066 | play A | `HspAdd` 15 points, append | 188.8 | PLAYING | 3 | 150 | 23280 |
| 352 → 353 | 33.391 | 27200 | play A | `HspCurrentTimeSet` 27200 ms, filter 0.5 | 68.1 | PLAYING | 3 | 150 | 27271 |
| 384 → 386 | 36.287 | 30066 | play A | `HspAdd` 15 points, append | 203.2 | PLAYING | 3 | 165 | 30301 |
| 456 → 458 | 43.294 | 37100 | play A | `HspAdd` 15 points, append | 125.9 | PLAYING | 3 | 180 | 37232 |
| 460 → 461 | 43.425 | 37233 | play A | `HspCurrentTimeSet` 37233 ms, filter 0.5 | 84.2 | PLAYING | 3 | 180 | 37321 |
| 562 → 565 | 53.304 | 47100 | play A | `HspAdd` 15 points, append | 195.9 | PLAYING | 3 | 195 | 47312 |
| 564 → 567 | 53.458 | 47266 | play A | `HspCurrentTimeSet` 47266 ms, filter 0.5 | 71.4 | PLAYING | 3 | 195 | 47342 |
| 648 → 650 | 61.312 | 55100 | play A | `HspAdd` 15 points, append | 197.4 | PLAYING | 3 | 210 | 55321 |
| 670 → 672 | 63.491 | 57300 | play A | `HspCurrentTimeSet` 57300 ms, filter 0.5 | 88.1 | PLAYING | 3 | 210 | 57390 |
| 712 → 715 | 67.226 | 61033 | switch A to B | `HspSetup` stream 4 | 43.7 | STOPPED | 4 | 0 | 3858927 |
| 713 → 716 | 67.226 | 61033 | switch A to B | `HspAdd` 45 points, replace | 43.5 | STOPPED | 4 | 45 | 3858936 |
| 717 → 719 | 67.270 | 61066 | switch A to B | `HspPlay` 61066 ms | 88.9 | PLAYING | 4 | 45 | 61158 |
| 728 → 731 | 68.226 | 62033 | switch A to B | `HspAdd` 15 points, append | 93.4 | PLAYING | 4 | 60 | 62121 |
| 730 → 733 | 68.292 | 62100 | switch A to B | `HspCurrentTimeSet` 62100 ms, filter 0.9 | 57.1 | PLAYING | 4 | 60 | 62161 |
| 742 → 744 | 69.227 | 63033 | switch A to B | `HspAdd` 15 points, append | 143.2 | PLAYING | 4 | 75 | 63180 |
| 756 → 759 | 70.228 | 64033 | switch A to B | `HspAdd` 15 points, append | 161.2 | PLAYING | 4 | 90 | 64200 |
| 757 → 760 | 70.325 | 64133 | switch A to B | `HspCurrentTimeSet` 64133 ms, filter 0.5 | 94.3 | PLAYING | 4 | 90 | 64231 |
| 769 → 772 | 71.229 | 65033 | switch A to B | `HspAdd` 15 points, append | 210.1 | PLAYING | 4 | 105 | 65250 |
| 794 → 795 | 73.359 | 67166 | switch A to B | `HspCurrentTimeSet` 67166 ms, filter 0.5 | 89.9 | PLAYING | 4 | 105 | 67260 |
| 844 → 846 | 78.236 | 72033 | switch A to B | `HspAdd` 15 points, append | 164.0 | PLAYING | 4 | 120 | 72211 |
| 899 → 901 | 83.392 | 77200 | switch A to B | `HspCurrentTimeSet` 77200 ms, filter 0.5 | 77.2 | PLAYING | 4 | 120 | 77280 |
| 930 → 932 | 86.244 | 80033 | switch A to B | `HspAdd` 15 points, append | 135.1 | PLAYING | 4 | 135 | 80192 |
| 1004 → 1006 | 93.425 | 87233 | switch A to B | `HspCurrentTimeSet` 87233 ms, filter 0.5 | 64.1 | PLAYING | 4 | 135 | 87300 |
| 1014 → 1017 | 94.252 | 88033 | switch A to B | `HspAdd` 17 points, append | 107.0 | PLAYING | 4 | 152 | 88172 |
| 1110 → 1112 | 103.459 | 97266 | switch A to B | `HspCurrentTimeSet` 97266 ms, filter 0.5 | 81.1 | PLAYING | 4 | 152 | 97350 |
| 1216 → 1217 | 113.475 | 107266 | switch A to B | `HspCurrentTimeSet` 107266 ms, filter 0.5 | 85.1 | PLAYING | 4 | 152 | 107362 |
| 1318 → 1320 | 123.492 | 117300 | switch A to B | `HspCurrentTimeSet` 117300 ms, filter 0.5 | 57.1 | PLAYING | 4 | 152 | 117357 |
| 1360 → 1364 | 127.224 | 121000 | stop and unload B | `HspStop` | 45.8 | STOPPED | 4 | 152 | 121077 |
| 1361 → 1365 | 127.224 | 121000 | stop and unload B | `HspFlush` | 45.7 | STOPPED | 4 | 0 | 3918930 |
| 1377 → 1379 | 128.026 | 121000 | final check | `HspStateGet` | 54.2 | STOPPED | 4 | 0 | 3919736 |

## Scope

The isolated Flutter harness used Syncopathy application code matching `ae7276d29573`, [Funscript.fromFile](../../lib/model/funscript.dart), [processForHandy](../../lib/funscript_algo.dart), the [native HSP backend](../../lib/player/handy_native_hsp_bt_backend.dart), [HandyBle](../../lib/player/handy_ble.dart) and a headless media-kit player decoding a generated 140-second, 30 fps clip. Firmware was `4.4.0+ff286564`. The two-minute run used different excerpts from the same two files as the short run. Each 125-second window retained relative timestamps. A contributed 268 source actions and B contributed 271. Processing remapped positions to 4–24%, applied a slew limit of 30 percentage points per second before integer rounding and added an end point. The test switched the active script signal on the same playing video at 1×. Script speed, looping, homing and automatic reconnect were off. No range change or calibration was sent.

This test bypassed the UI and user library. Slider polling added traffic to normal playback. The 1,384 decoded events retain timing and selected fields. Each reply references its request by `txSeq`. Matching checked method, RPC ID and, for setup, stream ID. File names, script point arrays, device identifiers and raw payloads are omitted.
