import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:syncopathy/external_player/library/published_library.dart';

/// Number XBVR would know the entry [id] by, or a tag its name.
///
/// XBVR numbers everything, where the library goes by content hash, so the
/// number is made from that: the same after a restart and even after the
/// database was rebuilt, which is what keeps VideoFrameVR's own copy of the
/// list pointing at the right videos. 52 bits, because that is as large as a
/// number in JSON is certain to survive.
int xbvrNumber(String id) => int.parse(_digest(id).substring(0, 13), radix: 16);

String _digest(String text) => sha256.convert(utf8.encode(text)).toString();

/// Builds the JSON bodies of XBVR's API, as far as VideoFrameVR reads them.
///
/// XBVR is a media server VideoFrameVR can browse and stream from, so answering
/// like one is what gets this library into the headset. Pure map construction,
/// so the shape of every response can be asserted without binding a socket.
abstract final class XbvrApi {
  /// What the server says it is. VideoFrameVR accepts nothing without exactly
  /// this title, and shows the version next to "XBVR".
  static const Map<String, Object?> description = {
    'info': {'title': 'XBVR API', 'version': 'Syncopathy'},
  };

  /// The folders the library is made up of, which VideoFrameVR browses by.
  static Map<String, Object?> storage(List<String> folders) => {
    'volumes': [
      for (final (index, folder) in folders.indexed)
        {'id': index + 1, 'type': 'local', 'path': folder},
    ],
  };

  /// One page of the library, out of [total] entries.
  static Map<String, Object?> page(
    Iterable<Map<String, Object?>> scenes, {
    required int total,
  }) => {'results': total, 'scenes': scenes.toList()};

  /// What XBVR answers when asked for a scene it does not have.
  static const Map<String, Object?> noScene = {'id': 0};

  /// One entry.
  ///
  /// Scripts are left out on purpose: VideoFrameVR would play one on a device
  /// itself, while Syncopathy is driving it.
  static Map<String, Object?> scene(
    LibraryEntry entry, {
    int? fileSize,
    Map<int, String> subtitles = const {},
  }) {
    final id = xbvrNumber(entry.id);
    return {
      'id': id,
      'title': entry.title,
      // Not a claim that it is flat. VideoFrameVR goes by the shape of the
      // picture and the file's name, and only takes a server's word for VR when
      // neither gives it away — which this library knows no better either.
      'scene_type': '2D',
      'added_date': ?entry.addedOn?.toUtc().toIso8601String(),
      'star_rating': entry.rating ?? 0,
      'is_watched': entry.playCount > 0,
      'tags': [
        for (final tag in _tags(entry)) {'id': xbvrNumber(tag), 'name': tag},
      ],
      'cover_url': _coverUrl(id, entry.thumbnailVersion),
      'file': [
        {
          'id': id,
          'type': 'video',
          // The real path, because this is what it reports back while playing.
          'path': p.dirname(entry.mediaPath),
          'filename': p.basename(entry.mediaPath),
          'size': ?fileSize,
          'duration': ?entry.durationSeconds,
          'video_width': ?entry.width,
          'video_height': ?entry.height,
          // Identifies the content, and a video without one is never listed.
          // Only ever compared with itself, so it need not be the real thing,
          // which would take reading every file.
          'oshash': _digest(entry.id).substring(0, 16),
        },
        for (final track in subtitles.entries)
          {'id': track.key, 'type': 'subtitles', 'filename': track.value},
      ],
    };
  }

  /// Where an entry's picture is, as an address on the web.
  ///
  /// XBVR keeps the addresses of the sites it found its pictures on and fetches
  /// them for the player, which therefore accepts only an address that looks
  /// like one, and asks this server for it. The version makes a picture that
  /// has changed a new one.
  static String _coverUrl(int id, String version) =>
      'http://syncopathy/$id/${_digest(version).substring(0, 12)}';

  /// The number in the address of a picture, given the path it was asked for.
  static int? idOfCover(List<String> segments) =>
      segments.length < 2 ? null : int.tryParse(segments[segments.length - 2]);

  /// The entry's labels, as names that stand on their own.
  ///
  /// The library groups them as `Group:Value`, which XBVR has no notion of.
  /// What VideoFrameVR filters by itself is left out: resolution, rating and
  /// whether it was watched.
  static Iterable<String> _tags(LibraryEntry entry) sync* {
    for (final tag in entry.tags) {
      final split = tag.indexOf(':');
      if (split < 0) {
        yield tag;
        continue;
      }
      final group = tag.substring(0, split);
      final value = tag.substring(split + 1);
      switch (group) {
        case 'Resolution' || 'Rating' || 'Watched':
          break;
        case 'Category':
          yield value;
        case 'Interactive':
          if (value == 'Yes') yield group;
        default:
          yield '$group: $value';
      }
    }
  }
}
