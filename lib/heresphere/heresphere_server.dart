import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/library/library_server.dart';
import 'package:syncopathy/external_player/library/published_library.dart';
import 'package:syncopathy/heresphere/heresphere_api.dart';
import 'package:syncopathy/heresphere/heresphere_auth.dart';
import 'package:syncopathy/heresphere/heresphere_event.dart';
import 'package:syncopathy/heresphere/heresphere_mode.dart';
import 'package:syncopathy/logging.dart';

/// Path segment every route sits under, ahead of the token.
const String hereSpherePathPrefix = 'hs';

/// How long the driving client keeps its claim after it was last heard from.
///
/// HereSphere goes quiet between transitions — a paused video reports nothing —
/// so the window has to outlast a pause. It only matters when a second player
/// starts posting events, which in normal use never happens.
const Duration _clientClaimTimeout = Duration(minutes: 10);

/// Tracks which client drives the clock.
///
/// One driver at a time, by design: two players reporting playback would leave
/// Syncopathy unable to say which of them the device should follow. The holder
/// keeps its claim for [timeout] past its last event, which has to outlast the
/// quiet stretch between a pause and the next transition.
///
/// Scoped to the events that carry playback, and to nothing else. Reading the
/// library confuses no clock, so a phone browsing while a headset plays is not
/// a rival — it was only ever treated as one because this check sat in front of
/// every route rather than in front of the one that matters.
///
/// The holder is identified by two things, either of which is enough, because
/// a headset that goes away and comes back rarely comes back identically: see
/// [isHolder]. Everything it does renews the claim, not only the events: see
/// [touch].
class ClientClaim {
  final Duration timeout;

  String? _holder;
  String? _token;
  DateTime _lastSeen = DateTime.fromMillisecondsSinceEpoch(0);

  ClientClaim({this.timeout = _clientClaimTimeout});

  String? get holder => _holder;

  /// Whether the holder is the client at [key], or the one holding [token].
  ///
  /// Either identifies it, because either can change on its own while the
  /// other stays put. A headset that wakes on a new DHCP lease keeps the
  /// session token it was issued; one that reopens the library keeps its
  /// address while its token is replaced. Requiring both would lock a headset
  /// out of its own playback for the length of [timeout] every time it came
  /// back differently from how it left — which is the one failure this
  /// mechanism can least afford, since the thing it guards against (a second
  /// player posting events) does not happen in normal use at all.
  bool isHolder(String key, String? token) =>
      _holder == key || (token != null && _token != null && _token == token);

  /// Whether [key] may proceed, renewing the claim when it may.
  ///
  /// The current holder always may. Anyone else may only once the holder has
  /// been quiet for longer than [timeout].
  bool claim(String key, DateTime now, {String? token}) {
    if (_holder != null &&
        !isHolder(key, token) &&
        now.difference(_lastSeen) <= timeout) {
      return false;
    }
    _holder = key;
    if (token != null) _token = token;
    _lastSeen = now;
    return true;
  }

  /// Renews the holder's claim without granting one.
  ///
  /// Every authenticated request counts, not only the events. A headset
  /// streaming video is plainly still there, and used to be able to go quiet
  /// enough to lose its claim anyway, because only the events said so and a
  /// paused video sends none. Also migrates the claim onto whichever half of
  /// the identity has changed, so the next event from the same headset is
  /// recognised however it came back.
  void touch(String key, DateTime now, {String? token}) {
    if (_holder == null || !isHolder(key, token)) return;
    _holder = key;
    if (token != null) _token = token;
    _lastSeen = now;
  }

  void release() {
    _holder = null;
    _token = null;
    _lastSeen = DateTime.fromMillisecondsSinceEpoch(0);
  }
}

/// Serves the HereSphere JSON API and media byte ranges for one client.
///
/// Off unless explicitly started, and it resolves nothing but identifiers this
/// application issued — a path from the client is never honoured, so the
/// exposure is exactly the indexed library and nothing else on disk.
class HereSphereServer extends LibraryServer {
  final PublishedLibrary _library;

  /// Issues and checks the tokens that stand in for credentials on the routes
  /// a video player fetches with a plain GET.
  final SessionTokenStore sessions;

  /// Refuses an address that has guessed wrong too often.
  final LoginThrottle throttle;

  /// The login the client must present. Null while no password is set, which
  /// closes the server rather than opening it.
  HereSphereAuth? _auth;

  final Signal<String?> _connectedClient = signal(null);

