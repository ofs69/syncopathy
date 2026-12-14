import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';

export 'package:syncopathy/persistence/entities/media_file.dart' show MediaFile;

extension LibraryPlayback on MediaFile {
  int get mainScriptIndex {
    final mainId = mainFunscript.targetId;
    final index = funscripts.indexWhere((fs) => fs.id == mainId);
    return index == -1 ? 0 : index;
  }

  void incrementPlayCount() => oBox.mediaRepository.incrementPlayCount(this);
}

/// Builds the placeholder [MediaFile] used for simple-mode direct playback:
/// no library entry, so the hash is empty and the file is treated as external.
MediaFile buildSimpleModeMediaFile(String name, String path) {
  return MediaFile(
    name: name,
    mediaPath: path,
    playCount: 0,
    rating: MediaRating.noRating,
    type: MediaType.unknown,
    fileHash: '',
    fileNotFound: true,
  );
}
