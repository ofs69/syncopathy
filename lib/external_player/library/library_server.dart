import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show mustCallSuper, protected, visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/library/byte_range.dart';
import 'package:syncopathy/external_player/library/published_library.dart';
import 'package:syncopathy/logging.dart';

/// Largest request body accepted. The largest any player sends is a few hundred
/// bytes; the cap keeps a hostile client from making us buffer something large.
const int _maxRequestBodyBytes = 64 * 1024;

enum LibraryServerState { stopped, starting, running, failed }

/// Serves the media library to one external player.
///
/// Everything that is the same whatever the player: binding the socket,
/// streaming files by byte range, thumbnails, and knowing where the player is.
/// Which requests exist, what they answer and who may ask is the integration's,
/// in [handle].
///
/// Native only: it binds a socket and reads files, neither of which the web
/// build has. Integrations resolve files from [PublishedLibrary] entries,
/// never from a path supplied by a client.
abstract class LibraryServer {
  /// The player this serves, for the log.
  final String playerName;

  LibraryServer(this.playerName);

  HttpServer? _server;

  /// Requests still being answered. [stop] waits for them so the media files
  /// they stream are closed by the time it returns.
  final Set<Future<void>> _inFlight = {};

  final Signal<LibraryServerState> _state = signal(LibraryServerState.stopped);
  ReadonlySignal<LibraryServerState> get state => _state;

  final Signal<String?> _lastError = signal(null);

  /// Why the last start attempt failed — a port already in use, an address that
  /// is not ours — or null when nothing has gone wrong.
  ReadonlySignal<String?> get lastError => _lastError;

  final Signal<String?> _clientAddress = signal(null);

  /// Where to reach the player, in a form that can be dialled.
  ///
  /// The channel that carries the player's clock runs the other way round from
  /// everything else here: the player listens and Syncopathy connects out to
  /// it. The address to connect to is not something a user should have to find
  /// and type — it is already known, because that same player is making these
  /// requests. This is that address.
  ReadonlySignal<String?> get clientAddress => _clientAddress;

  final StreamController<void> _clientActivity =
      StreamController<void>.broadcast();

  /// Fires whenever the player was just heard from.
  ///
  /// It carries one fact the clock channel cannot discover for itself: the
  /// player is up *now*. That channel dials out to a headset which is often
  /// asleep, so it backs off to fifteen seconds between attempts; a headset
  /// that has just asked us for a video frame is awake, and waiting out that
  /// backoff would leave the device still for no reason.
  Stream<void> get clientActivity => _clientActivity.stream;

  bool get isRunning => _server != null;

  /// The port actually bound, or null while stopped. Asking for port 0 gets one
  /// assigned, which is how tests bind without picking a fixed number.
  int? get port => _server?.port;

  /// Answers one request.
  ///
  /// Anything thrown is answered with a `500` and logged without the path,
  /// which can hold whatever lets the client in.
  @protected
  Future<void> handle(HttpRequest request);

  /// Binds [address]:[port], stopping first if already running.
  ///
  /// [prepare] runs in between, for whatever a stop resets and a start sets.
  ///
  /// Failure is reported through [state] and [lastError] rather than thrown: a
  /// busy port is a routine misconfiguration, not an application error.
  @protected
  Future<void> listen({
    required String address,
    required int port,
    void Function()? prepare,
  }) async {
    await stop();

    _state.value = LibraryServerState.starting;
    _lastError.value = null;
    prepare?.call();

    try {
      final bindAddress = await _resolveBindAddress(address);
      final server = await HttpServer.bind(bindAddress, port, v6Only: false);
      // Video bytes are already compressed and the JSON is tiny, so gzip would
      // only cost CPU.
      server.autoCompress = false;
      _server = server;
      _state.value = LibraryServerState.running;
      Logger.info(
        '$playerName server listening on '
        '${server.address.address}:${server.port}',
      );
      unawaited(_serve(server));
    } catch (e, st) {
      Logger.error('$playerName server failed to start', e, st);
      _fail(_describeBindFailure(e, address, port));
    }
  }

