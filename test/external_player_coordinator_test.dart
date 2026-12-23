import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';

import 'support/fake_playback_session.dart';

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
        resolve: (id, resource) => id == null
            ? null
            : MediaFile(
                name: id,
                mediaPath: '/media/$id.mp4',
                fileHash: id,
                playCount: 0,
                fileNotFound: false,
              ),
      );

  void open([String id = 'clip']) => session.reportOpened(id: id);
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
