import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show Player;
import 'package:signals/signals.dart';
import 'package:syncopathy/model/playlist_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/media_kit_player/media_kit_video_player.dart';
import 'package:syncopathy/player/media_kit_player/native.dart';

class _RejectingPlayer implements Player {
  @override
  Future<void> jump(int index) async {
    throw StateError('Playlist jump failed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QueuedVideoPlayer extends MediaKitVideoPlayer {
  _QueuedVideoPlayer(MediaFile media) : super(embeddedPlayer: false) {
    player = _RejectingPlayer();
    currentPlaylist = signal(
      PlaylistModel([PlaylistItem(0, media.mediaPath, true)]),
    );
  }

  @override
  final ReadonlySignal<bool> paused = signal(true);
}

void main() {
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
}
