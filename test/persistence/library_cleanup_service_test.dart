import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/persistence/entities/fast_hash_cache.dart';
import 'package:syncopathy/persistence/entities/funscript_analysis_cache.dart';
import 'package:syncopathy/persistence/entities/funscript_file.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/persistence/entities/media_metadata.dart';
import 'package:syncopathy/persistence/service/library_cleanup_service.dart';

import '../support/library_fixture.dart';

FunscriptFile _script(String name, {bool missing = false, bool token = false}) {
  final script = FunscriptFile(
    path: '$name.funscript',
    averageSpeed: 0,
    averageMin: 0,
    averageMax: 0,
    fileNotFound: missing,
    isScriptToken: token,
    funscriptHash: name,
  );
  oBox.funscriptService.save(script);
  return script;
}

MediaFile _video(
  String name,
  List<FunscriptFile> scripts, {
  bool missing = false,
}) {
  final media =
      MediaFile(
          name: name,
          mediaPath: '$name.mp4',
          fileHash: name,
          playCount: 3,
          fileNotFound: missing,
        )
        ..funscripts.addAll(scripts)
        ..mainFunscript.target = scripts.firstOrNull;
  oBox.store.box<MediaFile>().put(media);
  return media;
}

void main() {
  late LibraryCleanupService cleanup;
  setUp(() async {
    await openTestLibrary();
    cleanup = oBox.libraryCleanupService;
  });

  test(
    'repairs missing and unset main scripts before pruning broken links',
    () {
      final missing = _script('missing', missing: true);
      final good = _script('available');
      final video = _video('movie', [missing, good]);
      final other = _video('other', [good])..mainFunscript.target = null;
      final media = oBox.store.box<MediaFile>();
      media.put(other);
      expect(cleanup.repairMainFunscriptLinks(), 2);
      expect(cleanup.repairMainFunscriptLinks(), 0);
      final plan = cleanup.buildPlan();
      expect(plan.media, isEmpty);
      expect(plan.funscripts.single.id, missing.id);
      cleanup.apply(plan);
      for (final id in [video.id, other.id]) {
        final kept = media.get(id)!;
        expect(kept.mainFunscript.targetId, good.id);
        expect(kept.funscripts.single.id, good.id);
      }
    },
  );

  test('cleanup preserves shared scripts and tokens and can be repeated', () {
    final shared = _script('shared');
    final orphan = _script('orphan');
    final exclusive = _script('exclusive');
    final kept = _video('kept', [shared]);
    final token = _video('token', [_script('token', token: true)]);
    final removed = _video('lost', [shared, exclusive], missing: true);
    final media = oBox.store.box<MediaFile>();
    final scripts = oBox.store.box<FunscriptFile>();
    final plan = cleanup.buildPlan();
    expect(plan.media.single.id, removed.id);
    expect(
      plan.funscripts.map((s) => s.id),
      unorderedEquals([orphan.id, exclusive.id]),
    );
    expect(media.count(), 3);
    expect(scripts.count(), 4);
    cleanup.apply(plan);
    cleanup.apply(plan);
    expect(
      media.getAll().map((m) => m.id),
      unorderedEquals([kept.id, token.id]),
    );
    expect(scripts.count(), 2);
    expect(media.get(kept.id)!.isPlayable, isTrue);
    expect(media.get(token.id)!.unplayable, UnplayableReason.scriptToken);
    expect(cleanup.buildPlan().isEmpty, isTrue);
  });

  test(
    'cleanup retains referenced metadata, live hashes and recent analyses',
    () {
      final script = _script('clip');
      final video = _video('clip', [script]);
      final metadata = oBox.store.box<MediaMetadata>();
      video.metadata.target = MediaMetadata(duration: 40);
      oBox.store.box<MediaFile>().put(video);
      final unused = metadata.put(MediaMetadata(duration: 2));
      int cache(String path) => oBox.store.box<FastHashCache>().put(
        FastHashCache(path: path, mtime: 10, size: 10, hash: path),
      );
      cache(video.mediaPath);
      cache(script.path);
      final stale = cache('absent.mp4');
      int analysis(String hash, Duration age) =>
          oBox.store.box<FunscriptAnalysisCache>().put(
            FunscriptAnalysisCache(
              funscriptHash: hash,
              algorithmVersion: 1,
              averageSpeed: 0,
              averageMin: 0,
              averageMax: 0,
              isScriptToken: false,
              lastSeenOn: DateTime.now().subtract(age),
            ),
          );
      analysis('recent', const Duration(days: 1));
      final old = analysis(
        'old',
        LibraryCleanupService.analysisCacheRetention + const Duration(days: 1),
      );
      final plan = cleanup.buildPlan();
      expect(plan.orphanRecordCount, 3);
      expect(plan.metadataIds, [unused]);
      expect(plan.hashCacheIds, [stale]);
      expect(plan.analysisCacheIds, [old]);
      cleanup.apply(plan);
      expect(metadata.getAll().single.duration, 40);
      expect(oBox.store.box<FastHashCache>().count(), 2);
      expect(
        oBox.store.box<FunscriptAnalysisCache>().getAll().single.funscriptHash,
        'recent',
      );
      expect(cleanup.buildPlan().isEmpty, isTrue);
    },
  );
}
