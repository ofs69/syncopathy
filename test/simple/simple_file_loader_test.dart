import 'dart:async';

import 'package:signals/signals.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/platform/playback_media/playback_media.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/simple/simple_mode/simple_file_loader.dart';
import 'package:syncopathy/simple/simple_mode/simple_mode.dart';

import '../support/fake_playback_session.dart';

class _VideoPlayer extends FakePlaybackSession implements VideoPlayer {
  final opens = <String>[];
  Completer<void>? opening;
  @override
  Future<void> openSingleVideo(MediaFile media) async {
    opens.add(media.name);
    currentMedia.value = media;
    try {
      await opening?.future;
    } catch (_) {
      currentMedia.value = null;
      rethrow;
    }
  }

  @override
  Future<void> closeMedia() async {
    currentMedia.value = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SimpleFile video(String name) => SimpleFile(
  '$name.webm',
  'blob:$name',
  'video/webm',
  () async => fail('unexpected read'),
);

SimpleFile script(String name, int start) => SimpleFile(
  '$name.funscript',
  '$name.funscript',
  null,
  () async =>
      '{"actions":[{"at":$start,"pos":20},{"at":${start + 500},"pos":80},{"at":${start + 1000},"pos":20}]}',
);

void main() {
  late PlayerModel model;
  late SettingsModel settings;
  late _VideoPlayer session;
  Future<void> select(List<SimpleFile> files) =>
      SimpleMode.loader.openFiles(model, files);

  late AlertManager alerts;
  const valid = '{"actions":[{"at":0,"pos":20},{"at":500,"pos":90}]}';
  setUp(() {
    syncopathySimpleMode = true;
    addTearDown(() => syncopathySimpleMode = false);
    alerts = AlertManager();
    getIt.registerSingleton<AlertManager>(alerts);
    addTearDown(() => getIt.unregister<AlertManager>());
    session = _VideoPlayer();
    getIt.registerSingleton<VideoPlayer>(session);
    addTearDown(() => getIt.unregister<VideoPlayer>());
    settings = SettingsModel();
    final active = ActivePlaybackSession(session);
    model = PlayerModel(
      settings,
      TimesourceModel.fromSession(active.session),
      active.session,
      BatteryModel(),
    );
    addTearDown(model.dispose);
    session.duration.value = 120;
    session.currentMedia.value = buildSimpleModeMediaFile(
      'clip.mp4',
      'demo/clip.mp4',
    );
  });

  Future<void> open(Future<String> Function() read) =>
      select([SimpleFile('clip.FUNSCRIPT', 'demo/clip.FUNSCRIPT', null, read)]);

  test('a mixed-case script extension pairs with the external video', () async {
    await open(() async => valid);
    final pair = model.currentlyOpen.value!;
    expect(pair.funscript.filePath, 'demo/clip.FUNSCRIPT');
    expect(pair.funscript.originalActions.last.pos, 90);
    expect(pair.media.mediaPath, 'demo/clip.mp4');
    expect(pair.media.name, 'clip.mp4');
    expect(alerts.alerts, isEmpty);
  });

  for (final (label, read) in <(String, Future<String> Function())>[
    ('malformed JSON', () async => '{'),
    ('missing actions', () async => '{}'),
    ('a script token', () async => '{"actions":[{"at":0,"pos":0}]}'),
    ('a read failure', () async => throw StateError('unreadable')),
  ]) {
    test(
      'replacing a script with $label clears the old playback pair',
      () async {
        await open(() async => valid);
        expect(model.currentlyOpen.value, isNotNull);
        await open(read);
        expect(model.simpleModeFunscript.value, isNull);
        expect(model.currentlyOpen.value, isNull);
        expect(alerts.alerts.single.message, isNotEmpty);
      },
    );
  }

  test('an earlier slow read cannot overwrite the latest choice', () async {
    final slow = Completer<String>();
    final first = open(() => slow.future);
    await open(() async => valid);
    final latest = model.currentlyOpen.value;
    slow.complete('{"actions":[{"at":100,"pos":50}]}');
    await first;
    expect(model.currentlyOpen.value, same(latest));
  });

  test('no timeline is published until the decoder accepts the pair', () async {
    await open(() async => valid);
    final pairs = <String>[];
    final stop = effect(() {
      final pair = model.currentlyOpen.value;
      if (pair != null) {
        pairs.add('${pair.media.name}/${pair.funscript.filePath}');
      }
    });
    addTearDown(stop);
    final gate = session.opening = Completer<void>();
    final pending = select([video('B'), script('B', 6000)]);
    await Future<void>.delayed(Duration.zero);
    expect(session.opens, ['B.webm']);
    expect(model.currentlyOpen.value, isNull);
    gate.complete();
    await pending;
    expect(pairs, ['clip.mp4/demo/clip.FUNSCRIPT', 'B.webm/B.funscript']);
    await select([video('C')]);
    expect(model.currentlyOpen.value, isNull);
    expect(model.simpleModeFunscript.value, isNull);
  });

  test('a staged script binds only to the first video', () async {
    session.currentMedia.value = null;
    await select([script('A', 2000)]);
    await select([video('A')]);
    expect(model.currentlyOpen.value!.funscript.filePath, 'A.funscript');
    await select([video('B')]);
    expect(model.currentlyOpen.value, isNull);
  });

  test(
    'seeks once per pair in either file order, never on reprocessing',
    () async {
      settings.skipToAction.value = true;
      session.capabilities.value = {PlaybackCapability.seek};
      await select([video('A'), script('A', 2000)]);
      settings.invert.value = true;
      await select([script('B', 6000), video('B')]);
      session.playbackSpeed.value = 1.5;
      expect(session.seeks, [
        const Duration(seconds: 2),
        const Duration(seconds: 6),
      ]);
    },
  );

  test(
    'decoder shutdown releases both the old and rejected resources',
    () async {
      final released = <String>[];
      final loader = SimpleFileLoader(
        canPlay: (_) => true,
        release: released.add,
      );
      await loader.openFiles(model, [video('good')]);
      final gate = session.opening = Completer<void>();
      final bad = loader.openFiles(model, [video('bad')]);
      gate.completeError(StateError('decoder failed'));
      await bad;
      expect(released, unorderedEquals(['blob:good', 'blob:bad']));
    },
  );

  test('a decoder failure alerts once and a valid pair recovers', () async {
    await open(() async => valid);
    final gate = session.opening = Completer<void>();
    final pending = select([video('bad'), script('bad', 2000)]);
    await Future<void>.delayed(Duration.zero);
    gate.completeError(StateError('decoder failed'));
    await pending;
    expect(model.currentlyOpen.value, isNull);
    expect(alerts.alerts.single.message, contains("Couldn't play"));
    expect(model.simpleError.value, isNot(contains('decoder failed')));
    session.opening = null;
    await select([video('B'), script('B', 6000)]);
    expect(model.currentlyOpen.value!.media.name, 'B.webm');
    expect(model.simpleError.value, isNull);
  });

  test('a local video without a MIME type still opens', () async {
    await select([
      SimpleFile(
        'local.webm',
        'blob:clip',
        '',
        () async => fail('unexpected read'),
      ),
    ]);
    expect(session.opens, ['local.webm']);
    expect(alerts.alerts, isEmpty);
  });

  test(
    'unsupported media in either order cannot replace a playing script',
    () async {
      await open(() async => valid);
      final previous = model.currentlyOpen.value;
      final bad = SimpleFile(
        'notes.txt',
        'notes.txt',
        'text/plain',
        () async => fail('unexpected read'),
      );
      for (final files in [
        [bad, script('A', 2000)],
        [script('A', 2000), bad],
      ]) {
        await select(files);
        expect(model.currentlyOpen.value, same(previous));
      }
      expect(session.opens, isEmpty);
      expect(alerts.alerts, hasLength(2));
    },
  );

  test('a failed paired read never opens the other half', () async {
    await open(() async => valid);
    await select([
      video('bad'),
      SimpleFile('bad.funscript', 'bad', null, () async => '{'),
    ]);
    expect(session.opens, isEmpty);
    expect(model.currentlyOpen.value, isNull);
    expect(alerts.alerts, hasLength(1));
  });

  test(
    'a superseded script-first selection cannot open its video or leak its URL',
    () async {
      final released = <String>[];
      final loader = SimpleFileLoader(
        canPlay: (_) => true,
        release: released.add,
      );
      final slow = Completer<String>();
      final first = loader.openFiles(model, [
        SimpleFile('A.funscript', 'blob:script', null, () => slow.future),
        video('A'),
      ]);
      await loader.openFiles(model, [video('B'), script('B', 6000)]);
      slow.complete(valid);
      await first;
      expect(session.opens, ['B.webm']);
      expect(model.currentlyOpen.value!.funscript.filePath, 'B.funscript');
      expect(
        released,
        unorderedEquals(['blob:A', 'blob:script', 'B.funscript']),
      );
    },
  );

  test('a newer selection waits for an in-flight decoder and wins', () async {
    final gate = session.opening = Completer<void>();
    final first = select([video('A'), script('A', 2000)]);
    await Future<void>.delayed(Duration.zero);
    final latest = select([video('B'), script('B', 6000)]);
    await Future<void>.delayed(Duration.zero);
    expect(session.opens, ['A.webm']);
    gate.complete();
    await Future.wait([first, latest]);
    expect(session.opens, ['A.webm', 'B.webm']);
    expect(model.currentlyOpen.value!.funscript.filePath, 'B.funscript');
  });

  test(
    'rejected drops release every resource and leave the active URL alive',
    () async {
      final released = <String>[];
      final loader = SimpleFileLoader(
        canPlay: (_) => true,
        release: released.add,
      );
      await loader.openFiles(model, [video('active')]);
      await loader.openFiles(model, [
        video('A'),
        video('B'),
        script('B', 6000),
      ]);
      await loader.openFiles(model, [video('C'), video('D')]);
      await loader.openFiles(model, [script('E', 2000), script('F', 2000)]);
      expect(released, [
        'blob:A',
        'blob:B',
        'B.funscript',
        'blob:C',
        'blob:D',
        'E.funscript',
        'F.funscript',
      ]);
      expect(session.opens, ['active.webm']);
      await loader.openFiles(model, [video('next')]);
      expect(released.last, 'blob:active');
    },
  );

  test(
    'unloading a script cancels pending reads without closing media',
    () async {
      final pending = Completer<String>();
      final loading = open(() => pending.future);
      expect(model.simpleLoading.value, isTrue);
      model.unloadSimpleScript();
      pending.complete(valid);
      await loading;
      expect(model.simpleLoading.value, isFalse);
      expect(model.simpleModeFunscript.value, isNull);
      expect(session.currentMedia.value?.name, 'clip.mp4');
    },
  );

  test(
    'close waits for the decoder, clears both files and releases the active URL once',
    () async {
      final released = <String>[];
      final loader = SimpleFileLoader(
        canPlay: (_) => true,
        release: released.add,
      );
      final gate = session.opening = Completer<void>();
      final loading = loader.openFiles(model, [video('A'), script('A', 2000)]);
      await Future<void>.delayed(Duration.zero);
      final closing = loader.closeMedia(model);
      gate.complete();
      await Future.wait([loading, closing]);
      expect(session.currentMedia.value, isNull);
      expect(model.simpleModeFunscript.value, isNull);
      expect(released.where((name) => name.startsWith('blob:')), ['blob:A']);
    },
  );

  test(
    'script-first and media replacement explain which script is active',
    () async {
      session.currentMedia.value = null;
      await select([script('A', 2000)]);
      expect(model.simpleNotice.value, contains('Script loaded'));
      await select([video('A')]);
      expect(model.simpleNotice.value, isNull);
      await select([video('B')]);
      expect(model.simpleNotice.value, contains('script cleared'));
      expect(model.currentlyOpen.value, isNull);
      expect(alerts.alerts, isEmpty);
    },
  );
}