  /// Address of the client last heard from, for the status panel.
  ///
  /// Any authenticated request counts, not only one from whoever is driving:
  /// the panel is answering "has anything reached me", and a headset browsing
  /// the library has plainly reached us.
  ReadonlySignal<String?> get connectedClient => _connectedClient;

  final StreamController<HereSphereEvent> _events =
      StreamController<HereSphereEvent>.broadcast();

  /// Playback events posted by the player.
  ///
  /// Nothing consumes these yet; the session that turns them into a clock
  /// arrives with phase 3. Publishing them now keeps the endpoint honest and
  /// gives the protocol spike something to observe.
  Stream<HereSphereEvent> get events => _events.stream;

  final ClientClaim _claim;

  final Signal<int> _activeSessions = signal(0);

  /// How many devices are signed in, for the status panel.
  ReadonlySignal<int> get activeSessions => _activeSessions;

  /// Who drives the device, which decides whether script URLs are published.
  ///
  /// Held as a signal rather than passed at start: the user can change their
  /// mind while a headset is connected, and the next metadata request should
  /// reflect it without a restart.
  final Signal<HereSphereDeviceOwner> deviceOwner = signal(
    HereSphereDeviceOwner.syncopathy,
  );

  HereSphereServer(
    this._library, {
    SessionTokenStore? sessions,
    LoginThrottle? throttle,
    ClientClaim? claim,
  }) : sessions = sessions ?? SessionTokenStore(),
       throttle = throttle ?? LoginThrottle(),
       // Injectable so a test can stand a rival player up. Two clients cannot
       // be told apart over loopback — they share one address key — so this is
       // the only way to exercise the rule at all.
       _claim = claim ?? ClientClaim(),
       super('HereSphere');

  /// Binds [address]:[port], requiring [auth] of every client.
  ///
  /// Restarts if already running, so a settings change is a single call.
  ///
  /// A null [auth] is a server nobody can log in to. That is deliberate: the
  /// alternative to "no password set" is an open server, and this feature
  /// publishes a media library over a network.
  Future<void> start({
    required String address,
    required int port,
    required HereSphereAuth? auth,
  }) => listen(address: address, port: port, prepare: () => setAuth(auth));

  /// Replaces the accepted login without restarting.
  ///
  /// Changing the password signs every device out: a session token was issued
  /// against the old credentials, and letting it outlive them would make
  /// changing the password mean nothing until a restart.
  void setAuth(HereSphereAuth? auth) {
    final changed = _auth?.differsFrom(auth) ?? (auth != null);
    _auth = auth;
    if (changed) revokeSessions();
  }

  /// Signs every device out. They log in again with the current credentials.
  void revokeSessions() {
    sessions.revokeAll();
    throttle.clear();
    _activeSessions.value = 0;
  }

  @override
  Future<void> stop() {
    _auth = null;
    revokeSessions();
    _claim.release();
    _connectedClient.value = null;
    return super.stop();
  }

  @override
  Future<void> dispose() async {
    await super.dispose();
    await _events.close();
  }

  @override
  Future<void> handle(HttpRequest request) async {
    final segments = request.uri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();

    // The one route that answers without a token, because it is where a
    // client that has none goes to log in. It reveals nothing until it does:
    // an unauthenticated request gets `access: 0` and an empty library.
    if (segments.isEmpty ||
        (segments.length == 1 && segments[0] == 'heresphere')) {
      await _handleIndex(request);
      return;
    }

    // Bulk metadata, which HereSphere asks for by appending `/scan` to the
    // library URL it was given. It therefore arrives without a session token
    // and has to log in the same way the index does. Both spellings are
    // accepted because either could be the URL that was typed.
    if ((segments.length == 1 && segments[0] == 'scan') ||
        (segments.length == 2 &&
            segments[0] == 'heresphere' &&
            segments[1] == 'scan')) {
      await _handleScan(request);
      return;
    }

    // Everything else lives under /hs/<session token>/. An expired or
    // invented token is a 404 rather than a 403, so probing cannot even
    // confirm the prefix exists.
    if (segments.length < 2 ||
        segments[0] != hereSpherePathPrefix ||
        !sessions.validate(segments[1], DateTime.now())) {
      await drain(request);
      await _unauthorised(request);
      return;
    }

    // The token has just been checked, so this request is as authenticated
    // as a login is. Kept current from here rather than only from the login,
    // because a headset that changes address mid-session should be followed.
    _noteClientAddress(request, segments[1]);
    await _route(request, segments[1], segments.sublist(2));
  }

