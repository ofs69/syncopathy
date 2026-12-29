import 'package:flutter/foundation.dart' show listEquals;
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/persistence/service/media_service.dart';

/// A drive letter or a UNC prefix, or backslashes with no slash to contradict
/// them.
final RegExp _windowsPath = RegExp(r'^(?:[A-Za-z]:[\\/]|\\\\|[^/]*\\[^/]*$)');

/// Turns what an external player says it is playing back into library entries.
///
/// Players name a video they stream from this library in different ways: by the
/// identifier it was listed under, by the URL it is streamed from, or by the
/// path it was listed with. Each is exact. A video the player opened on its own
/// is never looked for by its name, because the wrong script driving a device
/// is worse than no script.
class ExternalMediaResolver {
  /// Exact lookup by the identifier this server issues, which is the media
  /// hash.
  final MediaFile? Function(String hash) _byHash;

  /// Everything indexed, for a player that names a video by its path.
  final List<MediaFile> Function() _allMedia;

  /// Extracts the identifier from a media URL Syncopathy itself handed out, or
  /// null when the resource is not one.
  ///
  /// Supplied by whichever server issues such URLs, because their shape is that
  /// server's business.
  final String? Function(String resource)? _idFromMediaUrl;

  ExternalMediaResolver({
    required MediaFile? Function(String hash) byHash,
    required List<MediaFile> Function() allMedia,
    String? Function(String resource)? idFromMediaUrl,
  }) : _byHash = byHash,
       _allMedia = allMedia,
       _idFromMediaUrl = idFromMediaUrl;

  /// The resolver the application runs with.
  ///
  /// Takes the two lookups rather than the service itself so the rules can be
  /// tested against a handful of entries instead of a database.
  factory ExternalMediaResolver.fromService(
    MediaService service, {
    String? Function(String resource)? idFromMediaUrl,
  }) => ExternalMediaResolver(
    byHash: service.getByHash,
    allMedia: () => service.allMediaFiles.value,
    idFromMediaUrl: idFromMediaUrl,
  );

  /// Resolves the `id` from a playback event.
  ///
  /// HereSphere does not echo back the identifier from the URL path — it sends
  /// the whole video-data URL it fetched the entry from. So `id` arrives as
  /// either a bare hash or something like
  /// `http://host:port/hs/<token>/video/<hash>`, and only the last segment of
  /// it is ours. Every reference implementation splits on `/` and keeps the
  /// tail for exactly this reason.
  MediaFile? byId(String? id) {
    if (id == null || id.isEmpty) return null;

    final direct = _present(_byHash(id));
    if (direct != null) return direct;

    final tail = _lastSegment(id);
    if (tail == null || tail == id) return null;
    return _present(_byHash(tail));
  }

  /// The last non-empty path segment of [value], percent-decoded.
  ///
  /// Parsed as a URI when it is one, so a query string or a trailing slash does
  /// not end up inside the identifier; a plain string falls back to splitting
  /// on separators.
  static String? _lastSegment(String value) {
    final uri = Uri.tryParse(value);
    final segments = uri?.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments != null && segments.isNotEmpty) return segments.last;

    final parts = value
        .split(RegExp(r'[/\\]'))
        .where((part) => part.isNotEmpty)
        .toList();
    return parts.isEmpty ? null : parts.last;
  }

  /// Resolves the URL a video is streamed from, as a timestamp snapshot names
  /// it.
  ///
  /// Only a URL this server issued names an entry. Anything else is a file or
  /// an address the player opened on its own, which is nothing of ours.
  MediaFile? byMediaUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    final id = _idFromMediaUrl?.call(url);
    return id == null ? null : _present(_byHash(id));
  }

  /// Resolves the full path of a file this library published.
  ///
  /// For a player that is told where every file is and names the one it plays
  /// the same way. All of it has to match, so a file the player opened on its
  /// own is never taken for one of ours because it happens to share a name.
  MediaFile? byPath(String? path) {
    if (path == null || path.isEmpty) return null;
    // By segments, because the player puts folder and file name back together
    // with a separator of its choosing.
    final reported = _segments(path);
    for (final media in _allMedia()) {
      // Cheap, and rules out nearly everything before a path is taken apart.
      if (reported.isEmpty || !media.mediaPath.endsWith(reported.last)) {
        continue;
      }
      if (listEquals(reported, _segments(media.mediaPath)) &&
          !media.fileNotFound) {
        return media;
      }
    }
    return null;
  }

  /// Splits a path into folders and a file name.
  ///
  /// The player usually runs on another machine and hands back a path from this
  /// one, so the path itself says whose rules it follows.
  static List<String> _segments(String path) => [
    for (final segment in path.split(
      // A backslash is an ordinary character in a POSIX file name, so it only
      // separates folders in a path that is recognisably a Windows one.
      _windowsPath.hasMatch(path) ? RegExp(r'[\\/]') : '/',
    ))
      if (segment.isNotEmpty) segment,
  ];

  /// Entries whose file has gone missing resolve to nothing: there is nothing
  /// to play and nothing to drive.
  static MediaFile? _present(MediaFile? media) =>
      media != null && !media.fileNotFound ? media : null;
}
