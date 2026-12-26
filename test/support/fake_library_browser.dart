import 'dart:convert';
import 'dart:io';

/// VideoFrameVR's half of the conversation with an XBVR server.
///
/// Asks what its source asks, in the same order, and is as strict about the
/// answers: whatever it would silently leave out or give up on throws here.
class FakeLibraryBrowser {
  /// The address as the user typed it, path and all.
  final Uri address;

  final HttpClient _client = HttpOverrides.runWithHttpOverrides(
    HttpClient.new,
    _RealHttp(),
  );

  FakeLibraryBrowser(String address) : address = Uri.parse(address);

  void close() => _client.close(force: true);

  /// Everything its Connect and Sync now do, and what they end up listing.
  Future<List<BrowsedVideo>> sync({
    void Function(int offset)? beforePage,
  }) async {
    final api = await getJson('/api.json') as Map;
    if ((api['info'] as Map)['title'] != 'XBVR API') {
      throw const FormatException('Not an XBVR server');
    }
    final storage = await getJson('/api/options/storage') as Map;
    final elsewhere = {
      for (final volume in storage['volumes'] as List)
        if ((volume as Map)['type'] != 'local') volume['id'],
    };

    final videos = <int, BrowsedVideo>{};
    int? total;
    for (var offset = 0; ;) {
      beforePage?.call(offset);
      final answer = await send(
        'POST',
        '/api/scene/list',
        body: jsonEncode({
          'isAvailable': true,
          'limit': 500,
          'offset': offset,
          'sort': 'scene_id_desc',
        }),
      );
      final page = answer.json as Map;
      final results = page['results'] as int;
      if (results != (total ??= results)) {
        throw const FormatException('The pages do not fit together');
      }
      final scenes = page['scenes'] as List;
      for (final scene in scenes) {
        final video = BrowsedVideo(scene as Map<String, Object?>);
        if (video.id == 0) throw const FormatException('A scene without an id');
        if (videos.containsKey(video.id)) {
          throw FormatException('Listed twice: ${video.title}');
        }
        if (video.file['type'] != 'video' ||
            elsewhere.contains(video.file['volume_id']) ||
            !RegExp(r'^[0-9a-f]{1,16}$').hasMatch('${video.file['oshash']}')) {
          throw FormatException('Would not be listed: ${video.title}');
        }
        videos[video.id] = video;
      }
      offset += scenes.length;
      if (scenes.isEmpty || offset >= results) break;
    }
    if (videos.length != total) {
      throw const FormatException('Some scenes are missing');
    }
    if (await getJson('/api/options/sites') is! List) {
      throw const FormatException('No list of sites');
    }
    return videos.values.toList();
  }

  /// Opens a video as its player does: one byte first, for the length.
  Future<int> open(BrowsedVideo video) async {
    final answer = await stream(video, 'bytes=0-0');
    final length = RegExp(
      r'^bytes 0-0/(\d+)$',
    ).firstMatch(answer.header(HttpHeaders.contentRangeHeader) ?? '');
    if (answer.status != 206 || length == null) {
      throw HttpException('Did not open: ${answer.status}');
    }
    return int.parse(length.group(1)!);
  }

  Future<Answer> stream(BrowsedVideo video, String range, {String? ifRange}) =>
      send(
        'GET',
        '/api/dms/file/${video.file['id']}?dnt=true',
        headers: {
          HttpHeaders.rangeHeader: range,
          HttpHeaders.ifRangeHeader: ?ifRange,
        },
      );

  Future<Answer> cover(BrowsedVideo video) =>
      send('GET', '/img/${video.scene['cover_url']}');

  Future<Object?> getJson(String path) async => (await send('GET', path)).json;

  /// Asks for [path], which like VideoFrameVR's goes after whatever path the
  /// typed address already had.
  Future<Answer> send(
    String method,
    String path, {
    String? body,
    Map<String, String> headers = const {},
  }) async {
    final base = address.toString();
    final request = await _client.openUrl(method, Uri.parse('$base$path'));
    headers.forEach(request.headers.set);
    if (body != null) request.write(body);
    final response = await request.close();
    return Answer(response.statusCode, response.headers, [
      await for (final chunk in response) ...chunk,
    ]);
  }
}

class BrowsedVideo {
  final Map<String, Object?> scene;

  BrowsedVideo(this.scene);

  int get id => scene['id']! as int;
  String get title => scene['title']! as String;
  Map<String, Object?> get file =>
      (scene['file']! as List).single as Map<String, Object?>;
  List<String> get tags => [
    for (final tag in scene['tags']! as List) (tag as Map)['name'] as String,
  ];

  /// What the remote control reports while this one plays: folder and name put
  /// back together the way the folder is written.
  String get path {
    final folder = file['path']! as String;
    final windows = folder.contains(r'\') && !folder.contains('/');
    final slash = folder.endsWith('/') || folder.endsWith(r'\')
        ? ''
        : windows
        ? r'\'
        : '/';
    return '$folder$slash${file['filename']}';
  }
}

/// One response, already read into memory.
class Answer {
  final int status;
  final HttpHeaders headers;
  final List<int> body;

  Answer(this.status, this.headers, this.body);

  String? header(String name) => headers.value(name);

  Object? get json {
    if (status != 200) throw HttpException('HTTP $status');
    return jsonDecode(utf8.decode(body));
  }
}

/// A widget test replaces every HTTP client with one that answers 400.
class _RealHttp extends HttpOverrides {}