  /// The library index, which doubles as the login endpoint.
  ///
  /// HereSphere posts `username` and `password` here. On the first request it
  /// has none to send, gets `access: 0`, prompts the user, and tries again —
  /// which is the whole handshake. A successful login mints the session token
  /// every URL in the response is then built from.
  Future<void> _handleIndex(HttpRequest request) async {
    if (!allow(request, const {'GET', 'POST', 'HEAD'})) return;
    final body = await readBody(request);
    final credentials = HereSphereCredentials.fromBody(body);

    final result = await _authenticate(request, credentials);
    if (result != HereSphereAuthResult.granted) {
      // Deliberately identical in shape to a granted response apart from
      // `access`, because that is what HereSphere reads to decide whether to
      // prompt.
      await _writeJson(request, {
        'access': result == HereSphereAuthResult.loginFailed
            ? hereSphereAccessDenied
            : hereSphereAccessLoginRequired,
        'library': const [],
      });
      return;
    }

    final token = sessions.issue(DateTime.now());
    _activeSessions.value = sessions.activeCount;
    await _writeJson(
      request,
      HereSphereApi(_baseUrlFor(request, token)).index(_library.sections()),
    );
  }

  /// The whole library's metadata in one response.
  ///
  /// Authenticated exactly like the index, because it is reached the same way —
  /// a URL a person typed, with credentials in the body and no session token to
  /// go on. An unauthenticated request gets `access: 0` and no data, which
  /// sends the player back to log in; if it does not, the library still works
  /// entry by entry, only more slowly.
  Future<void> _handleScan(HttpRequest request) async {
    if (!allow(request, const {'GET', 'POST', 'HEAD'})) return;
    final body = await readBody(request);
    final credentials = HereSphereCredentials.fromBody(body);

    final result = await _authenticate(request, credentials);
    if (result != HereSphereAuthResult.granted) {
      await _writeJson(request, {
        'access': result == HereSphereAuthResult.loginFailed
            ? hereSphereAccessDenied
            : hereSphereAccessLoginRequired,
        'scanData': const [],
      });
      return;
    }

    final token = sessions.issue(DateTime.now());
    _activeSessions.value = sessions.activeCount;
    final entries = _library.allEntries();
    Logger.info('HereSphere: published ${entries.length} entries to /scan');
    await _writeJson(
      request,
      HereSphereApi(_baseUrlFor(request, token)).scan(entries),
    );
  }

  /// Checks a login, applying the lockout.
  Future<HereSphereAuthResult> _authenticate(
    HttpRequest request,
    HereSphereCredentials? credentials,
  ) async {
    final auth = _auth;
    if (auth == null) {
      // No password configured. Nobody gets in — an open server is not the
      // safe reading of "not set up yet".
      Logger.warning(
        'HereSphere: a client tried to log in with no password set',
      );
      return HereSphereAuthResult.loginRequired;
    }

    final client = clientKey(request);
    final now = DateTime.now();
    if (throttle.isLockedOut(client, now)) {
      Logger.warning(
        'HereSphere: $client is locked out after repeated failures',
      );
      return HereSphereAuthResult.loginFailed;
    }

    // No credentials at all, or the blank pair the player sends before it has
    // prompted. Neither is a wrong guess, so neither counts against the limit.
    if (credentials == null || credentials.isBlank) {
      return HereSphereAuthResult.loginRequired;
    }

    final matches = await auth.matches(credentials);
    if (!matches) {
      throttle.recordFailure(client, now);
      Logger.warning('HereSphere: failed login from $client');
      return HereSphereAuthResult.loginFailed;
    }

    throttle.recordSuccess(client);
    _noteClientAddress(request, null);
    Logger.info('HereSphere: $client signed in');
    return HereSphereAuthResult.granted;
  }

  /// Answers a request whose session token is missing, invented or expired.
  ///
  /// The JSON routes get `access: 0`, which sends HereSphere back to log in
  /// again; the byte routes get a 404, since a video decoder has nothing to do
  /// with an access field.
  Future<void> _unauthorised(HttpRequest request) async {
    final segments = request.uri.pathSegments;
    final wantsJson = segments.contains('video') || segments.contains('scan');
    if (wantsJson) {
      await _writeJson(request, {
        'access': hereSphereAccessLoginRequired,
        'library': const [],
      });
      return;
    }
    await writeStatus(request.response, HttpStatus.notFound);
  }

