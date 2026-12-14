import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/model/playlist_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';

void main() {
  test('resolves equivalent paths and reads the current mpv entry', () {
    final playlist = PlaylistModel.fromJson('''[
      {"id":41,"filename":"clips/a.mp4"},
      {"id":42,"filename":"clips/b.mp4","current":true,"title":"B"}
    ]''');
    expect(playlist.currentIndex.value, 1);
    expect(playlist.currentPlaylistItem.value?.id, 42);
    expect(playlist.entries.value.first.current, isFalse);
    final video = MediaFile(
      name: 'B',
      mediaPath: 'clips/tmp/../b.mp4',
      playCount: 0,
      fileHash: 'b',
      fileNotFound: false,
    );
    expect(playlist.getIndexForVideo(video), 1);
    expect(playlist.canonicalFilenames.value, hasLength(2));
    video.mediaPath = 'other.mp4';
    expect(playlist.getIndexForVideo(video), -1);
  });

  test('missing or invalid playlists have no current entry', () {
    for (final input in ['{', 'null', '{}', '[null,{},{"id":1}]']) {
      final playlist = PlaylistModel.fromJson(input);
      expect(playlist.entries.value, isEmpty);
      expect(playlist.currentIndex.value, -1);
      expect(playlist.currentPlaylistItem.value, isNull);
    }
  });

  test('one malformed item does not discard other playable entries', () {
    final playlist = PlaylistModel.fromJson('''[
      {"id":1,"filename":"a.mp4"},
      {"id":"bad","filename":"x.mp4"},
      {"id":2,"filename":false},
      {"id":3,"filename":"b.mp4","current":true}
    ]''');
    expect(playlist.entries.value.map((item) => item.id), [1, 3]);
    expect(playlist.currentIndex.value, 1);
  });
}
