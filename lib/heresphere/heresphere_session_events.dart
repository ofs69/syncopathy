import 'package:syncopathy/external_player/external_playback_session.dart';
import 'package:syncopathy/heresphere/heresphere_event.dart';
import 'package:syncopathy/logging.dart';

/// Feeds HereSphere's playback events into the shared session.
///
/// The one place its event vocabulary meets [ExternalPlaybackSession], which
/// knows no particular player.
extension HereSphereSessionEvents on ExternalPlaybackSession {
  /// Applies a playback event: the prompt half of the protocol.
  void applyEvent(HereSphereEvent event) {
    switch (event.kind) {
      case HereSphereEventKind.open:
        reportOpened(id: event.id, time: event.time);
      case HereSphereEventKind.play:
        reportPlaying(id: event.id, time: event.time, speed: event.speed);
      case HereSphereEventKind.pause:
        reportPaused(time: event.time);
      case HereSphereEventKind.close:
        close();
      case HereSphereEventKind.unknown:
        Logger.warning('HereSphere: ignoring an unrecognised event');
    }
  }
}
