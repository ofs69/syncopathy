import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show Player;
import 'package:media_kit_video/media_kit_video.dart'
    show PlatformVideoController, VideoRendererInfo;
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/model/playlist_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/media_kit_player/media_kit_video_player.dart';
import 'package:syncopathy/player/media_kit_player/native.dart';

class _VideoOutput implements PlatformVideoController {
  _VideoOutput(this.rendererInfo);

  @override
  final VideoRendererInfo rendererInfo;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RejectingPlayer implements Player {
  @override
  Future<void> jump(int index) async {
    throw StateError('Playlist jump failed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _JumpRecorder extends _RejectingPlayer {
  final List<int> jumps = [];

  @override
  Future<void> jump(int index) async => jumps.add(index);
}

class _QueuedVideoPlayer extends MediaKitVideoPlayer {
  _QueuedVideoPlayer(MediaFile media, [Player? decoder])
    : super(embeddedPlayer: false) {
    player = decoder ?? _RejectingPlayer();
    currentPlaylist = signal(
      PlaylistModel([PlaylistItem(0, media.mediaPath, true)]),
    );
  }

  @override
  final ReadonlySignal<bool> paused = signal(true);
}

void main() {
  test('software fallback retains the GL failure and active decoder', () async {
    final diagnostics = EmbeddedVideoDiagnostics();
    final entries = logStream.take(2).toList();
    final output = _VideoOutput((
      renderer: 'software',
      driver: null,
      fallbackReason: 'eglMakeCurrent failed: 0x3002',
    ));
    await diagnostics.logRenderer(Future.value(output));
    await diagnostics.logDecoder('nvdec-copy');
    final logs = await entries;
    expect(logs.first.level, LogLevel.warning);
    expect(
      logs.first.message,
      'Embedded video renderer: software (eglMakeCurrent failed: 0x3002)',
    );
    expect(logs.last.message, 'Embedded video decoder: nvdec-copy');
  });

  test('EGL rendering is independent of decoder changes', () async {
    final diagnostics = EmbeddedVideoDiagnostics();
    final entries = logStream.take(3).map((entry) => entry.message).toList();
    final output = _VideoOutput((
      renderer: 'OpenGL ES (EGL)',
      driver: 'Test GPU',
      fallbackReason: null,
    ));
    await diagnostics.logRenderer(Future.value(output));
    await diagnostics.logDecoder('');
    await diagnostics.logDecoder('no');
    await diagnostics.logDecoder('no');
    await diagnostics.logDecoder('nvdec');
    expect(await entries, [
      'Embedded video renderer: OpenGL ES (EGL) on Test GPU',
      'Embedded video decoder: software',
      'Embedded video decoder: nvdec',
    ]);
  });

  test('unloading a file stops the clock even without an mpv pause event', () {
    final path = signal('one.mp4');
    final mpvPaused = signal(false);
    final paused = nativePlaybackPaused(path, mpvPaused);
    expect(paused.value, isFalse);
    path.value = '';
    expect(paused.value, isTrue);
    mpvPaused.value = true;
    path.value = 'two.mp4';
    expect(paused.value, isTrue);
    mpvPaused.value = false;
    expect(paused.value, isFalse);
  });

  test(
    'opening a queued video propagates an asynchronous jump failure',
    () async {
      final video = MediaFile(
        name: 'Fixture',
        mediaPath: 'fixture.mp4',
        fileHash: 'fixture',
        playCount: 0,
        fileNotFound: false,
      );
      final player = _QueuedVideoPlayer(video);
      await expectLater(player.openSingleVideo(video), throwsStateError);
    },
  );

  test('a refused video plays once playback is taken back', () async {
    final alerts = AlertManager();
    getIt.registerSingleton<AlertManager>(alerts);
    addTearDown(() => getIt.unregister<AlertManager>());
    final video = MediaFile(
      name: 'Fixture',
      mediaPath: 'fixture.mp4',
      fileHash: 'fixture',
      playCount: 0,
      fileNotFound: false,
    );
    final decoder = _JumpRecorder();
    final player = _QueuedVideoPlayer(video, decoder);
    final active = ActivePlaybackSession(player);
    player.bindOwnership(active);
    final headset = ExternalPlaybackSession(
      sessionName: 'Headset',
      resolve: (_, _) => video,
    );
    ExternalPlayerCoordinator(active).register(
      ExternalPlayer(
        session: headset,
        mayDrive: signal(true),
        reachable: signal(true),
      ),
    );
    headset.reportOpened(id: 'clip');

    await player.openSingleVideo(video);
    expect(decoder.jumps, isEmpty);
    final alert = alerts.alerts.single;
    expect(alert.message, startsWith('Headset has a video open'));
    expect(alert.action!.offered.value, isTrue);

    alerts.takeAction(alert);
    await pumpEventQueue();
    expect(active.value, same(player));
    expect(decoder.jumps, [0]);
    expect(alert.action!.offered.value, isFalse);
  });
}
