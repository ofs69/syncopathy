# syncopathy

An offline Bluetooth script player for the Handy, built with Flutter. Reads `.funscript` files and synchronizes them with video playback. Includes a full media library with thumbnail generation, powerful filtering, and a lightweight simple mode (`--simple`) for single-file playback.

Web version: https://ofs69.github.io/syncopathy-web/

## Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (Dart ≥ 3.8.1)
- **FFmpeg** on `PATH` — required for thumbnail generation. On Windows, place the binary alongside the app or add it to PATH; on Linux, `apt install ffmpeg`.
- **Handy Web API backend only**: a `config.json` at the project root containing a Handy application ID:
  ```json
  { "HANDY_APPLICATION_ID": "<your-id>" }
  ```

## Getting started

```bash
flutter pub get
dart run build_runner build
```

The second command regenerates code for `@JsonSerializable` classes and ObjectBox entities. Re-run it whenever you modify any annotated class.

## Run

```bash
flutter run
```

### Checking embedded video playback on Linux

Play a video, then go to **Settings → Data Management → Open Log File**.
Search `syncopathy.log` for `Embedded video` and check the latest entries.

- **Renderer** shows the OpenGL ES (EGL) device or `software`. If EGL initialization failed, the warning includes the reason.
- **Decoder** shows the active mpv hardware decoder (for example, `nvdec-copy`) or `software`. Software decoding can still use EGL for rendering.

## Browser

Run `flutter run -d chrome` for local development. The browser always starts in Simple Mode.
Use **Open files...** or drag in a local video and a `.funscript`. The browser must support the
video codec. Web Bluetooth requires a compatible browser on HTTPS or localhost.

The [Pages workflow](https://github.com/ofs69/syncopathy-web/blob/main/.github/workflows/deploy-pages.yml)
builds a selected ref from this repository. To check the same URL prefix locally, run

```bash
flutter build web --release --no-wasm-dry-run --base-href /syncopathy-web/
```

Serve `build/web` at `/syncopathy-web/` on a local HTTP server. The Handy Web API backend
uses the application ID described above. Any values compiled into a browser build are public.

## Build (Windows release)

```bash
# Without Handy Web API support
flutter build windows --release

# With Handy Web API support (requires config.json)
flutter build windows --release --dart-define-from-file=config.json
```

## Widget stress tests

The native `flutter test` suite runs three deterministic seeds per scenario.
The [widget harness](test/support/widget_stress.dart) advances Flutter's clock
between actions and prints the sequence on failure. The [player harness](test/support/player_harness.dart)
can mount one page or the regular app shell with simulated playback and a fake device.

Run more seeds or replay one from a failing test name on the same Flutter SDK.

```bash
flutter test --dart-define=STRESS_RUNS=20 test/regular_player_stress_test.dart test/animated_switcher_stress_test.dart
flutter test --dart-define=STRESS_SEED=12 --dart-define=STRESS_RUNS=1 test/regular_player_stress_test.dart
```

## Notes

- **media_kit** uses a [custom fork](https://github.com/ofs69/media-kit). For local development, `pubspec_overrides.yaml` can point the Dart packages and platform libraries at a sibling `../media-kit` checkout. Run `flutter pub get` after changing those paths.
- **ObjectBox** is native-only; the web build uses LocalStorage instead.
- **Protobuf** — only regenerate when `.proto` files under `protos/` actually change:
  ```bash
  protoc --dart_out=lib/generated -Iprotos protos/*.proto
  ```
  Requires `protoc` and the Dart plugin (`dart pub global activate protoc_plugin`).
