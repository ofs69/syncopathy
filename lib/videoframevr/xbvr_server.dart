import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:syncopathy/external_player/library/library_server.dart';
import 'package:syncopathy/external_player/library/published_library.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/videoframevr/xbvr_api.dart';

/// Letters and digits that cannot be mistaken for one another, since the code
/// is read off a monitor and typed in a headset.
const String _codeAlphabet = 'abcdefghjkmnpqrstuvwxyz23456789';

/// Long enough that guessing it over a network would take decades, which is why
/// nothing has to count wrong guesses and nobody can lock the user out.
const int _codeLength = 8;

/// Entries in a page unless asked for fewer or more, and the most in one. XBVR
/// has no upper limit; VideoFrameVR asks for 500.
const int _defaultPage = 100;
const int _largestPage = 1000;

/// How often a video that is not on the list is worth making the list again
/// for. VideoFrameVR may be showing a list from before some were removed, and
/// asks for the picture of every one it scrolls past.
const Duration _relistAfter = Duration(seconds: 10);

/// Makes the private part of the library's address.
String generateXbvrAccessCode() {
  final random = Random.secure();
  return [
    for (var i = 0; i < _codeLength; i++)
      _codeAlphabet[random.nextInt(_codeAlphabet.length)],
  ].join();
}

/// Serves the library to VideoFrameVR, answering as XBVR does.
///
/// VideoFrameVR cannot sign in to an XBVR server, but it keeps whatever path
/// the user typed after the host in front of every request. So the address
/// itself carries the secret, and a request without it learns nothing.
///
/// Read only: ratings and "watched" marks VideoFrameVR offers to send back are
/// refused.
class XbvrServer extends LibraryServer {
  final PublishedLibrary _library;

  /// The folders the library is made up of.
  final List<String> Function() _folders;

  String _accessCode = '';

  /// The entries last listed, by number.
  ///
  /// Pages are cut from it, so that a library that changes in between neither
  /// skips an entry nor repeats one. It is also the only way back from a number
  /// to an entry.
  Map<int, LibraryEntry> _listing = const {};
  DateTime? _listedAt;

  XbvrServer(
    this._library, {
    required String playerName,
    required List<String> Function() folders,
  }) : _folders = folders,
       super(playerName);

  /// Binds [address]:[port], letting in only who knows [accessCode].
  ///
  /// Restarts if already running, which is what cuts off a player that still
  /// uses an earlier code.
  Future<void> start({
    required String address,
    required int port,
    required String accessCode,
  }) => listen(
    address: address,
    port: port,
    prepare: () => _accessCode = accessCode.toLowerCase(),
  );

  @override
  Future<void> stop() {
    _accessCode = '';
    _listing = const {};
    _listedAt = null;
    return super.stop();
  }

  @override
  Future<void> handle(HttpRequest request) async {
    final segments = request.uri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();

    // Without regard to case: a headset's keyboard likes to start with a
    // capital.
    if (_accessCode.isEmpty ||
        segments.isEmpty ||
        segments.first.toLowerCase() != _accessCode) {
      await drain(request);
      Logger.warning(
        '$playerName: refused ${clientKey(request)}, which did not use the '
        'address shown in the settings',
      );
      await writeStatus(request.response, HttpStatus.notFound);
      return;
    }

    noteClient(request);
    await _route(request, segments.sublist(1));
  }

  Future<void> _route(HttpRequest request, List<String> path) async {
    if (path case ['api', 'scene', 'list']) {
      if (!allow(request, const {'POST'})) return;
      await _serveList(request);
      return;
    }

    // Nothing else is written to, and refusing is the honest answer to a
    // rating that would not be kept.
    if (!allow(request, const {'GET', 'HEAD'})) return;
    await drain(request);

    switch (path) {
      case ['api.json']:
        await writeJson(request, XbvrApi.description);
      case ['api', 'options', 'storage']:
        await writeJson(request, XbvrApi.storage(_folders()));
      case ['api', 'options', 'sites']:
        await writeJson(request, const <Object?>[]);
      case ['api', 'scene', final id]:
        final entry = _entry(int.tryParse(id));
        await writeJson(
          request,
          entry == null ? XbvrApi.noScene : _scene(entry),
        );
      case ['api', 'dms', 'file', final id]:
        final entry = _entry(int.tryParse(id));
        if (entry == null) {
          await writeStatus(request.response, HttpStatus.notFound);
        } else {
          await serveMedia(request, entry);
        }
      case ['img', ...final cover]:
        await serveThumbnail(
          request,
          _library,
          _entry(XbvrApi.idOfCover(cover)),
        );
      default:
        await writeStatus(request.response, HttpStatus.notFound);
    }
  }

  /// One page of the library.
  Future<void> _serveList(HttpRequest request) async {
    final query = _object(await readBody(request));
    final offset = max(0, _integer(query['offset']) ?? 0);
    final limit = (_integer(query['limit']) ?? _defaultPage).clamp(
      1,
      _largestPage,
    );

    if (offset == 0 || _listing.isEmpty) _relist();
    if (offset == 0) {
      Logger.info('$playerName: listed ${_listing.length} videos');
    }
    await writeJson(
      request,
      XbvrApi.page(
        _listing.values.skip(offset).take(limit).map(_scene),
        total: _listing.length,
      ),
    );
  }

  Map<String, Object?> _scene(LibraryEntry entry) =>
      XbvrApi.scene(entry, fileSize: _library.indexedFileSize(entry));

  void _relist() {
    _listing = {
      for (final entry in _library.allEntries()) xbvrNumber(entry.id): entry,
    };
    _listedAt = DateTime.now();
  }

  /// The entry [number] stands for as it is now, or null when there is none.
  LibraryEntry? _entry(int? number) {
    if (number == null) return null;
    if (!_listing.containsKey(number)) {
      final listedAt = _listedAt;
      if (_listing.isNotEmpty &&
          listedAt != null &&
          DateTime.now().difference(listedAt) < _relistAfter) {
        return null;
      }
      _relist();
    }
    final listed = _listing[number];
    return listed == null ? null : _library.entryById(listed.id);
  }

  static Map<String, Object?> _object(String? body) {
    if (body == null) return const {};
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, Object?> ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }

  static int? _integer(Object? value) => value is num ? value.toInt() : null;
}
