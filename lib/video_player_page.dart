import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/helper/switcher_fade.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/simple/file_status.dart';
import 'package:syncopathy/video_widget.dart';

class VideoPlayerPage extends SignalStatefulWidget {
  const VideoPlayerPage({super.key});

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage>
    with AutomaticKeepAliveClientMixin, EffectDispose {
  @override
  bool get wantKeepAlive => true;

  final Signal<bool> _showSettings = signal(false);
  final Signal<bool> _showControls = signal(true);

  @override
  void dispose() {
    effectDispose();
    _showSettings.dispose();
    _showControls.dispose();
    // Fire-and-forget: dispose() must stay synchronous, and awaiting across the
    // teardown gap risks the chrome reset being dropped.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Widget _overlayCard({required Key key, required List<Widget> children}) {
    return Center(
      key: key,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(24),
        ),
        padding: const EdgeInsets.all(24.0),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final player = context.read<VideoPlayer>();
    final playerModel = context.read<PlayerModel>();
    final settingsModel = context.read<SettingsModel>();
    // Simple Mode can play a video by itself indefinitely. A missing or
    // invalid script does not mean another playlist entry is loading.
    final hasMedia = syncopathySimpleMode
        ? player.currentMedia.value != null
        : playerModel.currentlyOpen.value != null;
    final inPlaylistTransition =
        !syncopathySimpleMode &&
        !hasMedia &&
        player.currentPlaylist.value.entries.isNotEmpty;

    // Under manual control the player has a purpose without any media, and the
    // cards about missing media would only be in the way of the panel.
    final manual = settingsModel.manual.active.value;

    return Stack(
      children: [
        // No Hero: the controls' OverlayPortal-backed Tooltips can't survive a
        // Hero flight into the Navigator overlay (it asserts on the overlay
        // theater size). Fullscreen uses a plain route transition instead.
        VideoWidget(
          player: player,
          isFullscreen: false,
          showControls: _showControls,
          showFunscriptGraph: settingsModel.funscriptGraphEnabled,
          showSettings: _showSettings,
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          transitionBuilder: switcherFade,
          child: hasMedia || manual
              ? null
              : syncopathySimpleMode
              ? const SimpleEmptyPlayer()
              : inPlaylistTransition
              ? _overlayCard(
                  key: const ValueKey('transition_overlay'),
                  children: const [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Loading next…'),
                  ],
                )
              : _overlayCard(
                  key: const ValueKey('empty_overlay'),
                  children: [
                    const Icon(
                      Icons.movie_outlined,
                      size: 48,
                      color: Colors.white70,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Nothing playing',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Pick something from your library to begin.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: playerModel.takeManualControl,
                      icon: const Icon(Icons.swipe_vertical),
                      label: const Text('Control manually'),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
