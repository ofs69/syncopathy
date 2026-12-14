/// A browser File is played directly from a blob URL. Its script is loaded
/// independently by Simple Mode and never looked up in a library.
class MediaFile {
  final String name;
  final String mediaPath;
  const MediaFile(this.name, this.mediaPath);

  List<({String path, String fileName})> get funscripts => const [];
  int get mainScriptIndex => 0;
  void incrementPlayCount() => throw UnsupportedError('No browser library');
}

MediaFile buildSimpleModeMediaFile(String name, String path) =>
    MediaFile(name, path);
