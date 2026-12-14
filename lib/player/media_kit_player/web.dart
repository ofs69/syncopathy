import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart' hide Video;
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/player/media_kit_player/media_kit_video_player.dart';
import 'package:web/web.dart' as web;

/// One-time initialization of the playback engine, before any player is built.
void initPlaybackEngine() => MediaKit.ensureInitialized();

class MediaKitPlayerImpl extends MediaKitVideoPlayer {
  @override
  ReadonlySignal<bool> get paused => _paused;
  late final ReadonlySignal<bool> _paused;

  // media_kit removes the HTML view while dimensions are unknown. The
  // browser can report canplay before Flutter has reattached the platform
  // view, and will pause a detached element even if play() succeeded.
  @override
  Future<void> waitForVideoSurface() async {
    // The analyzer resolves media_kit's non-web stub, which omits element.
    // ignore: undefined_getter
    final web.HTMLVideoElement element = (player.platform as WebPlayer).element;
    if (!embeddedPlayer || element.videoWidth == 0) return; // Audio only.
    final elapsed = Stopwatch()..start();
    do {
      await WidgetsBinding.instance.endOfFrame;
      if (element.isConnected) return;
    } while (elapsed.elapsed < const Duration(seconds: 2));
    throw const FormatException('Could not display the video.');
  }

  /// Accepted for signature parity with the native implementation. The web
  /// player decodes in the browser, which exposes no equivalent knob.
  MediaKitPlayerImpl({
    required super.embeddedPlayer,
    ReadonlySignal<String>? hwdec,
  }) {
    player = Player(configuration: PlayerConfiguration(title: "syncopathy"));
    controller = embeddedPlayer ? VideoController(player) : null;
    _paused = player.stream.playing
        .map((p) => !p)
        .toSyncSignal(!player.state.playing);
    initSignals(player);
  }
}
