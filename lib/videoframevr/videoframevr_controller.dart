import 'dart:async';

import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/deovr_remote_client.dart';
import 'package:syncopathy/external_player/deovr_remote_protocol.dart';
import 'package:syncopathy/external_player/deovr_session_link.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/external_player/library/library_server_keeper.dart';
import 'package:syncopathy/external_player/library/published_library.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/videoframevr/xbvr_server.dart';

/// What to call the player in the log and wherever the user is told who is
/// playing.
const String videoFrameVrName = 'VideoFrameVR';

/// Streams the library to VideoFrameVR, a VR video player for the Steam Frame
/// and Linux, and follows what it plays from there.
///
/// Two connections, in opposite directions. VideoFrameVR fetches the list and
/// the videos from [server]; Syncopathy dials out to VideoFrameVR's remote
/// control, which is where its clock comes from and, if allowed, where it is
/// steered. The first says where to find the second.
class VideoFrameVrController with EffectDispose {
  final SettingsModel _settings;

  final ExternalPlayerCoordinator coordinator;

  final XbvrServer server;
  final DeoVrRemoteClient remote = DeoVrRemoteClient(
    playerName: videoFrameVrName,
  );
  final ExternalPlaybackSession session;

  late final LibraryServerKeeper _serverKeeper = LibraryServerKeeper(server);
  late final DeoVrSessionLink _link;
  late final StreamSubscription<void> _activitySubscription;

  /// VideoFrameVR as the coordinator sees it.
  late final ExternalPlayer _player;

  /// [resolveMedia] is given the path VideoFrameVR reports, which for a video
  /// from [library] is the path it was listed with.
  ///
  /// [media] is watched so that a video that was already playing when
  /// Syncopathy started is matched once the library has loaded.
  ///
  /// VideoFrameVR's port is fixed, so [remotePort] is not a setting. It is a
  /// parameter for tests, which cannot count on that port being free.
  VideoFrameVrController(
    this._settings,
    PublishedLibrary library, {
    required this.coordinator,
    required MediaFile? Function(String? path) resolveMedia,
    required ReadonlySignal<List<MediaFile>> media,
    int remotePort = deoVrRemoteDefaultPort,
  }) : server = XbvrServer(
         library,
         playerName: videoFrameVrName,
         folders: () => _settings.mediaPaths.value,
       ),
       session = ExternalPlaybackSession(
         sessionName: videoFrameVrName,
         resolve: (_, resource) => resolveMedia(resource),
       ) {
    _link = DeoVrSessionLink(
      remote,
      session,
      // It takes a speed without complaint, ignores it, and always reports 1,
      // so the control would do nothing.
      accepts: const {PlaybackCapability.seek, PlaybackCapability.playPause},
    );
    _player = ExternalPlayer(
      session: session,
      mayDrive: _settings.videoFrameVrEnabled,
      reachable: remote.healthy,
    );
    // VideoFrameVR just asked for something, so it is awake whatever the remote
    // control's backoff currently believes.
    _activitySubscription = server.clientActivity.listen(
      (_) => remote.retryNow(),
    );

    effectAdd([
      effect(() {
        _applyServer(
          enabled: _settings.videoFrameVrEnabled.value,
          address: _settings.videoFrameVrBindAddress.value,
          port: _settings.videoFrameVrPort.value,
          accessCode: _settings.videoFrameVrAccessCode.value,
        );
      }),
      effect(() {
        final host = _settings.videoFrameVrEnabled.value
            ? server.clientAddress.value
            : null;
        final connected = remote.healthy.value;
        untracked(() {
          if (host == null) {
            remote.stop();
            // Nothing is watching any more, so anything still open is stale.
            session.close();
          } else if (!connected) {
            // Not while connected, or a second headset that opens the library
            // would take the clock from the one that is playing.
            remote.start(host: host, port: remotePort);
          }
        });
      }),
      effect(() {
        final allowed = _settings.videoFrameVrAllowRemoteControl.value;
        untracked(() => _link.allowCommands(allowed));
      }),
      effect(() {
        media.value;
        session.noteLibraryChanged();
      }),
    ]);
    coordinator.register(_player);
  }

  void _applyServer({
    required bool enabled,
    required String address,
    required int port,
    required String accessCode,
  }) {
    if (!enabled) {
      _serverKeeper.shutDown();
      return;
    }
    if (accessCode.isEmpty) {
      // Setting it runs this again.
      untracked(renewAddress);
      return;
    }
    _serverKeeper.keep(
      () => server.start(address: address, port: port, accessCode: accessCode),
    );
  }

  /// Whether VideoFrameVR currently owns the clock the device follows.
  late final ReadonlySignal<bool> externalPlaybackActive = computed(
    () => coordinator.isActive(session),
  );

  /// The address to type into VideoFrameVR, given the one it will reach us on.
  ///
  /// Whoever has it can browse and stream the library: VideoFrameVR has nowhere
  /// to enter a password for this kind of server.
  String urlFor(String host) => Uri(
    scheme: 'http',
    host: host,
    port: server.port ?? _settings.videoFrameVrPort.value,
    path: _settings.videoFrameVrAccessCode.value,
  ).toString();

  /// Makes the library's address a new one, so the old one stops working.
  void renewAddress() =>
      _settings.videoFrameVrAccessCode.value = generateXbvrAccessCode();

  Future<void> dispose() async {
    effectDispose();
    // Gives the clock back before anything is torn down, so nothing downstream
    // is left pointing at a disposed session.
    coordinator.unregister(_player);
    _serverKeeper.dispose();
    await _activitySubscription.cancel();
    _link.dispose();
    session.dispose();
    await remote.dispose();
    await server.dispose();
  }
}
