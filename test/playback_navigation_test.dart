import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/syncopathy.dart';

import 'support/fake_playback_session.dart';

void main() {
  test('only opening a file can trigger automatic tab navigation', () {
    final local = FakePlaybackSession();
    final active = ActivePlaybackSession(local);
    final enabled = signal(false);
    final tab = signal(0);
    final stop = onMediaOpened(active.session, enabled, () {
      if (tab.value != 1) tab.value = 1;
    });
    addTearDown(stop);
    MediaFile media(String path) => MediaFile(
      name: path,
      mediaPath: path,
      fileHash: path,
      playCount: 0,
      fileNotFound: false,
    );
    local.currentMedia.value = media('one.mp4');
    enabled.value = true;
    expect(tab.value, 0);
    local.currentMedia.value = media('two.mp4');
    expect(tab.value, 1);
    tab.value = 0;
    local.currentMedia.value = media('two.mp4');
    expect(tab.value, 0);
    final remote = FakePlaybackSession();
    active.setClockOwner(remote);
    local.currentMedia.value = media('three.mp4');
    expect(tab.value, 0);
    remote.currentMedia.value = media('one.mp4');
    expect(tab.value, 1);
  });
}
