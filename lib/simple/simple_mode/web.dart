import 'dart:async';
import 'dart:js_interop';

import 'package:path/path.dart' as p;
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/simple/simple_mode/simple_file_loader.dart';
import 'package:web/web.dart' as web;

class SimpleMode {
  static Future<void> toggleFullscreen() async {
    final element = web.document.documentElement;

    if (element != null) {
      // Check if we are already in fullscreen
      if (web.document.fullscreenElement == null) {
        // Request Fullscreen
        element.requestFullscreen();
      } else {
        // Exit Fullscreen
        web.document.exitFullscreen();
      }
    }
  }

  static Future<void> enterFullscreen() async {
    final element = web.document.documentElement;

    if (element != null) {
      // Check if we are already in fullscreen
      if (web.document.fullscreenElement == null) {
        // Request Fullscreen
        element.requestFullscreen();
      }
    }
  }

  static Future<void> exitFullscreen() async {
    final element = web.document.documentElement;

    if (element != null) {
      // Check if we are already in fullscreen
      if (web.document.fullscreenElement != null) {
        // Exit Fullscreen
        web.document.exitFullscreen();
      }
    }
  }

  static final loader = SimpleFileLoader(
    canPlay: (file) {
      final mime = file.mimeType;
      // Some platforms supply no MIME type for local files.
      return mime == null || mime.isEmpty || _canPlayVideo(mime);
    },
    release: (path) {
      if (path.startsWith('blob:')) web.URL.revokeObjectURL(path);
    },
  );

  static Future<void> pickAndLoadFiles(PlayerModel playerModel) async {
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = 'audio/*,video/*,.funscript'
      ..multiple = true;
    final selected = Completer<void>();
    input.onChange.listen((_) => selected.complete());
    input.addEventListener(
      'cancel',
      ((web.Event _) => selected.complete()).toJS,
    );
    input.click();
    await selected.future;
    final files = input.files;
    if (files == null) return;
    await loader.openFiles(playerModel, [
      for (var i = 0; i < files.length; i++) _pickedFile(files.item(i)!),
    ]);
  }

  static SimpleFile _pickedFile(web.File file) {
    final script = p.extension(file.name).toLowerCase() == '.funscript';
    return SimpleFile(
      file.name,
      script ? file.name : web.URL.createObjectURL(file),
      file.type,
      () async => (await file.text().toDart).toDart,
    );
  }

  static bool _canPlayVideo(String mimeType) {
    final video = web.document.createElement('video') as web.HTMLVideoElement;
    final support = video.canPlayType(mimeType);
    return support == 'probably' || support == 'maybe';
  }
}