  @mustCallSuper
  Future<void> stop() async {
    final server = _server;
    _server = null;
    _clientAddress.value = null;
    if (server != null) {
      // force: a client parked on a stalled range request would otherwise hold
      // the port until it times out, and the next start would fail on it.
      try {
        await server.close(force: true);
      } catch (e) {
        Logger.warning('$playerName server close failed: $e');
      }
      // The forced close aborts every response, but a file stream only
      // releases its handle once its close completes. Bounded, so a stuck
      // request can never hold stop() up.
      await Future.wait([
        for (final dispatch in _inFlight) dispatch.catchError((Object _) {}),
      ]).timeout(const Duration(seconds: 5), onTimeout: () => const []);
      Logger.info('$playerName server stopped');
    }
    _state.value = LibraryServerState.stopped;
    _lastError.value = null;
  }

  @mustCallSuper
  Future<void> dispose() async {
    await stop();
    await _clientActivity.close();
  }

  void _fail(String message) {
    _lastError.value = message;
    _state.value = LibraryServerState.failed;
  }

  Future<void> _serve(HttpServer server) async {
    try {
      await for (final request in server) {
        // Deliberately not awaited: a media response can run for minutes, and
        // whatever the player asks for alongside it must not queue behind it.
        final dispatch = _dispatch(request);
        _inFlight.add(dispatch);
        unawaited(dispatch.whenComplete(() => _inFlight.remove(dispatch)));
      }
    } catch (e, st) {
      // Closing the server ends the loop through here too; only report it if
      // the server was still meant to be running.
      if (identical(_server, server)) {
        Logger.error('$playerName server loop ended', e, st);
        _server = null;
        _fail('Server stopped unexpectedly: $e');
      }
    }
  }

  Future<void> _dispatch(HttpRequest request) async {
    final response = request.response;
    // A client that walks away mid-response errors this future too; without a
    // handler it surfaces as an unhandled async error.
    unawaited(response.done.catchError((Object _) => response));

    try {
      await handle(request);
    } catch (e, st) {
      // Not the path: it can hold whatever lets the client in.
      Logger.error('$playerName ${request.method} request failed', e, st);
      try {
        await writeStatus(response, HttpStatus.internalServerError);
      } catch (_) {
        // Headers already went out, or the socket is gone. Nothing to say.
      }
    }
  }

  /// Records that the player made [request], and where from.
  ///
  /// Only for a request that has been let in: it decides where Syncopathy opens
  /// an outbound connection, so a stranger must not be able to aim it.
  @protected
  void noteClient(HttpRequest request) {
    final address = request.connectionInfo?.remoteAddress;
    if (address != null) noteAddress(address);
  }

  /// [noteClient] without the request, because a test cannot make one come from
  /// another machine.
  @visibleForTesting
  void noteAddress(InternetAddress address) {
    if (!_clientActivity.isClosed) _clientActivity.add(null);

    // `::1` and `127.0.0.1` are the same machine, and only the latter is
    // certain to have a player listening on it.
    final dialable = address.isLoopback ? '127.0.0.1' : address.address;
    if (_clientAddress.value != dialable) {
      Logger.info('$playerName: player reachable at $dialable');
      _clientAddress.value = dialable;
    }
  }

  /// Identity of the requesting client.
  ///
  /// All loopback addresses collapse to one key: a client on this machine can
  /// arrive as 127.0.0.1 or ::1 from one request to the next, and treating
  /// those as rivals would lock the user out of their own server.
  @protected
  String clientKey(HttpRequest request) {
    final address = request.connectionInfo?.remoteAddress;
    if (address == null) return 'unknown';
    return address.isLoopback ? 'loopback' : address.address;
  }

  /// `host:port` this server is bound to, for a URL that has nothing better to
  /// go by.
  @protected
  String get boundAuthority {
    final server = _server;
    if (server == null) return 'localhost';
    final address = server.address;
    final host = address.type == InternetAddressType.IPv6
        ? '[${address.address}]'
        : address.address;
    return '$host:${server.port}';
  }

