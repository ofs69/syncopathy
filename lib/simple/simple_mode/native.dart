import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/simple/simple_mode/simple_file_loader.dart';
import 'package:window_manager/window_manager.dart';

class SimpleMode {
  static const allowedExtensions = [
    "funscript",
    "mp4",
    "webm",
    "mkv",
    "avi",
    "wmv",
    "mov",
    "mp3",
    "flac",
    "wav",
    "m4a",
    "aac",
    "ogg",
    "wma",
  ];

  static Future<void> toggleFullscreen() async {
    await windowManager.setFullScreen(!(await windowManager.isFullScreen()));
  }

  static Future<void> enterFullscreen() async {
    await windowManager.setFullScreen(true);
  }

  static Future<void> exitFullscreen() async {
    await windowManager.setFullScreen(false);
  }

  static final loader = SimpleFileLoader(
    canPlay: (file) {
      final ext = p.extension(file.name).toLowerCase();
      return file.path.isNotEmpty &&
          ext.length > 1 &&
          allowedExtensions.contains(ext.substring(1));
    },
    release: (_) {},
  );

  static Future<void> pickAndLoadFiles(PlayerModel playerModel) async {
    final files = await FilePicker.pickFiles(
      dialogTitle: "Pick files to load",
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    await loader.openFiles(playerModel, [
      for (final file in files)
        SimpleFile(
          file.name,
          file.path ?? '',
          null,
          () => File(file.path!).readAsString(),
        ),
    ]);
  }
}
