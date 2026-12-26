import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/external_player/external_media_resolver.dart';
import 'package:syncopathy/heresphere/heresphere_server.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';

MediaFile entry(String hash, String path, {bool missing = false}) => MediaFile(
  name: hash,
  mediaPath: path,
  fileHash: hash,
  playCount: 0,
  fileNotFound: missing,
);

void main() {
  late MediaFile clip;
  late MediaFile other;
  late List<MediaFile> library;
  late ExternalMediaResolver resolver;

  setUp(() {
    clip = entry('hash-clip', r'Q:\media\clip.mp4');
    other = entry('hash-other', r'Q:\media\other.mp4');
    library = [clip, other];
    resolver = ExternalMediaResolver(
      byHash: (hash) => library.where((m) => m.fileHash == hash).firstOrNull,
      allMedia: () => library,
      idFromMediaUrl: hereSphereIdFromMediaUrl,
    );
  });

  group('by identifier', () {
    test('resolves an id this server issued', () {
      expect(resolver.byId('hash-clip'), clip);
    });

    test('an unknown id resolves to nothing', () {
      expect(resolver.byId('not-an-id'), isNull);
      expect(resolver.byId(''), isNull);
      expect(resolver.byId(null), isNull);
    });

    test('resolves the video URL HereSphere echoes back as the id', () {
      // Events do not carry the bare identifier: HereSphere reports the whole
      // metadata URL it fetched the entry from. Without this the session never
      // learns what is playing, and nothing hands over.
      expect(
        resolver.byId(
          'http://192.168.1.5:9678/hs/abcdef123456/video/hash-clip',
        ),
        clip,
      );
    });

    test('a video URL naming an unknown entry still resolves to nothing', () {
      expect(
        resolver.byId('http://192.168.1.5:9678/hs/abcdef123456/video/nope'),
        isNull,
      );
    });

    test('a trailing slash or query does not become part of the id', () {
      expect(
        resolver.byId('http://host:9678/hs/tok/video/hash-clip?x=1'),
        clip,
      );
      expect(resolver.byId('http://host:9678/hs/tok/video/hash-clip/'), clip);
    });

    test('an exact identifier wins over its own last segment', () {
      // A hash containing a separator must not be truncated before it is
      // tried as it stands.
      library = [entry('a/b', r'Q:\mediab.mp4'), entry('b', r'Q:\media.mp4')];
      expect(resolver.byId('a/b')?.fileHash, 'a/b');
    });

    test('an entry whose file is gone resolves to nothing', () {
      // Nothing to stream and nothing to drive, so it must not become the
      // session's current media.
      library = [entry('hash-gone', r'Q:\media\gone.mp4', missing: true)];
      expect(resolver.byId('hash-gone'), isNull);
    });
  });

  group('by the URL it is streamed from', () {
    test('takes the identifier out of a URL this server issued', () {
      expect(
        resolver.byMediaUrl(
          'http://192.168.1.5:9678/hs/abc123/media/hash-clip',
        ),
        clip,
      );
    });

    test('works after the token has been regenerated', () {
      // The player may still hold a URL from before the link was reissued. The
      // identifier in it is ours either way, and it is what names the media.
      expect(
        resolver.byMediaUrl(
          'http://host:9678/hs/a-different-token/media/hash-clip',
        ),
        clip,
      );
    });

    test('a URL naming an unknown id resolves to nothing', () {
      expect(
        resolver.byMediaUrl('http://host:9678/hs/tok/media/hash-nope'),
        isNull,
      );
    });

    test('a file the player opened itself resolves to nothing', () {
      // Not even at the very path of an entry: this player is never told one,
      // so a path from it always means its own storage.
      for (final own in [
        r'Q:\media\clip.mp4',
        r'D:\elsewhere\clip.mp4',
        'file:///Q:/media/clip.mp4',
        'http://nas/media/clip.mp4',
        'clip.mp4',
        'hash-clip',
      ]) {
        expect(resolver.byMediaUrl(own), isNull, reason: own);
      }
      expect(resolver.byMediaUrl(''), isNull);
      expect(resolver.byMediaUrl(null), isNull);
    });

    test('an entry whose file is gone resolves to nothing', () {
      library = [entry('hash-gone', r'Q:\media\gone.mp4', missing: true)];
      expect(
        resolver.byMediaUrl('http://host:9678/hs/tok/media/hash-gone'),
        isNull,
      );
    });

    test('a non-media route is not mistaken for one', () {
      expect(
        resolver.byMediaUrl('http://host:9678/hs/tok/video/hash-clip'),
        isNull,
      );
      expect(
        resolver.byMediaUrl('http://host:9678/hs/tok/thumb/hash-clip'),
        isNull,
      );
    });

    test('a media segment outside our prefix is not trusted', () {
      // Some other server's `/media/<something>` must not be read as one of our
      // identifiers.
      expect(
        resolver.byMediaUrl('http://elsewhere/api/media/hash-clip'),
        isNull,
      );
    });
  });

  group('by the full path', () {
    test('finds the file wherever the separators came from', () {
      expect(resolver.byPath(r'Q:\media\clip.mp4'), clip);
      expect(resolver.byPath('Q:/media/clip.mp4'), clip);

      final posix = entry('posix', '/srv/videos/100% real.mp4');
      final share = entry('share', r'\\nas\videos\clip.mp4');
      library.addAll([posix, share]);
      expect(resolver.byPath('/srv/videos/100% real.mp4'), posix);
      expect(resolver.byPath(r'\\nas\videos\clip.mp4'), share);
    });

    test('knows a backslash in a POSIX name from a separator', () {
      final odd = entry('odd', r'/srv/a\b.mp4');
      library.add(odd);
      expect(resolver.byPath(r'/srv/a\b.mp4'), odd);
      expect(resolver.byPath('/srv/a/b.mp4'), isNull);
    });

    test('a web address is not a path, even one that ends the same', () {
      library.add(entry('posix', '/srv/clip.mp4'));
      expect(resolver.byPath('http://nas/srv/clip.mp4'), isNull);
    });

    test('never settles for the name alone', () {
      expect(resolver.byPath('/videos/clip.mp4'), isNull);
      expect(resolver.byPath('media/clip.mp4'), isNull);
      expect(resolver.byPath('clip.mp4'), isNull);
      expect(resolver.byPath(''), isNull);
      expect(resolver.byPath(null), isNull);
    });

    test('tells apart what differs only in case', () {
      final upper = entry('upper', '/srv/Clip.mp4');
      final lower = entry('lower', '/srv/clip.mp4');
      library.addAll([upper, lower]);
      expect(resolver.byPath('/srv/Clip.mp4'), upper);
      expect(resolver.byPath('/srv/clip.mp4'), lower);
    });

    test('a missing file resolves to nothing', () {
      library.add(entry('gone', '/srv/gone.mp4', missing: true));
      expect(resolver.byPath('/srv/gone.mp4'), isNull);
    });
  });
}