  Future<void> _route(
    HttpRequest request,
    String token,
    List<String> path,
  ) async {
    final response = request.response;

    if (path.length == 2 && path[0] == 'video') {
      if (!allow(request, const {'GET', 'POST', 'HEAD'})) return;
      await drain(request);
      final entry = _library.entryById(path[1]);
      if (entry == null) {
        await writeStatus(response, HttpStatus.notFound);
        return;
      }
      final size = await _fileSize(entry.mediaPath);
      await _writeJson(
        request,
        _api(request, token).videoData(
          entry,
          fileSizeBytes: size,
          scripts: _publishableScripts(entry),
        ),
      );
      return;
    }

    if (path.length == 2 && path[0] == 'thumb') {
      if (!allow(request, const {'GET', 'HEAD'})) return;
      await drain(request);
      await serveThumbnail(request, _library, _library.entryById(path[1]));
      return;
    }

    if (path.length == 2 && path[0] == 'media') {
      if (!allow(request, const {'GET', 'HEAD'})) return;
      await drain(request);
      final entry = _library.entryById(path[1]);
      if (entry == null) {
        await writeStatus(response, HttpStatus.notFound);
        return;
      }
      await serveMedia(request, entry);
      return;
    }

    if (path.length == 3 && path[0] == 'script') {
      if (!allow(request, const {'GET', 'HEAD'})) return;
      await drain(request);
      await _serveScript(request, path[1], path[2]);
      return;
    }

    if (path.length == 1 && path[0] == 'event') {
      if (!allow(request, const {'POST'})) return;
      // The one route that moves the clock, so the one route a second player
      // may not reach. Refused rather than ignored: a player whose events are
      // silently dropped looks to its user like a device that stopped working.
      if (!_claimClient(request, token)) {
        await drain(request);
        Logger.warning(
          'HereSphere: refused playback events from ${clientKey(request)}; '
          '${_claim.holder} is driving',
        );
        await writeStatus(request.response, HttpStatus.forbidden);
        return;
      }
      await _handleEvent(request);
      return;
    }

    await drain(request);
    await writeStatus(response, HttpStatus.notFound);
  }

  /// Scripts this entry may hand out, which is none unless the user put
  /// HereSphere in charge of the device.
  List<LibraryScript> _publishableScripts(LibraryEntry entry) {
    if (!deviceOwner.value.publishesScripts) return const [];
    return _library.scripts(entry);
  }

  Future<void> _serveScript(
    HttpRequest request,
    String id,
    String rawIndex,
  ) async {
    final response = request.response;
    final entry = _library.entryById(id);
    final index = int.tryParse(rawIndex);
    if (entry == null || index == null) {
      await writeStatus(response, HttpStatus.notFound);
      return;
    }

    // Checked here as well as when building the metadata: a client that kept a
    // script URL from an earlier session must not keep working after the user
    // has taken the device back.
    final published = _publishableScripts(entry);
    if (!published.any((script) => script.index == index)) {
      await writeStatus(response, HttpStatus.notFound);
      return;
    }

    Uint8List? bytes;
    try {
      bytes = await _library.scriptBytes(entry, index);
    } catch (e) {
      Logger.warning('HereSphere: could not read script $index of $id: $e');
    }
    if (bytes == null) {
      await writeStatus(response, HttpStatus.notFound);
      return;
    }

    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.json;
    response.contentLength = bytes.length;
    if (request.method != 'HEAD') response.add(bytes);
    await response.close();
  }

  Future<void> _handleEvent(HttpRequest request) async {
    final body = await readBody(request);
    if (body != null) {
      try {
        final event = HereSphereEvent.fromJson(jsonDecode(body));
        if (event != null) {
          Logger.debug('HereSphere event: $event');
          if (_events.hasListener) _events.add(event);
        } else {
          // Name the fields, never their values: the payload carries the
          // session token inside `id`. Which keys arrived is what tells a
          // future reader whether the player changed shape on us.
          final decoded = jsonDecode(body);
          final keys = decoded is Map
              ? decoded.keys.join(', ')
              : '<not an object>';
          Logger.warning(
            'HereSphere: unrecognised event payload; fields: $keys',
          );
        }
      } catch (e) {
        // A malformed body is the client's problem, not a server fault; the
        // event channel is best-effort and the timestamp channel corrects it.
        Logger.warning('HereSphere: malformed event payload: $e');
      }
    }
    // Always 200: HereSphere has nothing useful to do with a rejection, and an
    // endpoint that looks broken could make it stop sending events at all.
    await writeStatus(request.response, HttpStatus.ok);
  }