  /// Answers with [library]'s thumbnail for [entry], or `404` without one.
  @protected
  Future<void> serveThumbnail(
    HttpRequest request,
    PublishedLibrary library,
    LibraryEntry? entry,
  ) async {
    final response = request.response;
    LibraryThumbnail? thumbnail;
    if (entry != null) {
      try {
        thumbnail = await library.thumbnail(entry);
      } catch (e) {
        Logger.warning('$playerName: thumbnail lookup failed: $e');
      }
    }
    if (thumbnail == null) {
      await writeStatus(response, HttpStatus.notFound);
      return;
    }
    final type = thumbnail.mimeType.split('/');
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = type.length == 2
        ? ContentType(type[0], type[1])
        : ContentType('image', 'jpeg');
    response.contentLength = thumbnail.bytes.length;
    if (request.method != 'HEAD') response.add(thumbnail.bytes);
    await response.close();
  }

  /// Streams [entry]'s file, honouring byte ranges.
  @protected
  Future<void> serveMedia(HttpRequest request, LibraryEntry entry) =>
      serveFile(request, File(entry.mediaPath), entry.id);

  /// Streams an already resolved video or accompanying file.
  @protected
  Future<void> serveFile(HttpRequest request, File file, String id) async {
    final response = request.response;

    final int length;
    final DateTime modified;
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) {
        throw const FileSystemException('Not a file');
      }
      length = stat.size;
      modified = stat.modified;
    } catch (e) {
      // Indexed but gone, or unreadable. Never echo the path back to the
      // client.
      Logger.warning('$playerName: cannot stat media $id: $e');
      await writeStatus(response, HttpStatus.notFound);
      return;
    }

    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    response.headers.contentType = contentTypeForMedia(file.path);
    // What a client that keeps a copy needs to tell whether the rest of it can
    // still be fetched.
    final lastModified = HttpDate.format(modified);
    response.headers.set(HttpHeaders.lastModifiedHeader, lastModified);

    // A range of a file that has changed since would be spliced onto the wrong
    // one, so then the whole file is the answer.
    final ifRange = request.headers.value(HttpHeaders.ifRangeHeader);
    final resolution = resolveRange(
      ifRange == null || ifRange == lastModified
          ? request.headers.value(HttpHeaders.rangeHeader)
          : null,
      length,
    );

    switch (resolution) {
      case UnsatisfiableRange():
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        // Tells the client the real length so it can retry sensibly.
        response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$length');
        response.contentLength = 0;
        await response.close();

      case FullContent():
        response.statusCode = HttpStatus.ok;
        response.contentLength = length;
        await _pump(request, () => file.openRead(), id);

      case PartialContent(:final range):
        response.statusCode = HttpStatus.partialContent;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes ${range.start}-${range.end}/$length',
        );
        response.contentLength = range.length;
        await _pump(
          request,
          // openRead's end is exclusive; the range's is inclusive.
          () => file.openRead(range.start, range.end + 1),
          id,
        );
    }
  }

  /// Streams [openStream] to the response, honouring HEAD and surviving the
  /// client hanging up.
  ///
  /// The file is never read into memory: `openRead` yields chunks and
  /// `addStream` pauses it whenever the socket buffer fills, so a seek into an
  /// 8K file costs one open and a few chunks rather than a copy of the file.
  Future<void> _pump(
    HttpRequest request,
    Stream<List<int>> Function() openStream,
    String id,
  ) async {
    final response = request.response;
    if (request.method == 'HEAD') {
      await response.close();
      return;
    }
    try {
      await response.addStream(openStream());
      await response.close();
    } catch (e) {
      // Seeking *is* an abort: the player drops the current response and asks
      // for a new offset. Routine, so this is not logged as an error.
      Logger.debug('$playerName: stream for $id ended early: $e');
      try {
        await response.close();
      } catch (_) {
        // Socket already gone.
      }
    }
  }

  /// Answers [request] with `405` and returns false when its method is not in
  /// [allowed], so callers can guard a route with a single `if`.
  @protected
  bool allow(HttpRequest request, Set<String> allowed) {
    if (allowed.contains(request.method)) return true;
    unawaited(() async {
      await drain(request);
      request.response.headers.set(HttpHeaders.allowHeader, allowed.join(', '));
      await writeStatus(request.response, HttpStatus.methodNotAllowed);
    }());
    return false;
  }

  /// Reads a bounded request body, or null when there is none or it is too big.
  @protected
  Future<String?> readBody(HttpRequest request) async {
    final builder = BytesBuilder(copy: false);
    var overLimit = false;
    await for (final chunk in request) {
      // Past the cap the bytes are dropped but still read: abandoning the
      // stream mid-body leaves a keep-alive connection out of step, and the
      // client's next request would be parsed as the tail of this one.
      if (overLimit) continue;
      builder.add(chunk);
      if (builder.length > _maxRequestBodyBytes) {
        overLimit = true;
        builder.clear();
        Logger.warning('$playerName: request body over the size limit');
      }
    }
    if (overLimit || builder.isEmpty) return null;
    try {
      return utf8.decode(builder.takeBytes());
    } catch (_) {
      return null;
    }
  }

  /// Consumes a body we do not need, so the connection can be reused.
  @protected
  Future<void> drain(HttpRequest request) async {
    try {
      await request.drain<void>();
    } catch (_) {
      // Client hung up before finishing its body.
    }
  }

  @protected
  Future<void> writeStatus(HttpResponse response, int status) async {
    response.statusCode = status;
    response.contentLength = 0;
    await response.close();
  }

  @protected
  Future<void> writeJson(HttpRequest request, Object? body) async {
    final response = request.response;
    final bytes = utf8.encode(jsonEncode(body));
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.json;
    response.contentLength = bytes.length;
    if (request.method != 'HEAD') response.add(bytes);
    await response.close();
  }

  static Future<InternetAddress> _resolveBindAddress(String address) async {
    final trimmed = address.trim();
    if (trimmed.isEmpty) return InternetAddress.anyIPv4;
    final literal = InternetAddress.tryParse(trimmed);
    if (literal != null) return literal;
    final resolved = await InternetAddress.lookup(trimmed);
    if (resolved.isEmpty) {
      throw ArgumentError('No address found for "$trimmed"');
    }
    return resolved.first;
  }

  static String _describeBindFailure(Object error, String address, int port) {
    if (error is SocketException) {
      final reason = error.osError?.message ?? error.message;
      return 'Could not listen on $address:$port — $reason';
    }
    return 'Could not listen on $address:$port — $error';
  }
}

