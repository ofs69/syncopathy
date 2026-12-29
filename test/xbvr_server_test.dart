import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:syncopathy/external_player/library/library_server.dart';
import 'package:syncopathy/external_player/library/published_library.dart';
import 'package:syncopathy/videoframevr/xbvr_server.dart';

import 'support/fake_library.dart';
import 'support/fake_library_browser.dart';

void main() {
  const code = 'k7m2p9xa';

  late Directory folder;
  late FakeLibrary library;
  late XbvrServer server;
  late FakeLibraryBrowser headset;

  /// Enough that a range can miss it, and no two neighbours the same.
  final bytes = Uint8List.fromList([
    for (var i = 0; i < 100000; i++) (i * 31 + i ~/ 256) % 256,
  ]);

  LibraryEntry entry(
    String id, {
    String? path,
    List<String> tags = const [],
    String thumbnailVersion = 'v1',
  }) => LibraryEntry(
    id: id,
    title: 'Title of $id',
    mediaPath: path ?? p.join(folder.path, '$id.mp4'),
    tags: tags,
    thumbnailVersion: thumbnailVersion,
  );

  FakeLibraryBrowser browse(String path) {
    final browser = FakeLibraryBrowser('http://127.0.0.1:${server.port}$path');
    addTearDown(browser.close);
    return browser;
  }

  Future<void> start([String accessCode = code]) async {
    await server.start(address: '127.0.0.1', port: 0, accessCode: accessCode);
    expect(server.state.value, LibraryServerState.running);
    headset = browse('/$accessCode');
  }

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('xbvr_test');
    addTearDown(() => folder.delete(recursive: true));
    await File(p.join(folder.path, 'clip.mp4')).writeAsBytes(bytes);
    library = FakeLibrary({'clip': entry('clip')});
    server = XbvrServer(
      library,
      playerName: 'VideoFrameVR',
      folders: () => [folder.path],
    );
    addTearDown(server.dispose);
    await start();
  });

  group('the private address', () {
    test('is the only one that answers', () async {
      for (final path in ['', '/wrongone', '/k7m2p9x', '/api.json']) {
        final stranger = browse(path);
        for (final request in [
          '/api.json',
          '/api/options/storage',
          '/api/scene/1',
          '/',
        ]) {
          final answer = await stranger.send('GET', request);
          expect(answer.status, 404, reason: '$path$request');
          expect(answer.body, isEmpty);
        }
        final list = await stranger.send('POST', '/api/scene/list', body: '{}');
        expect(list.status, 404);
        expect(list.body, isEmpty);
      }
      expect(library.listed, 0);
      expect(
        server.clientAddress.value,
        isNull,
        reason: 'a stranger must not decide where Syncopathy connects to',
      );

      await headset.getJson('/api.json');
      expect(server.clientAddress.value, '127.0.0.1');
    });

    test('forgives the capital a headset keyboard starts with', () async {
      expect(await browse('/K7M2p9xa').sync(), hasLength(1));
    });

    test('stops working once there is a new one', () async {
      final video = (await headset.sync()).single;
      final old = '/$code';

      await start('newcode2');

      expect((await browse(old).send('GET', '/api.json')).status, 404);
      expect((await browse(old).stream(video, 'bytes=0-0')).status, 404);
      expect(await headset.sync(), hasLength(1));
    });

    test('without one nobody gets in', () async {
      await server.start(address: '127.0.0.1', port: 0, accessCode: '');
      expect((await browse('').send('GET', '/api.json')).status, 404);
      expect((await browse('/').send('GET', 'api.json')).status, 404);
      expect((await browse('/any').send('GET', '/api.json')).status, 404);
    });

    test('is different every time and easy to read', () {
      final codes = {for (var i = 0; i < 200; i++) generateXbvrAccessCode()};
      expect(codes, hasLength(200));
      for (final made in codes) {
        expect(made, matches(r'^[a-hjkmnp-z2-9]{8}$'));
      }
    });
  });

  group('the list', () {
    test('holds every video once, over several pages', () async {
      for (var i = 0; i < 1203; i++) {
        library.entries['e$i'] = entry('e$i');
      }

      final videos = await headset.sync();

      expect(videos.map((v) => v.title).toSet(), {
        for (final listed in library.entries.values) listed.title,
      });
      expect(library.listed, 1, reason: 'one list for all pages');
    });

    test('stays whole when the library changes in between', () async {
      for (var i = 0; i < 600; i++) {
        library.entries['e$i'] = entry('e$i');
      }

      final videos = await headset.sync(
        beforePage: (offset) {
          if (offset == 0) return;
          library.entries.remove('e0');
          library.entries['new'] = entry('new');
        },
      );
      expect(videos, hasLength(601));

      expect(
        (await headset.sync()).map((v) => v.title),
        allOf(contains('Title of new'), isNot(contains('Title of e0'))),
      );
    });

    test('says what there is to say about a video', () async {
      library.fileSizes['clip'] = 5 << 30;
      library.entries['clip'] = LibraryEntry(
        id: 'clip',
        title: 'A Clip',
        mediaPath: p.join(folder.path, 'clip.mp4'),
        durationSeconds: 12.5,
        width: 3840,
        height: 1920,
        addedOn: DateTime.utc(2026, 3, 4, 5, 6, 7),
        rating: 5,
        playCount: 3,
        tags: const [
          'Category:Best: of',
          'Interactive:Yes',
          'Speed:Fast',
          'Resolution:4K',
          'Watched:Yes',
          'Rating:Liked',
        ],
      );

      final video = (await headset.sync()).single;

      expect(video.title, 'A Clip');
      expect(video.scene['added_date'], startsWith('2026-03-04T05:06:07'));
      expect(video.scene['added_date'], endsWith('Z'));
      expect(video.scene['star_rating'], 5);
      expect(video.scene['is_watched'], isTrue);
      expect(video.tags, ['Best: of', 'Interactive', 'Speed: Fast']);
      expect(video.file, containsPair('duration', 12.5));
      expect(video.file, containsPair('video_width', 3840));
      expect(video.file, containsPair('video_height', 1920));
      expect(video.file, containsPair('size', 5 << 30));
      // What the remote control will name it by.
      expect(video.path, p.join(folder.path, 'clip.mp4'));
    });

    test('a video without a script is not tagged as having one', () async {
      library.entries['clip'] = entry('clip', tags: ['Interactive:No']);
      expect((await headset.sync()).single.tags, isEmpty);
    });

    test('names the folders of the library', () async {
      expect(await headset.getJson('/api/options/storage'), {
        'volumes': [
          {'id': 1, 'type': 'local', 'path': folder.path},
        ],
      });
    });

    test('never mentions the scripts, which would drive the device', () async {
      library.scriptFiles['clip'] = [utf8.encode('{"actions":[]}')];
      final video = (await headset.sync()).single;

      final scene = await headset.getJson('/api/scene/${video.id}');

      expect(scene, video.scene);
      expect(jsonEncode(scene), isNot(contains('script')));
    });

    test('copes with a request that makes no sense', () async {
      for (final body in [
        '',
        'nonsense',
        '[]',
        '{"limit":-5,"offset":-1}',
        '{"limit":"many","offset":null}',
        '{"limit":1e9,"offset":0}',
      ]) {
        final answer = await headset.send(
          'POST',
          '/api/scene/list',
          body: body,
        );
        expect((answer.json as Map)['scenes'], hasLength(1), reason: body);
      }
      final beyond = await headset.send(
        'POST',
        '/api/scene/list',
        body: '{"offset":50}',
      );
      expect(beyond.json, {'results': 1, 'scenes': isEmpty});
    });
  });

  group('a video', () {
    test('streams from any position', () async {
      final video = (await headset.sync()).single;
      expect(await headset.open(video), bytes.length);

      final middle = await headset.stream(video, 'bytes=70000-79999');
      expect(middle.status, 206);
      expect(middle.body, bytes.sublist(70000, 80000));

      final beyond = await headset.stream(video, 'bytes=100000-');
      expect(beyond.status, 416);
    });

    test('says when its file has changed underneath', () async {
      final video = (await headset.sync()).single;
      final first = await headset.stream(video, 'bytes=0-9');
      final modified = first.header(HttpHeaders.lastModifiedHeader);
      expect(modified, isNotNull);

      final same = await headset.stream(
        video,
        'bytes=10-19',
        ifRange: modified,
      );
      expect(same.status, 206);
      expect(same.body, bytes.sublist(10, 20));

      final changed = await headset.stream(
        video,
        'bytes=10-19',
        ifRange: HttpDate.format(DateTime.utc(2001)),
      );
      expect(changed.status, 200);
      expect(changed.body, bytes);
    });

    test('keeps its address when Syncopathy restarts', () async {
      final video = (await headset.sync()).single;
      await start();
      expect(await headset.open(video), bytes.length);
    });

    test('that has left the library is gone', () async {
      library.entries['other'] = entry('other');
      final video = (await headset.sync()).firstWhere(
        (v) => v.title == 'Title of clip',
      );
      final listed = library.listed;
      library.entries.remove('clip');

      expect((await headset.stream(video, 'bytes=0-0')).status, 404);
      expect((await headset.cover(video)).status, 404);
      expect(await headset.getJson('/api/scene/${video.id}'), {'id': 0});
      expect(await headset.getJson('/api/scene/12345'), {'id': 0});
      expect(
        library.listed,
        listed,
        reason: 'a stale list must not cost one of ours per picture',
      );
    });

    test('whose file is missing is a 404 that names no path', () async {
      library.entries['gone'] = entry('gone');
      final video = (await headset.sync()).last;
      final answer = await headset.stream(video, 'bytes=0-0');
      expect(answer.status, 404);
      expect(answer.body, isEmpty);
    });

    test('is never picked by a path', () async {
      for (final path in [
        '/api/dms/file/clip',
        '/api/dms/file/${Uri.encodeComponent(p.join(folder.path, 'clip.mp4'))}',
        '/api/dms/file/%2e%2e%2f%2e%2e%2fclip.mp4',
        '/api/dms/file',
        '/img',
        '/img/clip',
        '/api/dms/preview/1',
      ]) {
        final answer = await headset.send('GET', path);
        expect(answer.status, 404, reason: path);
        expect(answer.body, isEmpty, reason: path);
      }
    });
  });

  group('external subtitles', () {
    Future<List<Map>> tracks(BrowsedVideo video) async {
      final scene = await headset.getJson('/api/scene/${video.id}') as Map;
      return (scene['file'] as List)
          .cast<Map>()
          .where((f) => f['type'] == 'subtitles')
          .toList();
    }

    test('only advertises matching files on the individual scene', () async {
      final expected = [
        'clip.srt',
        'clip.en.srt',
        'clip.jpn.ASS',
        'clip.ssa',
        'clip.en.forced.srt',
      ];
      for (final name in [
        ...expected,
        'clip2.srt',
        'clip.extra.srt',
        'clip.funscript',
        'clip.en.vtt',
        'other.srt',
      ]) {
        await File(
          p.join(folder.path, name),
        ).writeAsString('Captions for $name');
      }
      await Directory(p.join(folder.path, 'clip.fr.srt')).create();
      final video = (await headset.sync()).single;
      expect(video.scene['file'], hasLength(1));
      final subtitles = await tracks(video);
      expect(subtitles.map((f) => f['filename']), unorderedEquals(expected));
      expect(subtitles.map((f) => f['id']).toSet(), hasLength(expected.length));
      expect(await tracks(video), subtitles);
      for (final track in subtitles) {
        expect(track['id'], isNot(video.id));
        final path = "/api/dms/file/${track['id']}?dnt=true";
        final answer = await headset.send('GET', path);
        expect(answer.status, 200);
        expect(utf8.decode(answer.body), "Captions for ${track['filename']}");
        expect((await browse('/wrong').send('GET', path)).status, 404);
      }
      expect(await headset.open(video), bytes.length);
    });

    test('rescans on demand and drops missing or detached tracks', () async {
      final video = (await headset.sync()).single;
      expect(await tracks(video), isEmpty);
      final file = await File(
        p.join(folder.path, 'clip.en.srt'),
      ).writeAsString('hello');
      final id = (await tracks(video)).single['id'];
      final path = '/api/dms/file/$id';
      expect(
        (await headset.send(
          'HEAD',
          path,
        )).header(HttpHeaders.contentLengthHeader),
        '5',
      );
      await file.delete();
      expect((await headset.send('GET', path)).status, 404);
      await file.writeAsString('hello');
      expect((await tracks(video)).single['id'], id);
      library.entries.remove('clip');
      expect((await headset.send('GET', path)).status, 404);
    });

    test(
      'never follows a link even if it replaced a listed file',
      () async {
        final file = await File(
          p.join(folder.path, 'clip.srt'),
        ).writeAsString('hello');
        final video = (await headset.sync()).single;
        final id = (await tracks(video)).single['id'];
        await file.delete();
        await Link(file.path).create(p.join(folder.path, 'clip.mp4'));
        expect(await tracks(video), isEmpty);
        expect((await headset.send('GET', '/api/dms/file/$id')).status, 404);
      },
      skip: Platform.isWindows
          ? 'File symlink creation requires privileges'
          : false,
    );
  });

  test(
    'a direct link serves just its video, without granting library access',
    () async {
      final name = 'Test 180_SBS #1 + á.mp4';
      final path = p.join(folder.path, name);
      await File(path).writeAsBytes(bytes);
      library.entries['new'] = entry('new', path: path);
      final url = server.streamUrl('new', host: '127.0.0.1', playing: '')!;
      final uri = Uri.parse(url);
      expect(uri.pathSegments.last, name);
      expect(server.pathForStream(url), path);
      expect(server.pathForStream('$url?other'), isNull);
      final player = browse('');
      final response = await player.send(
        'GET',
        uri.path,
        headers: {'Range': 'bytes=1-3'},
      );
      expect(response.status, 206);
      expect(response.body, bytes.sublist(1, 4));
      expect(server.clientAddress.value, isNull);
      expect((await player.send('GET', '${uri.path}/api.json')).status, 404);
      expect((await player.send('POST', uri.path)).status, 405);
      library.entries.remove('new');
      expect((await player.send('GET', uri.path)).status, 404);
      expect(server.pathForStream(url), isNull);
      library.entries['new'] = entry('new', path: path);
      await start('changed');
      expect(server.pathForStream(url), isNull);
      expect((await browse('').send('GET', uri.path)).status, 404);
    },
  );

  group('a picture', () {
    test('is served at the address it was listed with', () async {
      library.thumbnails['clip'] = Uint8List.fromList([1, 2, 3]);
      final video = (await headset.sync()).single;
      // Anything else is dropped as an address nothing can be fetched from.
      expect(video.scene['cover_url'], startsWith('http://'));

      final cover = await headset.cover(video);

      expect(cover.status, 200);
      expect(cover.header(HttpHeaders.contentTypeHeader), 'image/jpeg');
      expect(cover.body, [1, 2, 3]);
    });

    test('gets another address when it changes, and only then', () async {
      Future<Object?> address() async =>
          (await headset.sync()).single.scene['cover_url'];

      final before = await address();
      expect(await address(), before);
      library.entries['clip'] = entry('clip', thumbnailVersion: 'v2');
      expect(await address(), isNot(before));
    });
  });

  test('takes no ratings or watched marks', () async {
    final video = (await headset.sync()).single;
    for (final path in [
      '/api/scene/rate/${video.id}',
      '/api/scene/toggle',
      '/api/scene/${video.id}',
      '/api.json',
    ]) {
      expect(
        (await headset.send('POST', path, body: '{"rating":5}')).status,
        405,
        reason: path,
      );
    }
    expect((await headset.send('DELETE', '/api/scene/list')).status, 405);
  });

  test('says so when the port is taken', () async {
    final other = XbvrServer(library, playerName: 'Other', folders: () => []);
    addTearDown(other.dispose);
    await other.start(
      address: '127.0.0.1',
      port: server.port!,
      accessCode: code,
    );
    expect(other.state.value, LibraryServerState.failed);
    expect(other.lastError.value, contains('${server.port}'));
  });
}
