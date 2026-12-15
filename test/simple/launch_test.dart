import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/platform/playback_media/playback_media.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/simple/launch.dart';

import '../support/fake_playback_session.dart';

class _LocalPlayer extends FakePlaybackSession implements VideoPlayer {
  @override
  Future<void> openSingleVideo(MediaFile media) async {
    currentMedia.value = media;
    duration.value = 12;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('native mode, flags and positional paths are independent', () {
    expect(LaunchOptions.parse([]).simple, isFalse);
    expect(LaunchOptions.parse(['-s']).simple, isTrue);
    expect(LaunchOptions.parse(['--simple']).files, isEmpty);
    expect(const LaunchOptions.web().simple, isTrue);
    final options = LaunchOptions.parse([
      '--data-dir=custom',
      '--hwdec=no',
      '--',
      '-my clip.mp4',
    ]);
    expect(options.simple, isTrue);
    expect(options.hwdec, 'no');
    expect(options.dataDir, 'custom');
    expect(options.files, ['-my clip.mp4']);
  });

  test(
    'launcher actually opens relative media and pairs a supplied script in either order',
    () async {
      syncopathySimpleMode = true;
      addTearDown(() => syncopathySimpleMode = false);
      final player = _LocalPlayer();
      getIt.registerSingleton<VideoPlayer>(player);
      addTearDown(() => getIt.unregister<VideoPlayer>());
      final alerts = AlertManager();
      getIt.registerSingleton<AlertManager>(alerts);
      addTearDown(() => getIt.unregister<AlertManager>());
      final active = ActivePlaybackSession(player);
      final model = PlayerModel(
        SettingsModel(),
        TimesourceModel.fromSession(active.session),
        active.session,
        BatteryModel(),
      );
      addTearDown(model.dispose);
      final temp = await Directory.systemTemp.createTemp('launch-case-');
      addTearDown(() => temp.delete(recursive: true));
      final script = File(p.join(temp.path, 'My clip.funscript'));
      await script.writeAsString(
        '{"actions":[{"at":0,"pos":20},{"at":500,"pos":90}]}',
      );
      const video = 'My clip #1.WEBM';
      await LaunchOptions.parse([video]).openFiles(model);
      expect(player.currentMedia.value?.mediaPath, p.absolute(video));
      expect(model.currentlyOpen.value, isNull);
      for (final paths in [
        [script.path, video],
        [video, script.path],
      ]) {
        await LaunchOptions.parse(paths).openFiles(model);
        expect(model.currentlyOpen.value?.media.name, video);
        expect(model.currentlyOpen.value?.funscript.filePath, script.path);
      }
      expect(alerts.alerts, isEmpty);
      await LaunchOptions.parse(['missing.funscript']).openFiles(model);
      expect(model.currentlyOpen.value, isNull);
      expect(alerts.alerts.single.message, contains('missing.funscript'));
    },
  );
}
