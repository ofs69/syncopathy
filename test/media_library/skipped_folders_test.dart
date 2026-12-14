import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/media_library/media_file_scanner.dart';
import 'package:syncopathy/media_library/media_manager.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/persistence/entities/funscript_file.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/persistence/objectbox.dart';

void main() {
  test(
    'a partial scan preserves offline files until their folder is removed',
    () async {
      final alerts = AlertManager();
      getIt.registerSingleton<AlertManager>(alerts);
      addTearDown(() => getIt.unregister<AlertManager>());
      final root = await Directory('build').createTemp('scan-fixture-');
      addTearDown(() => root.delete(recursive: true));
      oBox = await ObjectBox.create(root.absolute.path);
      addTearDown(oBox.store.close);
      final online = await Directory(
        p.join(root.absolute.path, 'online'),
      ).create();
      final offline = p.join(root.absolute.path, 'offline');
      final media = oBox.store.box<MediaFile>();
      final scripts = oBox.store.box<FunscriptFile>();
      int video(String folder, String name, {bool missing = false}) =>
          media.put(
            MediaFile(
              name: name,
              mediaPath: p.join(folder, '$name.mp4'),
              fileHash: name,
              playCount: 0,
              fileNotFound: missing,
            ),
          );
      final kept = video(offline, 'kept');
      final missing = video(offline, 'missing', missing: true);
      final deleted = video(online.path, 'deleted');
      final script = scripts.put(
        FunscriptFile(
          path: p.join(offline, 'nested', 'kept.funscript'),
          averageSpeed: 0,
          averageMin: 0,
          averageMax: 0,
          isScriptToken: false,
          fileNotFound: false,
          funscriptHash: 'kept',
        ),
      );
      final settings = SettingsModel();
      settings.mediaPaths.value = [offline, online.path];
      final manager = MediaManager(settings);
      await manager.startIndexing();
      expect(
        alerts.alerts.single.message,
        contains('Existing entries were kept'),
      );
      expect(media.get(deleted)!.fileNotFound, isTrue);
      expect(media.get(kept)!.fileNotFound, isFalse);
      expect(media.get(missing)!.fileNotFound, isTrue);
      expect(scripts.get(script)!.fileNotFound, isFalse);
      settings.mediaPaths.value = [];
      await manager.startIndexing();
      expect(media.get(kept)!.fileNotFound, isTrue);
      expect(scripts.get(script)!.fileNotFound, isTrue);
    },
  );

  test(
    'an unreadable folder covers descendants, never similarly named siblings',
    () {
      final skipped = {p.canonicalize(p.join('library', 'share'))};
      bool covered(String path) =>
          MediaFileScanner.isWithinSkippedFolder(path, skipped);
      expect(covered(p.join('library', 'share', 'a.mp4')), isTrue);
      expect(
        covered(p.join('library', 'share', 'nested', 'a.funscript')),
        isTrue,
      );
      expect(covered(p.join('library', 'share2', 'a.mp4')), isFalse);
      expect(covered(p.join('library', 'share', '..', 'a.mp4')), isFalse);
      expect(
        MediaFileScanner.isWithinSkippedFolder(
          p.join('library', 'share', 'a.mp4'),
          const {},
        ),
        isFalse,
        reason: 'A removed folder is no longer a skipped search path',
      );
    },
  );
}
