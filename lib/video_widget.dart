import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/fullscreen_video_page.dart';
import 'package:syncopathy/helper/constants.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/helper/extensions.dart';
import 'package:syncopathy/helper/throttler.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/manual_controls.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/script_player_settings.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/scrolling_graph.dart';
import 'package:syncopathy/simple/file_status.dart';
import 'package:syncopathy/simple/simple_mode/simple_mode.dart';
import 'package:syncopathy/video_controls.dart';
import 'package:syncopathy/settings_overlay.dart';
import 'package:syncopathy/web/player_layout.dart';

class VideoWidget extends StatefulWidget {
  final VideoPlayer player;
  final Signal<bool> showFunscriptGraph;
  final Signal<bool> showSettings;
  final Signal<bool> showControls;
  final bool isFullscreen;

  const VideoWidget({
    super.key,
    required this.player,
    required this.isFullscreen,
    required this.showFunscriptGraph,
    required this.showSettings,
    required this.showControls,
  });

  @override
  State<VideoWidget> createState() => _VideoWidgetState();
}

class _VideoWidgetState extends State<VideoWidget> with EffectDispose {
  static const Duration _controlsHideDelay = Duration(seconds: 3);

  Timer? _hideControlsTimer;
  // Pointer move/hover fire rapidly; throttle restarting the (allocating) hide
  // timer instead of cancelling+recreating one per event. The 3s hide window
  // makes ~250ms of imprecision invisible.
  final Throttler _controlsThrottle = Throttler(milliseconds: 250);

  @override
  void initState() {
    super.initState();
    _startHideControlsTimer();
    final player = getIt.get<VideoPlayer>();
    effectAdd([
      effect(() {
        final path = player.loadedPath.value;
        if (path.trim() == "") {
          widget.showSettings.value = false;
        }
      }),
      _showManualChangesEffect(context.read<SettingsModel>()),
    ]);
  }

  /// Brings the panel up when a shortcut changes something on it, which would
  /// otherwise go unseen over a playing video.
  VoidCallback _showManualChangesEffect(SettingsModel settings) {
    var first = true;
    return effect(() {
      settings.manual.source.value;
      settings.manual.moving.value;
      settings.manual.settings.value;
      settings.manual.presets.activeId.value;
      if (!first) untracked(_onPointerActivity);
      first = false;
    });
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    _controlsThrottle.dispose();
    effectDispose();
    super.dispose();
  }

