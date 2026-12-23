import 'package:flutter/foundation.dart' show listEquals;
import 'package:syncopathy/external_player/external_media_path.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/persistence/service/media_service.dart';

/// Turns the identifiers an external player reports back into library entries.
///
/// Three sources name the same media in different ways: an event carries the
/// `id` this server issued, the timestamp channel carries the `resource` URL it
/// is streaming, and an externally opened file carries a local path. They are
/// tried in that order — an exact identifier must never lose to a filename
/// guess, because the wrong script driving a device is worse than no script.
class ExternalMediaResolver {
  /// Exact lookup by the identifier this server issues, which is the media
  /// hash.
  final MediaFile? Function(String hash) _byHash;

  /// Everything indexed, for the filename fallback only.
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

  /// Resolves the `resource` or `path` from a timestamp snapshot.
  ///
  /// A URL this server issued carries the identifier in its path, which is
  /// exact. Anything else is a local path the player opened on its own, and
  /// only its filename can be matched — a last resort, and only when it picks
  /// out exactly one entry.
  MediaFile? byResource(String? resource) {
    if (resource == null || resource.isEmpty) return null;

    final fromUrl = _idFromMediaUrl?.call(resource);
    if (fromUrl != null) {
      final media = _present(_byHash(fromUrl));
      if (media != null) return media;
    }

    return _byFileName(resource);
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
    final reported = externalPathSegments(path);
    for (final media in _allMedia()) {
      // Cheap, and rules out nearly everything before a path is taken apart.
      if (reported.isEmpty || !media.mediaPath.endsWith(reported.last)) {
        continue;
      }
      if (listEquals(reported, externalPathSegments(media.mediaPath)) &&
          !media.fileNotFound) {
        return media;
      }
    }
    return null;
  }

  /// Last-resort match on the filename of a path the player opened itself.
  ///
  /// The folders around the file differ between machines, so the filename is
  /// what has to match. Where several entries share it, the folders decide: the
  /// entry whose path agrees furthest back from the filename is the one.
  ///
  /// Ambiguity resolves to nothing: when the folders do not single one out
  /// either, picking one would drive the device from the wrong script. An entry
  /// whose file is missing still competes, because its path may be the one that
  /// is playing and the present namesake a different video.
  MediaFile? _byFileName(String resource) {
    final reported = _comparable(resource);
    if (reported.isEmpty) return null;

    MediaFile? best;
    var bestDepth = 0;
    var tied = false;
    for (final media in _allMedia()) {
      // Cheap, and rules out nearly everything before a path is taken apart.
      if (!media.mediaPath.toLowerCase().endsWith(reported.last)) continue;
      final depth = _sharedTail(reported, _comparable(media.mediaPath));
      if (depth == 0 || depth < bestDepth) continue;
      tied = depth == bestDepth;
      best = media;
      bestDepth = depth;
    }
    return tied ? null : _present(best);
  }

  /// Lower-cased after splitting: a percent-encoded capital only becomes one
  /// once it is decoded.
  static List<String> _comparable(String path) => [
    for (final segment in externalPathSegments(path)) segment.toLowerCase(),
  ];

  /// How many segments [a] and [b] have in common, counted from the filename.
  static int _sharedTail(List<String> a, List<String> b) {
    var depth = 0;
    while (depth < a.length &&
        depth < b.length &&
        a[a.length - 1 - depth] == b[b.length - 1 - depth]) {
      depth++;
    }
    return depth;
  }

  /// Entries whose file has gone missing resolve to nothing: there is nothing
  /// to play and nothing to drive.
  static MediaFile? _present(MediaFile? media) =>
      media != null && !media.fileNotFound ? media : null;
}
