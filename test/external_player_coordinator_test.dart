import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';

import 'support/fake_playback_session.dart';

/// Each with an id of its own, or any two of them count as the same video.
MediaFile _media(String name) => MediaFile(
  name: name,
  mediaPath: '/media/$name.mp4',
  fileHash: name,
  playCount: 0,
  fileNotFound: false,
)..id = name.hashCode;

/// One external player, with the switches an integration would drive.
class _Player {
  final ExternalPlaybackSession session;
  final Signal<bool> mayDrive = signal(true);
  final Signal<bool> reachable = signal(true);
  int abandoned = 0;

  late final ExternalPlayer registration = ExternalPlayer(
    session: session,
    mayDrive: mayDrive,
    reachable: reachable,
    onAbandoned: () => abandoned++,
  );

  _Player(String name)
    : session = ExternalPlaybackSession(
        sessionName: name,
        resolve: (id, _) => id == null ? null : _media(id),
      );

  void open([String id = 'clip']) => session.reportOpened(id: id);
}

class _Commands implements ExternalPlayerCommandSink {
  final List<bool> paused = [];

  @override
  Set<PlaybackCapability> get capabilities => {PlaybackCapability.playPause};
  @override
  void seek(double seconds) {}
  @override
  void setPaused(bool value) => paused.add(value);
  @override
  void setSpeed(double speed) {}
}