  HereSphereApi _api(HttpRequest request, String token) =>
      HereSphereApi(_baseUrlFor(request, token));

  /// Builds the prefix for every URL handed back to the client.
  ///
  /// Derived from the request's own Host header so whichever address the client
  /// reached us on keeps working — a LAN address from a headset, loopback from
  /// this machine — instead of advertising one guessed interface. The header is
  /// client-controlled, but it is only ever reflected back to that same client,
  /// and it is validated before use.
  String _baseUrlFor(HttpRequest request, String token) {
    final host = _sanitizeHost(request.headers.value(HttpHeaders.hostHeader));
    return 'http://$host/$hereSpherePathPrefix/$token';
  }

  String _sanitizeHost(String? header) {
    final fallback = boundAuthority;
    if (header == null) return fallback;
    final host = header.trim();
    if (host.isEmpty || host.length > 255) return fallback;
    // host[:port], where host is a name, an IPv4 address, or a bracketed IPv6
    // one. Anything else — spaces, slashes, credentials — falls back.
    final valid = RegExp(
      r'^(\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9._-]+)(:\d{1,5})?$',
    ).hasMatch(host);
    return valid ? host : fallback;
  }

  bool _claimClient(HttpRequest request, String token) {
    final key = clientKey(request);
    final previous = _claim.holder;
    if (!_claim.claim(key, DateTime.now(), token: token)) return false;
    if (previous != key) Logger.info('HereSphere: playback claimed by $key');
    // Re-read after the claim, never before: the request that hands the clock
    // to a new driver is also the first evidence of where that driver lives,
    // which is what lets a headset back on a new lease move the channel with
    // it rather than leaving it dialling the address it used yesterday.
    _noteClientAddress(request, token);
    return true;
  }

  /// Gives up the driving claim without forgetting where the player lives.
  ///
  /// Called once a player has been unreachable long enough to be treated as
  /// gone. The two halves are deliberately separated: the address is kept,
  /// because it costs one connection attempt every few seconds and is what
  /// brings the channel straight back if the headset wakes on the same lease,
  /// while the claim is exactly what would lock that headset out if it woke on
  /// a different one.
  void releaseDriver() {
    final holder = _claim.holder;
    if (holder == null) return;
    Logger.info('HereSphere: $holder is no longer driving');
    _claim.release();
  }

  /// Records where the player can be reached, for the timestamp channel.
  ///
  /// Once a player is driving, only that player may move the address.
  void _noteClientAddress(HttpRequest request, String? token) {
    final key = clientKey(request);
    _connectedClient.value = key;

    // Whoever drives the clock is the player worth dialling; a phone browsing
    // the library is not, and now that browsing no longer needs the claim it
    // could otherwise aim the channel at itself. Before anyone is driving, the
    // client doing the asking is the only candidate there is — which is what
    // brings the channel up while a headset is still browsing, rather than a
    // beat late at the first video it opens.
    if (_claim.holder != null && !_claim.isHolder(key, token)) return;

    // Renewed from any request, not only the events: a player streaming video
    // has not gone quiet, whatever its event traffic says.
    _claim.touch(key, DateTime.now(), token: token);
    noteClient(request);
  }

  /// Answers with [body], marked as coming from a compatible server.
  Future<void> _writeJson(HttpRequest request, Map<String, dynamic> body) {
    request.response.headers.set(
      hereSphereJsonVersionHeader,
      hereSphereJsonVersion,
    );
    return writeJson(request, body);
  }

  static Future<int?> _fileSize(String path) async {
    try {
      return await File(path).length();
    } catch (_) {
      return null;
    }
  }
}

/// Extracts the media identifier from a URL [HereSphereServer] handed out, or
/// null when [resource] is not one.
///
/// Matches on the shape `/hs/<token>/media/<id>` rather than on the token
/// itself: the token may have been regenerated since the player fetched the
/// URL, and the identifier is still the one we issued.
String? hereSphereIdFromMediaUrl(String resource) {
  final uri = Uri.tryParse(resource);
  if (uri == null) return null;
  final segments = uri.pathSegments;
  for (var i = 0; i + 1 < segments.length; i++) {
    if (segments[i] == 'media' &&
        i >= 2 &&
        segments[i - 2] == hereSpherePathPrefix) {
      final id = segments[i + 1];
      return id.isEmpty ? null : id;
    }
  }
  return null;
}
