import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/player/video_player.dart';
import 'package:syncopathy/simple/simple_mode/simple_mode.dart';
import 'package:syncopathy/video_widget.dart';

class FullscreenVideoPage extends StatelessWidget {
  final VideoPlayer player;
  final Signal<bool> showFunscriptGraph;
  final Signal<bool> showSettings;
  final Signal<bool> showControls;
  final bool isEmbeddedPlayerEnabled;

  const FullscreenVideoPage({
    super.key,
    required this.player,
    required this.isEmbeddedPlayerEnabled,
    required this.showFunscriptGraph,
    required this.showSettings,
    required this.showControls,
  });

  @override
  Widget build(BuildContext context) {
    return FullscreenExitScope(
      exitWindow: () async {
        if (!kIsWeb) await SimpleMode.exitFullscreen();
      },
      child: Scaffold(
        backgroundColor: isEmbeddedPlayerEnabled
            ? Colors.black
            : Colors.transparent,
        // No Hero here: the video controls use OverlayPortal-backed
        // Tooltips, and a Hero flight reparents that subtree into the
        // Navigator overlay, tripping an overlay-theater assertion. A plain
        // route transition avoids the crash.
        body: Center(
          child: VideoWidget(
            player: player,
            isFullscreen: true,
            showControls: showControls,
            showFunscriptGraph: showFunscriptGraph,
            showSettings: showSettings,
          ),
        ),
      ),
    );
  }
}

/// One exit path for the fullscreen button, Escape and platform Back.
class FullscreenExitScope extends StatefulWidget {
  const FullscreenExitScope({
    super.key,
    required this.exitWindow,
    required this.child,
  });

  final Future<void> Function() exitWindow;
  final Widget child;

  @override
  State<FullscreenExitScope> createState() => _FullscreenExitScopeState();
}

class _FullscreenExitScopeState extends State<FullscreenExitScope> {
  bool _closing = false;

  Future<void> _exitFullscreen() async {
    if (_closing) return;
    _closing = true;
    try {
      await widget.exitWindow();
    } catch (error, stackTrace) {
      Logger.error('Could not leave fullscreen', error, stackTrace);
    }
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    } else {
      _closing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exitFullscreen();
      },
      child: Focus(
        autofocus: true,
        // Escape is a keyboard exit even while the auto-hiding controls (and
        // their fullscreen toggle) are hidden. As an ancestor Focus it still
        // receives the key when a descendant control holds primary focus.
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            _exitFullscreen();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: widget.child,
      ),
    );
  }
}
