import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:syncopathy/external_player/library/published_library.dart';
import 'package:syncopathy/videoframevr/xbvr_api.dart';

/// Video ids occupy the low 52 bits. Keep subtitle ids separate and still
/// exactly representable in JSON.
const int firstSubtitleId = 1 << 52;

final _subtitleSuffix = RegExp(
  r'^(?:\.[a-z]{2,3}(?:-[a-z]{2})?)?(?:\.(?:forced|sdh|cc|default))?'
  r'\.(?:srt|ssa|ass)$',
  caseSensitive: false,
);

/// Subtitles for scenes the player has asked about. Only a numeric id ever
/// comes back from the network. The file name always comes from disk.
class XbvrSubtitles {
  final PublishedLibrary _library;
  final _tracks = <int, ({String id, String videoPath, File file})>{};

  XbvrSubtitles(this._library);

  void clear() => _tracks.clear();

  /// VideoFrameVR fetches the individual scene for its captions, so browsing
  /// the catalogue need never touch the media drives.
  Future<Map<int, String>> forScene(LibraryEntry entry) async {
    final stem = p.basenameWithoutExtension(entry.mediaPath);
    final prefix = RegExp(
      '^${RegExp.escape(stem)}',
      caseSensitive: !Platform.isWindows,
    );
    final files = <File>[];
    try {
      final folder = File(entry.mediaPath).parent;
      await for (final file in folder.list(followLinks: false)) {
        if (file is! File) continue;
        final name = p.basename(file.path);
        if (prefix.hasMatch(name) &&
            _subtitleSuffix.hasMatch(name.substring(stem.length))) {
          files.add(file);
        }
      }
    } on FileSystemException {
      // Reading the video may be allowed even when listing its folder isn't.
      return const {};
    }

    files.sort((a, b) => a.path.compareTo(b.path));
    final names = <int, String>{};
    for (final file in files) {
      final name = p.basename(file.path);
      final number = firstSubtitleId + xbvrNumber('${entry.id}\x00$name');
      _tracks[number] = (id: entry.id, videoPath: entry.mediaPath, file: file);
      names[number] = name;
    }
    return names;
  }

  Future<File?> resolve(int number) async {
    final track = _tracks[number];
    if (track == null) return null;
    // The video could have moved or left the library, or the subtitle could
    // have been replaced with a link since the scene was requested.
    final type = await FileSystemEntity.type(
      track.file.path,
      followLinks: false,
    );
    if (type != FileSystemEntityType.file ||
        _library.entryById(track.id)?.mediaPath != track.videoPath) {
      _tracks.remove(number);
      return null;
    }
    return track.file;
  }
}