void main() {
  const window = Duration(seconds: 45);

  late FakePlaybackSession local;
  late ActivePlaybackSession active;
  late ExternalPlayerCoordinator coordinator;
  late _Player first;
  late _Player second;

  setUp(() {
    local = FakePlaybackSession();
    active = ActivePlaybackSession(local);
    coordinator = ExternalPlayerCoordinator(active, abandonAfter: window);
    first = _Player('First');
    second = _Player('Second');
    coordinator
      ..register(first.registration)
      ..register(second.registration);
  });

  tearDown(() {
    for (final player in [first, second]) {
      coordinator.unregister(player.registration);
      player.session.dispose();
    }
  });

  test('the local player holds the clock while nobody has media open', () {
    expect(active.value, same(local));
    expect(coordinator.isActive(first.session), isFalse);
  });

  test('whoever opens media first holds the clock', () {
    second.open();
    first.open();

    expect(active.value, same(second.session));
    expect(coordinator.isActive(second.session), isTrue);
    expect(coordinator.isActive(first.session), isFalse);
  });

  test('a player waiting its turn takes over when the holder closes', () {
    first.open();
    second.open();

    first.session.close();

    expect(active.value, same(second.session));
  });

  test('a player that was never in charge cannot give the clock away', () {
    // The failure this class exists to prevent: each integration used to hand
    // the clock to the local player whenever it had nothing to play itself.
    first.open();
    second.open();

    second.session.close();
    expect(active.value, same(first.session));

    second.mayDrive.value = false;
    expect(active.value, same(first.session));

    coordinator.unregister(second.registration);
    expect(active.value, same(first.session));
  });

  test('opening another video keeps the clock, and the place in the queue', () {
    first.open('one');
    second.open();

    first.open('two');

    expect(active.value, same(first.session));
  });

  test('a player that may no longer drive gives up its turn', () {
    first.open();
    second.open();

    first.mayDrive.value = false;
    expect(active.value, same(second.session));

    second.mayDrive.value = false;
    expect(active.value, same(local));
  });

  test('unregistering the holder passes the clock on, and is final', () {
    first.open();
    second.open();

    coordinator.unregister(first.registration);
    expect(active.value, same(second.session));

    // Tearing down twice is routine, and a player nobody is listening to any
    // more must not be able to claim the clock.
    coordinator.unregister(first.registration);
    first.open('another');
    expect(active.value, same(second.session));
  });

  group('choosing the local player', () {
    void start(_Player player, [String id = 'clip']) =>
        player.session.reportPlaying(id: id);

    test('takes the clock from everyone, and a video open there stays', () {
      first.open();
      second.open();

      active.useLocal!();

      expect(active.value, same(local));
      expect(coordinator.isSetAside(first.session), isTrue);
      expect(coordinator.isSetAside(second.session), isTrue);
      expect(first.session.currentMedia.value, isNotNull);

      // Still open, still reporting, and still not wanted.
      first.open('another');
      expect(active.value, same(local));
      second.session.close();
      second.open();
      expect(active.value, same(local));
    });

    test('pauses the headset, if that is allowed', () {
      final commands = _Commands();
      first.session.attachCommands(commands);
      start(first);
      start(second);

      coordinator.useLocalPlayer();

      expect(commands.paused, [true]);
    });

    test('does nothing while the local player is in charge anyway', () {
      coordinator.useLocalPlayer();
      first.open();
      expect(active.value, same(first.session));
    });

    test('a video starting there brings the headset back', () {
      first.open();
      coordinator.useLocalPlayer();

      start(first);

      expect(active.value, same(first.session));
      expect(coordinator.isSetAside(first.session), isFalse);
    });

    test('but not while a video is playing here, nor once it stops', () {
      first.open();
      coordinator.useLocalPlayer();
      local.paused.value = false;

      start(first);
      expect(active.value, same(local));
      expect(local.paused.value, isFalse);

      // The device must not start moving because something was paused.
      local.paused.value = true;
      expect(active.value, same(local));

      first.session.reportPaused();
      start(first);
      expect(active.value, same(first.session));
    });

    test('one already playing has to stop and start again', () {
      start(first);
      coordinator.useLocalPlayer();
      first.session.reportPlaying(time: 5);
      expect(active.value, same(local));
    });

    test('a returning headset does not push out the one in charge', () {
      first.open();
      coordinator.useLocalPlayer();
      second.open();

      start(first);
      expect(active.value, same(second.session));

      second.session.close();
      expect(active.value, same(first.session));
    });

    test('can be taken back at any time, ahead of anyone waiting', () {
      first.open();
      coordinator.useLocalPlayer();
      second.open();
      local.capabilities.value = {PlaybackCapability.playPause};
      local.paused.value = false;

      coordinator.follow(first.session);

      expect(active.value, same(first.session));
      expect(local.paused.value, isTrue);
      expect(coordinator.isSetAside(first.session), isFalse);
    });

    test('is over once the headset is switched off and on', () {
      first.open();
      coordinator.useLocalPlayer();
      first.mayDrive.value = false;
      first.mayDrive.value = true;
      expect(active.value, same(first.session));
    });

    test('outlasts a lost connection', () {
      fakeAsync((async) {
        start(first);
        coordinator.useLocalPlayer();
        first.reachable.value = false;
        async.elapse(window * 2);
        expect(first.abandoned, 1);

        first.reachable.value = true;
        start(first);
        expect(active.value, same(local));
      });
    });
  });

  group('picking a headset', () {
    test('passes over the one in charge, as picking the PC does', () {
      final commands = _Commands();
      first.session.attachCommands(commands);
      first.session.reportPlaying(id: 'clip');
      second.open();

      coordinator.follow(second.session);
      expect(active.value, same(second.session));
      expect(commands.paused, [true]);
      expect(coordinator.isSetAside(first.session), isTrue);

      // It is still playing, for all anyone here can stop it. The device must
      // not go back to it just because the picked one is done.
      second.session.close();
      expect(active.value, same(local));
    });

    test('keeps the clock where it is when picked again', () {
      final commands = _Commands();
      first.session.attachCommands(commands);
      first.session.reportPlaying(id: 'clip');
      second.open();

      coordinator.follow(first.session);
      expect(commands.paused, isEmpty);
      first.session.close();
      expect(active.value, same(second.session));
    });

    test('takes one that has a video, can be reached and may drive', () {
      expect(coordinator.canFollow(local), isFalse);
      expect(coordinator.canFollow(first.session), isFalse);

      first.open();
      coordinator.useLocalPlayer();
      expect(coordinator.canFollow(first.session), isTrue);

      first.reachable.value = false;
      expect(coordinator.canFollow(first.session), isFalse);
      coordinator.follow(first.session);
      expect(active.value, same(local));

      first.reachable.value = true;
      first.mayDrive.value = false;
      expect(coordinator.canFollow(first.session), isFalse);
    });
  });

  group('an unreachable player', () {
    test('keeps the clock through a short drop', () {
      fakeAsync((async) {
        first.open();
        first.reachable.value = false;
        async.elapse(window - const Duration(seconds: 1));
        first.reachable.value = true;
        async.elapse(window);

        expect(active.value, same(first.session));
        expect(first.abandoned, 0);
      });
    });

    test('is given up on, and the next in line takes over', () {
      fakeAsync((async) {
        first.open();
        second.open();
        first.reachable.value = false;
        async.elapse(window);

        expect(active.value, same(second.session));
        expect(first.session.currentMedia.value, isNull);
        expect(first.abandoned, 1);
        expect(second.abandoned, 0);
      });
    });

    test('is given up on while waiting, without disturbing the holder', () {
      fakeAsync((async) {
        first.open();
        second.open();
        second.reachable.value = false;
        async.elapse(window);

        expect(active.value, same(first.session));
        expect(second.abandoned, 1);

        first.session.close();
        expect(active.value, same(local));
      });
    });

    test('is not given up on once unregistered', () {
      fakeAsync((async) {
        first.open();
        first.reachable.value = false;
        coordinator.unregister(first.registration);
        async.elapse(window * 2);

        expect(first.abandoned, 0);
        expect(async.pendingTimers, isEmpty);
      });
    });
  });
}
