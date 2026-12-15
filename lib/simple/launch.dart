import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/simple/simple_mode/simple_file_loader.dart';
import 'package:syncopathy/simple/simple_mode/simple_mode.dart';

/// Parse native launcher arguments before initializing the database or player.
class LaunchOptions {
  final bool simple;
  final List<String> files;
  final String? hwdec;
  final String? dataDir;

  const LaunchOptions._(this.simple, this.files, this.hwdec, this.dataDir);
  const LaunchOptions.web() : this._(true, const [], null, null);

  factory LaunchOptions.parse(List<String> args) {
    final parser = ArgParser()
      ..addFlag(
        'simple',
        abbr: 's',
        negatable: false,
        help: 'Enable simple interface (automatic with media or script paths).',
      )
      ..addOption(
        'hwdec',
        help:
            'Override the video hardware decoding mode for this run, taking '
            'precedence over the setting. Accepts any mpv --hwdec value '
            '(e.g. no, auto, auto-copy, vaapi). Useful for diagnosing GPU '
            'driver problems.',
        valueHelp: 'mode',
      )
      ..addOption(
        'data-dir',
        help:
            'Keep the database, thumbnails, logs and mpv config in this '
            'directory instead of the application support directory. Use it '
            'to debug against a throwaway library.',
        valueHelp: 'path',
      );
    final results = parser.parse(args);
    return LaunchOptions._(
      results.flag('simple') || results.rest.isNotEmpty,
      results.rest,
      results.option('hwdec'),
      results.option('data-dir'),
    );
  }

  Future<void> openFiles(PlayerModel model) async {
    if (files.isEmpty) return;
    await SimpleMode.loader.openFiles(model, [
      for (final path in files) _localFile(File(path).absolute),
    ]);
  }

  SimpleFile _localFile(File file) => SimpleFile(
    p.basename(file.path),
    file.path,
    null,
    () => file.readAsString(),
  );
}
