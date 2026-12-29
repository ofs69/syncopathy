import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:signals/signals.dart' show Signal;
import 'package:syncopathy/external_player/external_media_resolver.dart';
import 'package:syncopathy/external_player/external_player_coordinator.dart';
import 'package:syncopathy/external_player/external_player_settings.dart';
import 'package:syncopathy/external_player/playing_from_button.dart';
import 'package:syncopathy/heresphere/heresphere_controller.dart';
import 'package:syncopathy/heresphere/heresphere_server.dart';
import 'package:syncopathy/heresphere/heresphere_setup.dart';
import 'package:syncopathy/heresphere/heresphere_status.dart';
import 'package:syncopathy/external_player/library/media_library_source.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/media_library/media_manager.dart';
import 'package:syncopathy/media_library/media_page.dart';
import 'package:syncopathy/media_library/thumbnail_generator.dart';
import 'package:syncopathy/model/headset_player.dart';
import 'package:syncopathy/model/media_filter_presets_model.dart';
import 'package:syncopathy/model/media_library_settings_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/videoframevr/videoframevr_controller.dart';
import 'package:syncopathy/videoframevr/videoframevr_setup.dart';
import 'package:syncopathy/videoframevr/videoframevr_status.dart';

import 'data_management.dart';
import 'media_actions.dart';

Future<void> initialize(SettingsModel settings) async {
  final mediaSettings = MediaLibrarySettingsModel();
  await mediaSettings.load();
  getIt.registerSingleton<MediaLibrarySettingsModel>(mediaSettings);

  final filterPresets = MediaFilterPresetsModel();
  await filterPresets.load();
  getIt.registerSingleton<MediaFilterPresetsModel>(filterPresets);

  final mediaManager = MediaManager(settings);
  getIt.registerSingleton<MediaManager>(mediaManager);
}

List<SingleChildWidget> providers(
  SettingsModel settings,
  ActivePlaybackSession activeSession,
) {
  final mediaSettings = getIt.get<MediaLibrarySettingsModel>();
  final filterPresets = getIt.get<MediaFilterPresetsModel>();
  final mediaManager = getIt.get<MediaManager>();

  // One for every external player there is, because its whole job is choosing
  // between them.
  final coordinator = ExternalPlayerCoordinator(activeSession);

  // Experimental and inert until the user enables it: constructing it only
  // subscribes it to the settings that decide whether a socket is ever bound.
  final resolver = ExternalMediaResolver.fromService(
    oBox.mediaService,
    idFromMediaUrl: hereSphereIdFromMediaUrl,
  );
  // One library for every player, apart from how its thumbnails are drawn.
  MediaLibrarySource publish({required Signal<bool> decorateThumbnails}) =>
      MediaLibrarySource(
        oBox.mediaService,
        categories: oBox.userCategoryService,
        decorateThumbnails: () => decorateThumbnails.value,
        // The badges the library grid is showing, so the headset's thumbnails
        // carry the same information the cards do rather than a second set
        // configured somewhere else.
        enabledBadgeIds: () => mediaSettings.enabledBadges.value,
        // The library filters the user already saved and named, republished as
        // sections. Registered above, since this branch only runs when the
        // media library does.
        presets: () => filterPresets.presets.value,
        indexedFileSize: (path) =>
            oBox.fastHashCacheService.getByPath(path)?.size,
      );

  final hereSphere = HereSphereController(
    settings,
    publish(decorateThumbnails: settings.hereSphereDecorateThumbnails),
    coordinator: coordinator,
    resolveMedia: (id, resource) =>
        resolver.byId(id) ?? resolver.byMediaUrl(resource),
  );
  getIt.registerSingleton<HereSphereController>(hereSphere);

  // Just as inert until enabled.
  final videoFrameVr = VideoFrameVrController(
    settings,
    publish(decorateThumbnails: settings.videoFrameVrDecorateThumbnails),
    coordinator: coordinator,
    resolveMedia: resolver.byPath,
    media: oBox.mediaService.allMediaFiles,
  );
  getIt.registerSingleton<VideoFrameVrController>(videoFrameVr);

  return [
    Provider.value(value: mediaSettings),
    Provider.value(value: filterPresets),
    Provider.value(value: mediaManager),
    // The library can send a video to this player even while the local
    // session still owns playback. Its capabilities gate the action.
    Provider.value(value: videoFrameVr.session),
  ];
}

Widget mediaPage() => const MediaPage();
int get thumbnailCount => ThumbnailGenerator().queueLength.value;
List<Widget> externalPlayerStatus() {
  final settings = getIt.get<SettingsModel>();
  final hereSphere = getIt.get<HereSphereController>();
  return [
    PlayingFromButton(
      activeSession: getIt.get<ActivePlaybackSession>(),
      coordinator: hereSphere.coordinator,
      players: [
        hereSphereEntry(hereSphere, settings),
        videoFrameVrEntry(getIt.get<VideoFrameVrController>(), settings),
      ],
    ),
  ];
}

Widget vrHeadsetSettings() {
  final settings = getIt.get<SettingsModel>();
  return ExternalPlayerSettings(
    choice: settings.headsetPlayer,
    players: {
      HeadsetPlayer.hereSphere: HereSphereSetup(
        getIt.get<HereSphereController>(),
        settings,
      ),
      HeadsetPlayer.videoFrameVr: VideoFrameVrSetup(
        getIt.get<VideoFrameVrController>(),
        settings,
      ),
    },
  );
}

Widget dataManagement() => const DataManagement();
Widget mediaActions(BuildContext context, MediaFile video, bool isPlaylist) =>
    MediaActionButtons(
      video: video,
      mediaManager: context.read<MediaManager?>(),
      isPlaylist: isPlaylist,
    );
