import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';

import 'support/fake_playback_session.dart';

MediaFile _media(String name) => MediaFile(
  name: name,
  mediaPath: 'Q:/media/$name.mp4',
  fileHash: name,
  playCount: 0,
  fileNotFound: false,
);

Funscript _script(String path) => Funscript(
  json: FunscriptJson(
    actions: [
      FunscriptAction(at: 0, pos: 0),
      FunscriptAction(at: 500, pos: 100),
      FunscriptAction(at: 1000, pos: 0),
    ],
  ),
  filePath: path,
);

void main() {
  late SettingsModel settings;
  late PlayerModel model;
  late FakePlaybackSession session;

  setUp(() {
    syncopathySimpleMode = true;
    session = FakePlaybackSession();
    final active = ActivePlaybackSession(session);
    settings = SettingsModel();
    model = PlayerModel(
      settings,
      TimesourceModel.fromSession(active.session),
      active.session,
      BatteryModel(),
    );
    session.duration.value = 120.0;
  });

  tearDown(() {
    model.dispose();
    syncopathySimpleMode = false;
  });

  test('pairs the open media with its script', () async {
    model.simpleModeFunscript.value = _script('a.funscript');
    session.currentMedia.value = _media('a');
    await Future<void>.delayed(Duration.zero);

    expect(model.currentlyOpen.value?.media.name, 'a');
    expect(model.currentlyOpen.value?.funscript.filePath, 'a.funscript');
  });

  test('a session change cannot carry the previous script onto new media', () {
    model.simpleModeFunscript.value = _script('a.funscript');
    session.currentMedia.value = _media('a');
    expect(model.currentlyOpen.value?.media.name, 'a');

    session.currentMedia.value = _media('b');
    expect(model.currentlyOpen.value, isNull);
    expect(model.simpleModeFunscript.value, isNull);
  });

  test('clears when the session closes its media', () async {
    model.simpleModeFunscript.value = _script('a.funscript');
    session.currentMedia.value = _media('a');
    await Future<void>.delayed(Duration.zero);
    expect(model.currentlyOpen.value, isNotNull);

    session.currentMedia.value = null;
    await Future<void>.delayed(Duration.zero);

    expect(model.currentlyOpen.value, isNull);
  });

  group('skip to action', () {
    /// Opens a script whose first stroke is ten seconds in, at [position].
    Future<List<Duration>> seeksFrom(
      double position, {
      required bool joinsMidPlayback,
    }) async {
      settings.skipToAction.value = true;
      session.capabilities.value = {PlaybackCapability.seek};
      session.joinsMidPlayback = joinsMidPlayback;
      session.rawPosition.value = position;
      model.simpleModeFunscript.value = Funscript(
        json: FunscriptJson(
          actions: [
            FunscriptAction(at: 10000, pos: 0),
            FunscriptAction(at: 10500, pos: 100),
            FunscriptAction(at: 11000, pos: 0),
          ],
        ),
        filePath: 'late.funscript',
      );
      session.currentMedia.value = _media('late');
      await Future<void>.delayed(Duration.zero);
      expect(model.currentlyOpen.value, isNotNull);
      return session.seeks;
    }

    test('skips the lead-in', () async {
      expect(await seeksFrom(0, joinsMidPlayback: false), hasLength(1));
    });

    test('skips the lead-in of an external player', () async {
      expect(await seeksFrom(2, joinsMidPlayback: true), hasLength(1));
    });

    test('never throws a player that is further along back', () async {
      expect(await seeksFrom(300, joinsMidPlayback: true), isEmpty);
    });

    test('ignores a position left over from the last local video', () async {
      expect(await seeksFrom(300, joinsMidPlayback: false), hasLength(1));
    });
  });

  test('never pairs media with a script belonging to nothing', () async {
    session.currentMedia.value = _media('a');
    await Future<void>.delayed(Duration.zero);

    // Media is open but no script has been chosen for it yet.
    expect(model.currentlyOpen.value, isNull);
  });
}