  void _startHideControlsTimer() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(_controlsHideDelay, () {
      if (mounted) {
        widget.showControls.value = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final settings = context.watch<SettingsModel>();
    final playerModel = context.watch<PlayerModel>();
    final activeSession = context.read<ActivePlaybackSession>();

    return Material(
      child: SignalBuilder(
        builder: (context) {
          final manual = settings.manual.active.value;
          final showControls =
              widget.showControls.value ||
              widget.showSettings.value ||
              !settings.embeddedVideoPlayer.value ||
              // There is no video to clear the view of.
              (manual && player.currentMedia.value == null);
          final showSettings = widget.showSettings.value;
          final empty =
              syncopathySimpleMode &&
              player.currentMedia.value == null &&
              !manual;
          final expanded =
              widget.isFullscreen || WebPlayerLayout.isExpanded(context);
          final videoSurface = widget.player.buildVideoSurface();

          // Read the dimensions here so the signal builder tracks them even
          // when playback starts without another pointer or controls event.
          final width = player.videoWidth.value ?? 0;
          final height = player.videoHeight.value ?? 0;
          return LayoutBuilder(
            builder: (context, constraints) {
              final display = width > 0 && height > 0
                  ? applyBoxFit(
                      BoxFit.contain,
                      Size(width.toDouble(), height.toDouble()),
                      constraints.biggest,
                    ).destination
                  : constraints.biggest;

              return GestureDetector(
                // Touch has no hover/move to reveal controls, so a tap toggles
                // them. Taps that land on an actual control lose the gesture
                // arena to that control, so this only fires on the video area.
                onTap: _onToggleControls,
                child: Listener(
                  onPointerMove: (_) => _onPointerActivity(),
                  child: MouseRegion(
                    cursor: showControls
                        ? MouseCursor.defer
                        : SystemMouseCursors.none,
                    onExit: (_) => widget.showControls.value = false,
                    onHover: (_) => _onPointerActivity(),
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Stack(
                          children: [
                            if (videoSurface != null)
                              _videoContainer(videoSurface, display),
                            // Desktop fullscreen has its own route, so it
                            // doesn't inherit VideoPlayerPage's empty state.
                            if (empty && widget.isFullscreen)
                              const SimpleEmptyPlayer(),
                            if (empty && expanded)
                              Align(
                                alignment: Alignment.topRight,
                                child: IconButton(
                                  icon: const Icon(Icons.fullscreen_exit),
                                  tooltip: kIsWeb
                                      ? 'Exit expanded view'
                                      : 'Exit fullscreen',
                                  onPressed: () => _onFullscreenToggle(
                                    context,
                                    player,
                                    settings,
                                  ),
                                ),
                              ),
                            if (!empty)
                              Align(
                                alignment: AlignmentGeometry.bottomCenter,
                                child: _buildOverlayColumn(
                                  context,
                                  player,
                                  activeSession,
                                  playerModel,
                                  settings,
                                  showSettings: showSettings,
                                  showControls: showControls,
                                  showManualPanel: manual && !showSettings,
                                  expanded: expanded,
                                  displayWidth: display.width,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// Reveal the controls and (throttled) restart the auto-hide countdown.
  void _onPointerActivity() {
    widget.showControls.value = true;
    _controlsThrottle.run(_startHideControlsTimer);
  }

  /// Tap toggles the controls — the touch equivalent of hover, since a tap
  /// produces no hover/move event to reveal them.
  void _onToggleControls() {
    if (widget.showControls.value) {
      _hideControlsTimer?.cancel();
      widget.showControls.value = false;
    } else {
      _onPointerActivity();
    }
  }

  Widget _buildOverlayColumn(
    BuildContext context,
    VideoPlayer player,
    ActivePlaybackSession activeSession,
    PlayerModel playerModel,
    SettingsModel settings, {
    required bool showSettings,
    required bool showControls,
    required bool showManualPanel,
    required bool expanded,
    required double displayWidth,
  }) {
    return Column(
      children: [
        Expanded(
          flex: 10,
          child: Stack(
            fit: StackFit.expand,
            children: [
              SettingsOverlay(
                showSettings: showSettings,
                child: ScriptPlayerSettings(),
              ),
              if (showManualPanel)
                Align(
                  alignment: Alignment.centerRight,
                  child: _fading(
                    visible: showControls,
                    // Keep the panel's accessible hints without covering the video.
                    child: TooltipVisibility(
                      visible: false,
                      child: ManualPanel(showDetailsButton: !expanded),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // A SignalBuilder rather than a plain read: this column is built from
        // inside a LayoutBuilder callback, which runs during layout rather than
        // during this element's build, so implicit tracking would not see it.
        SignalBuilder(
          builder: (context) => widget.showFunscriptGraph.value
              ? ConstrainedBox(
                  // Height is a single clamped value rather than a
                  // fixed-fraction SizedBox fighting a min/max ConstrainedBox;
                  // width stays bounded to the (possibly pillarboxed) video.
                  constraints: BoxConstraints(maxWidth: displayWidth),
                  child: SizedBox(
                    height: (MediaQuery.sizeOf(context).height * 0.15).clamp(
                      50.0,
                      150.0,
                    ),
                    child: _funscriptGraph(
                      playerModel.currentlyOpen,
                      // The graph scrolls on the clock that is actually
                      // running, which under an external session is not the
                      // local player's.
                      activeSession.session.value,
                      settings,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        _fading(
          visible: showControls,
          child: VideoControls(
            showFunscriptGraph: widget.showFunscriptGraph,
            showSettings: widget.showSettings,
            onFullscreenToggle: () =>
                _onFullscreenToggle(context, player, settings),
          ),
        ),
      ],
    );
  }

  /// Hides [child] only from sight and the mouse: a screen reader still finds
  /// and operates it.
  Widget _fading({required bool visible, required Widget child}) =>
      AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 200),
        alwaysIncludeSemantics: true,
        child: _PointerTransparent(transparent: !visible, child: child),
      );

  Future<void> _onFullscreenToggle(
    BuildContext context,
    VideoPlayer player,
    SettingsModel settings,
  ) async {
    if (kIsWeb) {
      const TogglePlayerFullscreen().dispatch(context);
    } else if (widget.isFullscreen) {
      await Navigator.of(context).maybePop();
    } else {
      await SimpleMode.enterFullscreen();
      if (!context.mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => FullscreenVideoPage(
            player: player,
            isEmbeddedPlayerEnabled: settings.embeddedVideoPlayer.value,
            showControls: widget.showControls,
            showFunscriptGraph: widget.showFunscriptGraph,
            showSettings: widget.showSettings,
          ),
        ),
      );
    }
  }

  Widget _funscriptGraph(
    ReadonlySignal<MediaFunscript?> currentlyOpen,
    PlaybackSession session,
    SettingsModel settings,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8.0, 0.0, 8.0, 0.0),
      decoration: stdBoxShadow(),
      child: settings.manual.active.value
          ? GraphZoom(
              viewDuration: settings.funscriptGraphViewDuration,
              child: ManualGraph(
                manual: settings.manual,
                stroke: settings.manualStroke,
                strokeRange: settings.minMaxRange,
                viewDuration: settings.funscriptGraphViewDuration,
              ),
            )
          : ScrollingGraph(
              currentlyOpen: currentlyOpen,
              videoPosition: session.smoothPosition,
              viewDuration: settings.funscriptGraphViewDuration,
              playbackRate: session.playbackSpeed,
              strokeRange: settings.minMaxRange,
              handover: settings.manual.trace.handover,
            ),
    );
  }

  Widget _videoContainer(Widget surface, Size display) {
    return Stack(
      children: [
        Center(
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlphaF(0.5),
                  spreadRadius: 5,
                  blurRadius: 7,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            // Keep the surface mounted when metadata arrives. Inserting a
            // new parent here detaches the HTML video and pauses playback.
            child: SizedBox.fromSize(size: display, child: surface),
          ),
        ),
      ],
    );
  }
}

/// Lets pointer events pass through its child while [transparent], without
/// touching semantics. [IgnorePointer] would also block the child's semantic
/// actions, leaving a screen reader with buttons it cannot press.
class _PointerTransparent extends SingleChildRenderObjectWidget {
  const _PointerTransparent({required this.transparent, super.child});

  final bool transparent;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPointerTransparent(transparent);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPointerTransparent renderObject,
  ) {
    renderObject.transparent = transparent;
  }
}

class _RenderPointerTransparent extends RenderProxyBox {
  _RenderPointerTransparent(this.transparent);

  bool transparent;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      !transparent && super.hitTest(result, position: position);
}
