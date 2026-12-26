# AGENTS.md

Syncopathy is a Flutter app (Windows, Linux, macOS, Web) that plays `.funscript`
files in sync with video and drives devices such as the Handy over Bluetooth,
the Handy web API or Buttplug.

## Rules

- **Application data is off limits.** Never read, list, search or copy
  Syncopathy's runtime data directories (AppData on Windows, the app-support or
  XDG data directories on macOS and Linux).
- **Don't run the app against real user data.** To reproduce runtime behaviour,
  launch it with isolated, throwaway data directories. Prefer analyze, test and
  build for routine checks.
- **Never hot-restart** a debug session: with the external mpv player it leaves
  the old mpv window behind. Stop the process and relaunch.
- **Don't edit generated files**: `*.g.dart`, `lib/objectbox.g.dart`,
  `lib/objectbox-model.json`, `lib/generated/`.

## Verify a change

```bash
flutter analyze
flutter test        # native ObjectBox tests need the objectbox-c library on PATH
flutter test --platform chrome <files>   # web subset: see .github/workflows/flutter.yml
flutter build <windows|linux|macos|web>
```

The Handy web backend also needs `--dart-define-from-file=config.json`, a
gitignored file holding `HANDY_APPLICATION_ID` (see README). Builds without it
work, but that backend can't authenticate. Shared test fakes live in `test/support/`.

## Code generation

- `json_serializable` and ObjectBox entities:
  `dart run build_runner build --delete-conflicting-outputs`
- Protobuf, only when `protos/*.proto` changes:
  `protoc --dart_out=lib/generated -Iprotos protos/*.proto`

## Signals pitfalls

State lives in `signals`, exposed through `provider` and `get_it`.

- A `State` that creates `effect()`s must mix in `EffectDispose` and register
  them with `effectAdd([...])`, or they leak.
- Never mutate a collection signal in place. `batch()` and `computed` compare
  against the same instance and drop the update. Assign a new collection:
  `selection.value = {...selection.value}..add(value);`

## Map

- `lib/main.dart`: startup wiring, provider and GetIt registration
- `lib/model/`: settings, player, funscript processing
- `lib/player/`: playback session, video player, device backends
- `lib/media_library/`, `lib/persistence/`: library UI, ObjectBox storage (native only)
- `lib/external_player/`: shared by all external video players: clock, remote
  protocol, media matching, the coordinator that decides who holds the clock, and
  what the user sees of them: the app bar's "Playing from" button, the choice
  of headset player and the layout of its setup dialog. Only one headset player
  runs at a time (`SettingsModel.headsetPlayer`)
- `lib/external_player/library/`: the media library as those players browse and
  stream it: what is published, thumbnails, the HTTP server each integration
  builds on, and its settings
- `lib/heresphere/`: HereSphere VR player integration, over HereSphere's own API
- `lib/videoframevr/`: VideoFrameVR integration, which answers as an XBVR server
  because that is a kind VideoFrameVR can browse
- `lib/simple/`: Simple Mode (`--simple` or opening a file directly)
- `lib/platform/`: native/web splits (key-value store, Bluetooth, init)

`media_kit` comes from a fork (see `pubspec.yaml`). FFmpeg must be on PATH for
thumbnails.
