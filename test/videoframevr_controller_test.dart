import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_media_resolver.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';

import 'support/fake_playback_session.dart';
import 'support/fake_videoframevr.dart';

MediaFile _media(String path) => MediaFile(
  name: path,
  mediaPath: path,
  fileHash: path,
  playCount: 0,
  fileNotFound: false,
);

void main() {
  /// The headset's path for the clip. Another machine, so another folder.
  const headsetPath = '/run/media/deck/videos/clip.mp4';

  final clip = _media(r'Q:\media\clip.mp4');

  late FakeVideoFrameVr headset;
  late SettingsModel settings;
  late Signal<List<MediaFile>> library;
  late FakePlaybackSession local;
  late ActivePlaybackSession active;
  late VideoFrameVrController controller;

  setUp(() async {
    headset = await FakeVideoFrameVr.start();
    settings = SettingsModel();
    library = signal([clip]);
    local = FakePlaybackSession();
    active = ActivePlaybackSession(local);
    controller = VideoFrameVrController(
      settings,
      coordinator: ExternalPlayerCoordinator(
        active,
        abandonAfter: const Duration(milliseconds: 300),
      ),
      resolveMedia: ExternalMediaResolver(
        byHash: (_) => null,
        allMedia: () => library.value,
      ).byResource,
      library: library,
      port: headset.port,
    );
  });

  tearDown(() async {
    await controller.dispose();
    await headset.stop();
  });

  Future<void> connect() async {
    settings.videoFrameVrHost.value = '127.0.0.1';
    settings.videoFrameVrEnabled.value = true;
    await eventually(() => controller.remote.healthy.value, 'connected');
  }

  Future<void> follow({double at = 100}) async {
    headset.open(headsetPath, at: at);
    await connect();
    await eventually(
      () => controller.externalPlaybackActive.value,
      'following the headset',
    );
  }

  test('dials nothing until it is enabled and has an address', () async {
    settings.videoFrameVrHost.value = '127.0.0.1';
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(controller.remote.isRunning, isFalse);

    settings.videoFrameVrHost.value = '  ';
    settings.videoFrameVrEnabled.value = true;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(controller.remote.isRunning, isFalse);
    expect(headset.accepted, 0);
  });

  test('takes the clock from a video that is already playing', () async {
    await follow(at: 100);

    final session = controller.session;
    expect(session.currentMedia.value, clip);
    expect(session.connected.value, isTrue);
    expect(session.paused.value, isFalse);
    expect(session.duration.value, 600);
    expect(session.rawPosition.value, closeTo(headset.position, 0.5));
  });

  test('a pause in the headset arrives without waiting a second', () async {
    await follow();

    headset.pause();
    await eventually(
      () => controller.session.paused.value,
      'paused',
      timeout: const Duration(milliseconds: 500),
    );
    expect(controller.externalPlaybackActive.value, isTrue);
  });

  test('the end of the video stops the device', () async {
    await follow();

    headset.reachEnd();
    await eventually(() => controller.session.paused.value, 'paused');
    expect(controller.session.rawPosition.value, 600);
  });

  test('closing the video gives the clock back', () async {
    await follow();

    headset.closeVideo();
    await eventually(() => active.localOwnsPlayback.value, 'local again');
    expect(controller.remote.healthy.value, isTrue);
  });

  test('stays connected although nothing is sent but keepalives', () async {
    await follow();

    // Longer than the three seconds VideoFrameVR allows a silent client.
    await Future<void>.delayed(const Duration(milliseconds: 3600));
    expect(headset.droppedForSilence, 0);
    expect(headset.accepted, 1);
    expect(controller.session.connected.value, isTrue);
    expect(controller.session.buffering.value, isFalse);
  });

  test('a lost headset stops the device, then gives the clock back', () async {
    await follow();

    await headset.stop();
    await eventually(
      () => !controller.session.connected.value,
      'no longer trusted',
    );
    // Still in charge, so a brief drop does not reload the script.
    expect(controller.externalPlaybackActive.value, isTrue);

    await eventually(() => active.localOwnsPlayback.value, 'given up on');
  });

  test('switching it off gives the clock back and hangs up', () async {
    await follow();

    settings.videoFrameVrEnabled.value = false;

    expect(active.localOwnsPlayback.value, isTrue);
    expect(controller.session.currentMedia.value, isNull);
    await eventually(() => headset.clients == 0, 'disconnected');
  });

  test('a video the library does not have drives nothing', () async {
    headset.open('/run/media/deck/videos/holiday.mp4');
    await connect();
    await eventually(
      () => controller.session.loadedPath.value.isNotEmpty,
      'told what is playing',
    );

    expect(controller.session.connected.value, isFalse);
    expect(active.localOwnsPlayback.value, isTrue);
  });

  test('matches a video opened before the library had loaded', () async {
    library.value = [];
    headset.open(headsetPath, at: 200);
    await connect();
    await eventually(
      () => controller.session.loadedPath.value == headsetPath,
      'told what is playing',
    );
    expect(active.localOwnsPlayback.value, isTrue);

    library.value = [clip];
    await eventually(
      () => controller.externalPlaybackActive.value,
      'matched after all',
    );

    expect(
      controller.session.rawPosition.value,
      closeTo(headset.position, 1.2),
    );
    expect(controller.session.paused.value, isFalse);
  });

  group('control', () {
    test('is off unless allowed', () async {
      await follow();
      expect(controller.session.capabilities.value, isEmpty);
    });

    test('seeks and pauses, and offers no speed', () async {
      settings.videoFrameVrAllowRemoteControl.value = true;
      await follow();
      final session = controller.session;

      expect(session.supports(PlaybackCapability.setSpeed), isFalse);
      expect(() => session.setSpeed(1.5), throwsUnsupportedError);

      session.seekTo(const Duration(seconds: 42));
      await eventually(
        () => (session.rawPosition.value - 42).abs() < 1,
        'at the new position',
      );
      session.togglePause();
      await eventually(() => session.paused.value, 'paused');
      session.togglePause();
      await eventually(() => !session.paused.value, 'playing');

      expect(headset.requests, [
        {'currentTime': 42.0},
        {'playerState': 1},
        {'playerState': 0},
      ]);
    });

    test('can be withdrawn while playing', () async {
      settings.videoFrameVrAllowRemoteControl.value = true;
      await follow();

      settings.videoFrameVrAllowRemoteControl.value = false;
      expect(controller.session.togglePause, throwsUnsupportedError);
    });
  });
}
