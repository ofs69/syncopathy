import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/model/playlist_model.dart';
import 'package:syncopathy/platform/playback_media/playback_media.dart';
import 'package:syncopathy/player/video_player.dart';

import 'fake_playback_session.dart';

/// Playlist navigation starts a load. The test publishes duration separately
/// so it can interrupt the switch at any frame, just like the native player.
class FakeVideoPlayer extends FakePlaybackSession implements VideoPlayer {
  @override
  final Signal<PlaylistModel> currentPlaylist = signal(PlaylistModel([]));
  @override
  final Signal<bool> playlistShuffled = signal(false);
  @override
  final Signal<double> volume = signal(50.0);
  @override
  bool get embeddedPlayer => true;
  @override
  bool get ownsPlayback => true;
  @override
  Widget buildVideoSurface() => const SizedBox.expand(key: ValueKey('surface'));
  @override
  void setVolume(double volume) => this.volume.value = volume;

  List<MediaFile> _files = [];

  @override
  Future<void> openMultipleVideos(List<MediaFile> videos) async {
    if (videos.isEmpty) return closeMedia();
    _files = videos;
    _jump(0);
  }

  @override
  void jumpNextPlaylistEntry() => _step(1);

  @override
  void jumpPreviousPlaylistEntry() => _step(-1);

  void _step(int delta) {
    if (_files.length <= 1) return;
    _jump(currentPlaylist.value.currentIndex.value + delta);
  }

  void _jump(int index) {
    final target = index % _files.length;
    duration.value = null;
    currentPlaylist.value = PlaylistModel([
      for (var i = 0; i < _files.length; i++)
        PlaylistItem(i, _files[i].mediaPath, i == target),
    ]);
    loadedPath.value = _files[target].mediaPath;
    currentMedia.value = _files[target];
  }

  @override
  Future<void> closeMedia() async {
    duration.value = null;
    loadedPath.value = '';
    currentMedia.value = null;
    currentPlaylist.value = PlaylistModel([]);
    _files = [];
  }

  late Future<Uint8List?> Function() capture;
  @override
  Future<Uint8List?> screenshot() => capture();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
