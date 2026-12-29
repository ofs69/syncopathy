import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_media_resolver.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/external_player/library/published_library.dart';
import 'package:syncopathy/model/headset_player.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';

import 'support/fake_library.dart';
import 'support/fake_library_browser.dart';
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
  final clip = _media(p.absolute('clip.mp4'));

  late FakeVideoFrameVr headset;
  late FakeLibraryBrowser browser;
  late SettingsModel settings;
  late Signal<List<MediaFile>> media;
  late FakePlaybackSession local;
  late ActivePlaybackSession active;
  late VideoFrameVrController controller;

  setUp(() async {
    headset = await FakeVideoFrameVr.start();
    settings = SettingsModel()
      ..videoFrameVrBindAddress.value = '127.0.0.1'
      ..videoFrameVrPort.value = 0;
    media = signal([clip]);
    local = FakePlaybackSession();
    active = ActivePlaybackSession(local);
    controller = VideoFrameVrController(
      settings,
      FakeLibrary({
        clip.fileHash: LibraryEntry(
          id: clip.fileHash,
          title: clip.name,
          mediaPath: clip.mediaPath,
        ),
      }),
      coordinator: ExternalPlayerCoordinator(
        active,
        abandonAfter: const Duration(milliseconds: 300),
      ),
      resolveMedia: ExternalMediaResolver(
        byHash: (_) => null,
        allMedia: () => media.value,
      ).byPath,
      media: media,
      remotePort: headset.port,
    );
  });

  tearDown(() async {
    await controller.dispose();
    await headset.stop();
  });

  Future<void> serve() async {
    settings.headsetPlayer.value = HeadsetPlayer.videoFrameVr;
    await eventually(() => controller.server.isRunning, 'serving');
    browser = FakeLibraryBrowser(controller.urlFor('127.0.0.1'));
    addTearDown(browser.close);
  }

  /// The user opens the library in the headset, which is all it takes.
  Future<BrowsedVideo> connect() async {
    await serve();
    final video = (await browser.sync()).single;
    await eventually(() => controller.remote.healthy.value, 'connected');
    return video;
  }

  Future<void> follow({double at = 100}) async {
    headset.open((await connect()).path, at: at);
    await eventually(
      () => controller.externalPlaybackActive.value,
      'following the headset',
    );
  }

  test('shares nothing until it is enabled', () async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(controller.server.isRunning, isFalse);
    expect(settings.videoFrameVrAccessCode.value, isEmpty);
  });

  test('waits for a headset to open the library', () async {
    await serve();
    await expectLater(
      FakeLibraryBrowser('http://127.0.0.1:${controller.server.port}').sync(),
      throwsA(isA<HttpException>()),
      reason: 'the address without its private part',
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(controller.remote.isRunning, isFalse);
    expect(headset.accepted, 0);

    await browser.sync();
    await eventually(() => controller.remote.healthy.value, 'connected');
  });

  test('keeps its address until asked for a new one', () async {
    await serve();
    final address = controller.urlFor('127.0.0.1');
    settings.headsetPlayer.value = HeadsetPlayer.none;
    await eventually(() => !controller.server.isRunning, 'stopped');
    // The port is any free one here, so only the private part can be compared.
    await serve();
    expect(
      Uri.parse(controller.urlFor('127.0.0.1')).path,
      Uri.parse(address).path,
    );

    await connect();
    final old = browser;
    controller.renewAddress();
    await eventually(
      () => controller.server.isRunning && !controller.remote.isRunning,
      'serving at a new address, with the old headset let go',
    );
    await expectLater(old.sync(), throwsA(anything));
    await connect();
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

    settings.headsetPlayer.value = HeadsetPlayer.none;

    expect(active.localOwnsPlayback.value, isTrue);
    expect(controller.session.currentMedia.value, isNull);
    await eventually(() => headset.clients == 0, 'disconnected');
  });

  test('a video from elsewhere drives nothing, whatever its name', () async {
    // Its own copy, or another video of the same name: not opened from the
    // library, so there is no telling whether the script would fit.
    const own = '/run/media/deck/videos/clip.mp4';
    headset.open(own);
    await connect();
    await eventually(
      () => controller.session.loadedPath.value == own,
      'told what is playing',
    );

    expect(controller.session.connected.value, isFalse);
    expect(active.localOwnsPlayback.value, isTrue);
  });

  test('a second headset does not take over from the first', () async {
    await follow();
    controller.server.noteAddress(InternetAddress('192.0.2.1'));
    expect(controller.server.clientAddress.value, '192.0.2.1');
    expect(controller.remote.healthy.value, isTrue);
    // Longer than a lost headset is given before it loses the clock.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(controller.externalPlaybackActive.value, isTrue);
    expect(headset.accepted, 1);
  });

  test('matches a video opened before the library had loaded', () async {
    media.value = [];
    headset.open((await connect()).path, at: 200);
    await eventually(
      () => controller.session.loadedPath.value == clip.mediaPath,
      'told what is playing',
    );
    expect(active.localOwnsPlayback.value, isTrue);

    media.value = [clip];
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
    test('opens a private stream and follows it only once reported', () async {
      final session = controller.session;
      settings.videoFrameVrAllowRemoteControl.value = true;
      expect(session.supports(PlaybackCapability.openMedia), isFalse);
      await connect();
      expect(session.supports(PlaybackCapability.openMedia), isTrue);
      expect(controller.remote.localAddress, '127.0.0.1');
      await session.openSingleVideo(clip);
      expect(active.localOwnsPlayback.value, isTrue);
      await eventually(() => controller.externalPlaybackActive.value, 'opened');

      final path = headset.requests.single['path']! as String;
      final url = Uri.parse(path);
      expect(url.host, '127.0.0.1');
      expect(url.port, controller.server.port);
      expect(url.pathSegments.last, 'clip.mp4');
      expect(path, isNot(contains(settings.videoFrameVrAccessCode.value)));
      expect(session.currentMedia.value, clip);
      expect(session.loadedPath.value, path);
      expect(session.paused.value, isFalse);

      // Even with a valid token, another server's URL must not drive a script.
      headset.open(url.replace(host: 'example.org').toString());
      await eventually(() => active.localOwnsPlayback.value, 'unmatched');
      expect(session.currentMedia.value, isNull);
    });

    test(
      'an explicit open brings back a headset set aside for the PC',
      () async {
        settings.videoFrameVrAllowRemoteControl.value = true;
        await follow();
        controller.coordinator.useLocalPlayer();
        await eventually(() => controller.session.paused.value, 'paused');
        local.capabilities.value = {PlaybackCapability.playPause};
        local.paused.value = false;
        await controller.session.openSingleVideo(clip);
        await eventually(() => controller.externalPlaybackActive.value, 'back');
        expect(local.paused.value, isTrue);
        expect(controller.session.currentMedia.value, clip);
      },
    );

    test('never opens unlisted files or bypasses permission', () async {
      await connect();
      final session = controller.session;
      await expectLater(session.openSingleVideo(clip), throwsUnsupportedError);
      settings.videoFrameVrAllowRemoteControl.value = true;
      await expectLater(
        session.openSingleVideo(_media('other.mp4')),
        throwsStateError,
      );
      await expectLater(
        session.openSingleVideo(_media(clip.mediaPath)..type = MediaType.audio),
        throwsStateError,
      );
      settings.videoFrameVrAllowRemoteControl.value = false;
      await expectLater(session.openSingleVideo(clip), throwsUnsupportedError);
      expect(headset.requests, isEmpty);
    });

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
