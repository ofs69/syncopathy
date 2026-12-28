import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart' hide Video;
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/player/media_kit_player/media_kit_video_player.dart';
import 'package:syncopathy/player/media_kit_player/viewport_video_texture.dart';

/// One-time initialization of the playback engine, before any player is built.
void initPlaybackEngine() => MediaKit.ensureInitialized();

ReadonlySignal<bool> nativePlaybackPaused(
  ReadonlySignal<String> loadedPath,
  ReadonlySignal<bool> mpvPaused,
) => computed(() => loadedPath.value.isEmpty || mpvPaused.value);

/// Renderer selection happens once, while the decoder can change during playback.
class EmbeddedVideoDiagnostics {
  String? _lastDecoder;

  Future<void> logRenderer(Future<PlatformVideoController> platform) async {
    VideoRendererInfo? info;
    try {
      info = (await platform).rendererInfo;
    } catch (_) {
      Logger.warning('Embedded video renderer initialization failed');
      return;
    }
    if (info == null) {
      Logger.warning('Embedded video renderer information unavailable');
      return;
    }
    final driver = info.driver;
    final reason = info.fallbackReason;
    final message = 'Embedded video renderer: ${info.renderer}';
    if (reason != null) {
      Logger.warning('$message ($reason)');
    } else {
      Logger.info(driver == null ? message : '$message on $driver');
    }
  }

  Future<void> logDecoder(String hwdec) async {
    if (hwdec.isEmpty || hwdec == _lastDecoder) return;
    _lastDecoder = hwdec;
    final decoder = hwdec == 'no' ? 'software' : hwdec;
    Logger.info('Embedded video decoder: $decoder');
  }
}

class MediaKitPlayerImpl extends MediaKitVideoPlayer {
  @override
  late final ReadonlySignal<bool> paused = nativePlaybackPaused(
    loadedPath,
    _mpvPaused,
  );
  final Signal<bool> _mpvPaused = signal(true);

  @override
  Future<double?> queryDuration() async {
    final platform = player.platform;
    if (platform is! NativePlayer) return null;
    try {
      // Empty while the file is still opening.
      return double.tryParse(await platform.getProperty('duration'));
    } catch (_) {
      return null;
    }
  }

  /// Last value written to mpv, so the reactive re-apply below can skip writes
  /// that would change nothing.
  String _appliedHwdec;

  @override
  Widget? buildVideoSurface() {
    final surface = super.buildVideoSurface();
    if (surface == null || !Platform.isWindows) return surface;
    return SignalBuilder(
      builder: (context) {
        final width = videoWidth.value;
        final height = videoHeight.value;
        return ViewportVideoTexture(
          source: width == null || height == null
              ? null
              : Size(width.toDouble(), height.toDouble()),
          resize: (w, h) => controller!.setSize(width: w, height: h),
          child: surface,
        );
      },
    );
  }

  MediaKitPlayerImpl({
    required super.embeddedPlayer,
    required ReadonlySignal<String> hwdec,
  }) : _appliedHwdec = hwdec.value {
    player = Player(
      configuration: PlayerConfiguration(
        osc: !embeddedPlayer,
        externalWindow: !embeddedPlayer,
        aditionalLibMpvOptions: {
          'config': 'yes',
          // Point mpv at our app-owned config dir (set during platform init)
          // so it uses our mpv.conf/input.conf rather than the user's global
          // mpv configuration. Empty string falls back to mpv's defaults.
          'config-dir': mpvConfigDir ?? '',
          'input-default-bindings': 'yes',
          // Only takes effect for the external window, where there is no
          // VideoController; the embedded path is governed by the controller
          // configuration below, which mpv applies later and thus wins.
          'hwdec': _appliedHwdec,
          'border': 'yes',
          'geometry': "1280x720",
          'idle': 'yes',
          'force-window': embeddedPlayer ? 'no' : 'yes',
        },
        vo: embeddedPlayer ? 'libmpv' : 'gpu-next',
        title: "syncopathy",
      ),
    );
    controller = embeddedPlayer
        ? VideoController(
            player,
            configuration: VideoControllerConfiguration(
              vo: 'libmpv',
              hwdec: _appliedHwdec,
              // Wait for the Windows viewport before allocating an 8K texture.
              width: Platform.isWindows ? 1 : null,
              height: Platform.isWindows ? 1 : null,
            ),
          )
        : null;

    NativePlayer? nativePlayer;
    if (player.platform is NativePlayer) {
      nativePlayer = player.platform as NativePlayer;
    }
    assert(nativePlayer != null, "Non MPV player not supported");
    if (Platform.isLinux && controller != null) {
      final diagnostics = EmbeddedVideoDiagnostics();
      unawaited(diagnostics.logRenderer(controller!.platform.future));
      nativePlayer?.observeProperty('hwdec-current', diagnostics.logDecoder);
    }
    _mpvPaused.value = !player.state.playing;
    // mpv's pause property stays unchanged when the playlist is stopped.
    // Combine it with the loaded path so the playback clock also stops.
    nativePlayer?.observeProperty('pause', (value) async {
      _mpvPaused.value = value == 'yes';
    });
    initSignals(player);

    nativePlayer?.setProperty('keep-open', 'yes');
    // Prefetch the next playlist entry so switches don't pay the full load cost.
    nativePlayer?.setProperty('prefetch-playlist', 'yes');
    // Local files don't need the disk-backed cache (meant for network streams).
    nativePlayer?.setProperty('cache-on-disk', 'no');
    nativePlayer?.command(["keybind", "CLOSE_WIN", "ignore"]);
    nativePlayer?.command(["keybind", "q", "ignore"]);

    // Apply later changes to the setting without a restart. `hwdec` is one of
    // mpv's runtime-changeable options, and writing it as a property is the only
    // reliable way to change it: VideoController issues its own hwdec property
    // write once it attaches, after both the init options and mpv.conf have been
    // read, so anything set earlier would be overwritten.
    //
    // The first run is a no-op because _appliedHwdec already holds the value
    // baked into the configuration above.
    final mpv = nativePlayer;
    if (mpv != null) {
      effectAdd([
        effect(() {
          final value = hwdec.value;
          if (value == _appliedHwdec) return;
          _appliedHwdec = value;
          mpv.setProperty('hwdec', value);
        }),
      ]);
    }
  }
}
