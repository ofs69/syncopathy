import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/simple/simple_mode/native.dart';
import 'package:syncopathy/simple/simple_mode/simple_file_loader.dart';

import '../support/fake_playback_session.dart';

class _VideoPlayer extends Fake implements VideoPlayer {
  final opened = Completer<void>();
  late MediaFile media;

  @override
  Future<void> openSingleVideo(MediaFile media) {
    this.media = media;
    return opened.future;
  }
}

void main() {
  late PlayerModel model;
  late AlertManager alerts;
  const valid = '{"actions":[{"at":0,"pos":20},{"at":500,"pos":90}]}';
  setUp(() {
    syncopathySimpleMode = true;
    addTearDown(() => syncopathySimpleMode = false);
    alerts = AlertManager();
    getIt.registerSingleton<AlertManager>(alerts);
    addTearDown(() => getIt.unregister<AlertManager>());
    final session = FakePlaybackSession();
    final active = ActivePlaybackSession(session);
    model = PlayerModel(
      SettingsModel(),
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

  Future<void> open(Future<String> Function() read) => SimpleMode.openFile(
    model,
    'clip.FUNSCRIPT',
    'demo/clip.FUNSCRIPT',
    null,
    read,
  );

  test('a mixed-case script extension pairs with the external video', () async {
    await open(() async => valid);
    final pair = model.currentlyOpen.value!;
    expect(pair.funscript.filePath, 'demo/clip.FUNSCRIPT');
    expect(pair.funscript.originalActions.last.pos, 90);
    expect(pair.media.mediaPath, 'demo/clip.mp4');
    expect(pair.media.fileHash, isEmpty);
    expect(pair.media.rating, MediaRating.noRating);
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

  test('media loading waits for the video player to finish opening', () async {
    final player = _VideoPlayer();
    getIt.registerSingleton<VideoPlayer>(player);
    addTearDown(() => getIt.unregister<VideoPlayer>());
    var finished = false;
    final pending = SimpleMode.openFile(
      model,
      'clip.MP4',
      'demo/clip.MP4',
      null,
      () async => fail('unexpected read'),
    ).then((_) => finished = true);
    await Future<void>.delayed(Duration.zero);
    expect(player.media.mediaPath, 'demo/clip.MP4');
    expect(finished, isFalse);
    player.opened.complete();
    await pending;
    expect(finished, isTrue);
  });

  test('video open failures reach the caller', () async {
    final player = _VideoPlayer();
    getIt.registerSingleton<VideoPlayer>(player);
    addTearDown(() => getIt.unregister<VideoPlayer>());
    final pending = SimpleMode.openFile(
      model,
      'clip.mp4',
      'demo/clip.mp4',
      null,
      () async => fail('unexpected read'),
    );
    player.opened.completeError(StateError('decoder failed'));
    await expectLater(pending, throwsStateError);
  });

  test('unrelated files are ignored without touching playback', () async {
    await open(() async => valid);
    final previous = model.currentlyOpen.value;
    await SimpleMode.openFile(
      model,
      'notes.txt',
      'notes.txt',
      null,
      () async => fail('unexpected read'),
    );
    expect(model.currentlyOpen.value, same(previous));
    expect(alerts.alerts, isEmpty);
  });
}
