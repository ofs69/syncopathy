import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/media_library/matching/fuzzy_matcher.dart';
import 'package:syncopathy/media_library/matching/match_apply.dart';
import 'package:syncopathy/media_library/matching/match_discovery.dart';
import 'package:syncopathy/media_library/matching/match_draft.dart';
import 'package:syncopathy/objectbox.g.dart';
import 'package:syncopathy/persistence/entities/funscript_file.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/persistence/fast_file_hash.dart';

import '../support/library_fixture.dart';

void main() {
  late Box<MediaFile> media;
  late Box<FunscriptFile> scripts;
  late UnmatchedMedia video;
  late UnmatchedFunscript primary, twist;
  late Directory root;

  Future<UnmatchedFunscript> script(String name, {String? metadata}) async {
    final file = File(p.join(root.path, '$name.funscript'));
    await file.writeAsString('{"actions":[{"at":100,"pos":${name.length}}]}');
    return UnmatchedFunscript(
      funscriptHash: (await fastFileHash(file))!,
      path: file.path,
      basename: name,
      directoryLabel: 'fixture',
      averageSpeed: 10,
      averageMin: 0,
      averageMax: 100,
      isScriptToken: false,
      inLibrary: false,
      metadataJson: metadata,
    );
  }

  setUp(() async {
    root = await openTestLibrary();
    media = oBox.store.box<MediaFile>();
    scripts = oBox.store.box<FunscriptFile>();
    final file = File(p.join(root.path, 'Alpha Beta Gamma 2160p.mp4'));
    await file.writeAsString('synthetic media');
    video = UnmatchedMedia(
      fileHash: (await fastFileHash(file))!,
      path: file.path,
      basename: p.basenameWithoutExtension(file.path),
      directoryLabel: 'fixture',
      type: MediaType.video,
      inLibrary: true,
    );
    primary = await script('alpha beta gamma');
    twist = await script('alpha beta gamma.twist');
  });

  MediaFile seedVideo() {
    final row = MediaFile(
      name: 'Custom name',
      mediaPath: video.path,
      fileHash: video.fileHash,
      playCount: 7,
      rating: MediaRating.like,
      aliases: [video.basename, 'custom'],
      fileNotFound: false,
    );
    media.put(row);
    return row;
  }

  Future<MatchApplyOutcome> apply() {
    final proposal = FuzzyMatcher([
      video.toSnapshot(),
    ]).proposeAll([primary.toSnapshot(), twist.toSnapshot()]).single;
    return MatchApplier.apply(
      [AcceptedMatch(proposal: proposal, candidate: proposal.best!)],
      mediaByHash: {video.fileHash: video},
      scriptsByHash: {
        primary.funscriptHash: primary,
        twist.funscriptHash: twist,
      },
    );
  }

  test(
    'apply and undo a multi-axis match without losing library edits',
    () async {
      final videoRow = seedVideo();
      final result = await apply();
      expect(result.linkedMedia, 1);
      expect(result.linkedScripts, 2);
      expect(result.isRevertable, isTrue);
      final linked = media.get(videoRow.id)!;
      expect(linked.mainFunscript.target!.funscriptHash, primary.funscriptHash);
      expect(linked.funscripts, hasLength(2));
      expect(linked.aliases, containsAll([primary.basename, twist.basename]));
      linked.playCount++;
      media.put(linked);
      expect(MatchApplier.revert(result.links), 2);
      final original = media.get(videoRow.id)!;
      expect(original.name, 'Custom name');
      expect(original.rating, MediaRating.like);
      expect(original.playCount, 8);
      expect(original.aliases, videoRow.aliases);
      expect(original.mainFunscript.targetId, 0);
      expect(original.funscripts, isEmpty);
      expect(scripts.count(), 0);
      expect(MatchApplier.revert(result.links), 0);
      expect(await File(primary.path).exists(), isTrue);
    },
  );

  test('a repeated apply reports no new links or affected videos', () async {
    final row = seedVideo();
    await apply();
    final linked = media.get(row.id)!..mainFunscript.target = null;
    media.put(linked);
    final again = await apply();
    expect(again.isEmpty, isTrue);
    expect(again.linkedMedia, 0);
    expect(again.isRevertable, isFalse);
    expect(scripts.count(), 2);
    expect(media.get(row.id)!.mainFunscript.targetId, 0);
  });

  test(
    'a rediscovered script is playable at its new path and survives undo',
    () async {
      final row = seedVideo();
      final moved = FunscriptFile(
        path: 'old.funscript',
        funscriptHash: primary.funscriptHash,
        fileNotFound: true,
        averageSpeed: 0,
        averageMin: 0,
        averageMax: 0,
        isScriptToken: false,
      );
      scripts.put(moved);
      final result = await apply();
      final linked = media.get(row.id)!;
      expect(linked.mainFunscript.targetId, moved.id);
      expect(linked.isPlayable, isTrue);
      expect(scripts.get(moved.id)!.path, primary.path);
      expect(MatchApplier.revert(result.links), 2);
      expect(scripts.getAll().single.id, moved.id);
    },
  );

  test(
    'undo preserves a pre-existing script, main selection and alias',
    () async {
      final row = seedVideo();
      final existing = FunscriptFile(
        path: primary.path,
        funscriptHash: primary.funscriptHash,
        fileNotFound: false,
        averageSpeed: 0,
        averageMin: 0,
        averageMax: 0,
        isScriptToken: false,
      );
      scripts.put(existing);
      row
        ..funscripts.add(existing)
        ..mainFunscript.target = existing
        ..aliases.add(twist.basename);
      media.put(row);
      final result = await apply();
      expect(result.linkedScripts, 1);
      expect(MatchApplier.revert(result.links), 1);
      final kept = media.get(row.id)!;
      expect(kept.mainFunscript.targetId, existing.id);
      expect(kept.funscripts.single.id, existing.id);
      expect(kept.aliases, row.aliases);
      expect(scripts.getAll().single.id, existing.id);
    },
  );

  test('a row removed after discovery is recreated and undone', () async {
    media.remove(seedVideo().id);
    final result = await apply();
    expect(media.count(), 1);
    expect(result.links.where((link) => link.createdMedia), hasLength(1));
    expect(MatchApplier.revert(result.links), 2);
    expect(media.count(), 0);
    expect(scripts.count(), 0);
    expect(await File(video.path).exists(), isTrue);
  });

  for (final removed in [true, false]) {
    test(
      removed
          ? 'missing media invalidates the match'
          : 'a changed companion invalidates the whole set',
      () async {
        seedVideo();
        if (removed) {
          await File(video.path).delete();
        } else {
          await File(twist.path).writeAsString('changed');
        }
        final result = await apply();
        expect(result.invalidated, [primary.basename]);
        expect(result.isRevertable, isFalse);
        expect(media.getAll().single.funscripts, isEmpty);
        expect(scripts.count(), 0);
      },
    );
  }

  test(
    'failure while importing the second script rolls back the first',
    () async {
      final row = seedVideo();
      twist = await script(twist.basename, metadata: '{');
      await expectLater(apply(), throwsFormatException);
      expect(scripts.count(), 0);
      expect(media.get(row.id)!.funscripts, isEmpty);
      expect(media.get(row.id)!.aliases, row.aliases);
    },
  );
}
