import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/library/media_library_source.dart';
import 'package:syncopathy/external_player/library/published_library.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/persistence/service/media_service.dart';

class _FakeMediaService extends Fake implements MediaService {
  @override
  final Signal<List<MediaFile>> allMediaFiles = signal([]);

  @override
  MediaFile? getByHash(String hash) =>
      allMediaFiles.value.where((file) => file.fileHash == hash).firstOrNull;
}

/// The library as external players get it.
void main() {
  late _FakeMediaService media;
  late bool decorate;
  late List<String> badges;
  late MediaLibrarySource source;

  MediaFile add(String name, {bool missing = false}) {
    final file = MediaFile(
      name: name,
      mediaPath: '/videos/$name.mp4',
      fileHash: 'hash-$name',
      playCount: 0,
      fileNotFound: missing,
    );
    media.allMediaFiles.value = [...media.allMediaFiles.value, file];
    return file;
  }

  setUp(() {
    media = _FakeMediaService();
    decorate = true;
    badges = ['playCount'];
    source = MediaLibrarySource(
      media,
      decorateThumbnails: () => decorate,
      enabledBadgeIds: () => badges,
      indexedFileSize: (path) => path == '/videos/clip.mp4' ? 1234 : null,
    );
  });

  LibraryEntry listed(String name) => source.entryById('hash-$name')!;

  test('lists what can be played, once each', () {
    add('b');
    add('a');
    add('gone', missing: true);
    expect(source.allEntries().map((e) => e.title), ['a', 'b']);
    expect(source.entryById('hash-gone'), isNull);
  });

  test('knows a file size only from the index', () {
    add('clip');
    add('other');
    expect(source.indexedFileSize(listed('clip')), 1234);
    expect(source.indexedFileSize(listed('other')), isNull);
  });

  group('the version of a thumbnail', () {
    test('changes with whatever is drawn on it', () {
      final clip = add('clip');
      add('other');
      final before = listed('clip').thumbnailVersion;
      expect(listed('clip').thumbnailVersion, before);
      expect(listed('other').thumbnailVersion, isNot(before));

      clip.playCount++;
      final played = listed('clip').thumbnailVersion;
      expect(played, isNot(before));

      badges = [];
      expect(listed('clip').thumbnailVersion, isNot(played));
    });

    test('stays the same while nothing is drawn on it', () {
      final clip = add('clip');
      final decorated = listed('clip').thumbnailVersion;
      decorate = false;
      final plain = listed('clip').thumbnailVersion;
      expect(plain, isNot(decorated));

      clip.playCount++;
      badges = [];
      expect(listed('clip').thumbnailVersion, plain);
    });
  });
}
