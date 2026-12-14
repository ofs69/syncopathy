import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/platform/playback_media/playback_media.dart';
import 'package:syncopathy/player/video_player.dart';

export 'package:syncopathy/platform/playback_media/playback_media.dart'
    show buildSimpleModeMediaFile;

class SimpleFile {
  final String name;
  final String path;
  final String? mimeType;
  final Future<String> Function() readAsString;

  const SimpleFile(this.name, this.path, this.mimeType, this.readAsString);

  bool get isScript => p.extension(name).toLowerCase() == '.funscript';

  Future<Funscript> readScript() async {
    final script = Funscript.fromJson(jsonDecode(await readAsString()), path);
    if (script.likelyScriptToken) {
      throw const FormatException('Script token playback is not supported.');
    }
    return script;
  }
}

/// One loader owns the current media resource across both picker and drop.
/// A blob must survive seeks and loops, even if a later selection is rejected.
class SimpleFileLoader {
  final bool Function(SimpleFile) canPlay;
  final void Function(String) release;
  String? _activePath;

  SimpleFileLoader({required this.canPlay, required this.release});

  Future<void> openFiles(PlayerModel model, List<SimpleFile> files) async {
    if (files.isEmpty) return;
    try {
      final scripts = files.where((file) => file.isScript);
      final videos = files.where((file) => !file.isScript);
      if (files.length > 2 || scripts.length > 1 || videos.length > 1) {
        model.cancelSimpleSelection();
        throw const FormatException(
          'Select one media file and one funscript at most.',
        );
      }
      final video = videos.firstOrNull;
      if (video != null && !canPlay(video)) {
        model.cancelSimpleSelection();
        throw FormatException("Can't play ${video.name}");
      }

      await model.replaceSimpleSelection(
        media: video == null
            ? null
            : buildSimpleModeMediaFile(video.name, video.path),
        readScript: scripts.firstOrNull?.readScript,
        openMedia: (media) async {
          final player = getIt.get<VideoPlayer>();
          try {
            await player.openSingleVideo(media);
          } finally {
            // A decoder failure can close both the bad source and the old
            // video. Retain only the URL the player is still using.
            final previous = _activePath;
            _activePath = player.currentMedia.value?.mediaPath;
            if (previous != null && previous != _activePath) release(previous);
          }
        },
      );
    } on FormatException catch (e) {
      AlertManager.showError(e.message);
    } catch (e) {
      AlertManager.showError(e.toString());
    } finally {
      for (final file in files) {
        if (file.path != _activePath) release(file.path);
      }
    }
  }
}
