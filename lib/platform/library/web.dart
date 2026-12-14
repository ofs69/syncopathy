import 'package:material_ui/material_ui.dart';
import 'package:provider/single_child_widget.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/platform/playback_media/playback_media.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/video_player.dart';

// The app shell shares its navigation and settings across platforms. On web
// only the player, general settings and help are available.
Future<void> initialize(SettingsModel settings) =>
    throw UnsupportedError('The media library requires a native build.');

List<SingleChildWidget> providers(
  SettingsModel settings,
  ActivePlaybackSession activeSession,
  VideoPlayer videoPlayer,
) => const [];

Widget mediaPage() => const SizedBox.shrink();
int get thumbnailCount => 0;
Widget hereSphereStatus() => const SizedBox.shrink();
Widget hereSphereSettings() => const SizedBox.shrink();
Widget dataManagement() => const SizedBox.shrink();
Widget mediaActions(BuildContext context, MediaFile video, bool isPlaylist) =>
    const SizedBox.shrink();