/// Content type for a media file, chosen by extension.
///
/// Deliberately narrow: an unknown extension gets `application/octet-stream`
/// rather than a guess, which players handle by sniffing the container.
ContentType contentTypeForMedia(String path) {
  switch (p.extension(path).toLowerCase()) {
    case '.mp4':
    case '.m4v':
      return ContentType('video', 'mp4');
    case '.mkv':
      return ContentType('video', 'x-matroska');
    case '.webm':
      return ContentType('video', 'webm');
    case '.mov':
      return ContentType('video', 'quicktime');
    case '.avi':
      return ContentType('video', 'x-msvideo');
    case '.wmv':
      return ContentType('video', 'x-ms-wmv');
    case '.ts':
      return ContentType('video', 'mp2t');
    case '.flv':
      return ContentType('video', 'x-flv');
    case '.m4a':
      return ContentType('audio', 'mp4');
    case '.mp3':
      return ContentType('audio', 'mpeg');
    case '.srt':
      return ContentType('application', 'x-subrip');
    case '.ssa':
    case '.ass':
      return ContentType('text', 'x-ssa');
    default:
      return ContentType('application', 'octet-stream');
  }
}

/// Addresses this machine can be reached on, for the settings to show.
///
/// Loopback is listed last: it works only when the player runs on this same
/// machine, and a headset needs one of the others.
Future<List<String>> libraryCandidateHosts() async {
  final hosts = <String>[];
  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      type: InternetAddressType.IPv4,
    );
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        hosts.add(address.address);
      }
    }
  } catch (e) {
    Logger.warning('Could not enumerate network interfaces: $e');
  }
  hosts.add('127.0.0.1');
  return hosts;
}
