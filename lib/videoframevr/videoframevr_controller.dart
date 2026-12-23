import 'package:signals/signals.dart';
import 'package:syncopathy/external_player/deovr_remote_client.dart';
import 'package:syncopathy/external_player/deovr_remote_protocol.dart';
import 'package:syncopathy/external_player/deovr_session_link.dart';
import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';

/// What to call the player in the log and wherever the user is told who is
/// playing.
const String videoFrameVrName = 'VideoFrameVR';

/// Follows VideoFrameVR, a VR video player for the Steam Frame and Linux.
///
/// It implements DeoVR's remote control and nothing else Syncopathy could use,
/// so that one connection is the whole integration: VideoFrameVR listens,
/// Syncopathy dials out, follows its clock and, if allowed, steers it. It plays
/// its own files, which makes the file name the only link to the library.
class VideoFrameVrController with EffectDispose {
  final ExternalPlayerCoordinator _coordinator;

  final DeoVrRemoteClient remote = DeoVrRemoteClient(
    playerName: videoFrameVrName,
  );
  final ExternalPlaybackSession session;

  late final DeoVrSessionLink _link;

  /// VideoFrameVR as the coordinator sees it.
  late final ExternalPlayer _player;

  /// [library] is watched so that a video opened before the library had loaded
  /// is matched once it has.
  ///
  /// VideoFrameVR's port is fixed, so [port] is not a setting. It is a
  /// parameter for tests, which cannot count on that port being free.
  VideoFrameVrController(
    SettingsModel settings, {
    required ExternalPlayerCoordinator coordinator,
    required MediaFile? Function(String? resource) resolveMedia,
    required ReadonlySignal<List<MediaFile>> library,
    int port = deoVrRemoteDefaultPort,
  }) : _coordinator = coordinator,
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
      mayDrive: settings.videoFrameVrEnabled,
      reachable: remote.healthy,
    );

    effectAdd([
      effect(() {
        final host = settings.videoFrameVrHost.value.trim();
        final wanted = settings.videoFrameVrEnabled.value && host.isNotEmpty;
        untracked(() {
          if (wanted) {
            remote.start(host: host, port: port);
          } else {
            remote.stop();
            // Nothing is watching any more, so anything still open is stale.
            session.close();
          }
        });
      }),
      effect(() {
        final allowed = settings.videoFrameVrAllowRemoteControl.value;
        untracked(() => _link.allowCommands(allowed));
      }),
      effect(() {
        library.value;
        session.noteLibraryChanged();
      }),
    ]);
    _coordinator.register(_player);
  }

  /// Whether VideoFrameVR currently owns the clock the device follows.
  late final ReadonlySignal<bool> externalPlaybackActive = computed(
    () => _coordinator.isActive(session),
  );

  Future<void> dispose() async {
    effectDispose();
    // Gives the clock back before anything is torn down, so nothing downstream
    // is left pointing at a disposed session.
    _coordinator.unregister(_player);
    _link.dispose();
    session.dispose();
    await remote.dispose();
  }
}
