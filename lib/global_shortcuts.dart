import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/simple/simple_mode/simple_mode.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/shortcut_settings.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/video_player.dart';

class TogglePauseIntent extends Intent {
  const TogglePauseIntent();
}

class OpenFilesIntent extends Intent {
  const OpenFilesIntent();
}

class NextTrackIntent extends Intent {
  const NextTrackIntent();
}

class PreviousTrackIntent extends Intent {
  const PreviousTrackIntent();
}

class ToggleHomeModeIntent extends Intent {
  const ToggleHomeModeIntent();
}

class ToggleManualIntent extends Intent {
  const ToggleManualIntent();
}

class StartOrPauseManualIntent extends Intent {
  const StartOrPauseManualIntent();
}

/// Moves the speed and the zone of manual strokes by a number of steps.
class AdjustManualIntent extends Intent {
  const AdjustManualIntent({this.speed = 0, this.zone = 0});

  final int speed;
  final int zone;
}

/// Goes a number of presets on.
class StepManualPresetIntent extends Intent {
  const StepManualPresetIntent(this.by);

  final int by;
}

class GlobalShortcutManager extends ShortcutManager {
  bool _isTextInputFocused() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null) return false;
    final context = focus.context;
    if (context == null) return false;

    bool isEditable = false;
    context.visitAncestorElements((element) {
      if (element.widget is EditableText) {
        isEditable = true;
        return false;
      }
      return true;
    });
    if (isEditable) return true;

    return context.findRenderObject() is RenderEditable;
  }

  @override
  KeyEventResult handleKeypress(BuildContext context, KeyEvent event) {
    if (_isTextInputFocused()) {
      return KeyEventResult.ignored;
    }
    return super.handleKeypress(context, event);
  }
}

class GlobalShortcuts extends StatefulWidget {
  final Widget child;
  const GlobalShortcuts({super.key, required this.child});

  @override
  State<GlobalShortcuts> createState() => _GlobalShortcutsState();
}

class _GlobalShortcutsState extends State<GlobalShortcuts> {
  // Reused across rebuilds; only its `shortcuts` map is reassigned when the
  // custom bindings change, instead of allocating a new manager each build.
  final GlobalShortcutManager _shortcutManager = GlobalShortcutManager();

  @override
  void dispose() {
    _shortcutManager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final videoPlayer = context.read<VideoPlayer>();
    final activeSession = context.read<ActivePlaybackSession>();
    final settingsModel = context.read<SettingsModel>();
    final playerModel = context.read<PlayerModel>();

    return SignalBuilder(
      builder: (context) {
        final customShortcuts = settingsModel.customShortcuts.value;

        ShortcutActivator getActivator(
          AppShortcut shortcut, {
          bool repeats = true,
        }) {
          return (customShortcuts[shortcut.id] ?? shortcut.defaultBinding)
              .toActivator(repeats: repeats);
        }

        _shortcutManager.shortcuts = <ShortcutActivator, Intent>{
          getActivator(ShortcutDefinitions.togglePause):
              const TogglePauseIntent(),
          if (syncopathySimpleMode)
            getActivator(ShortcutDefinitions.openFiles): const OpenFilesIntent()
          else ...{
            getActivator(ShortcutDefinitions.nextTrack):
                const NextTrackIntent(),
            getActivator(ShortcutDefinitions.previousTrack):
                const PreviousTrackIntent(),
          },
          getActivator(ShortcutDefinitions.toggleHomeMode):
              const ToggleHomeModeIntent(),
          // Holding these down must not switch the device back and forth.
          getActivator(ShortcutDefinitions.toggleManual, repeats: false):
              const ToggleManualIntent(),
          getActivator(ShortcutDefinitions.startOrPauseManual, repeats: false):
              const StartOrPauseManualIntent(),
        };

        return Shortcuts.manager(
          manager: _shortcutManager,
          child: Actions(
            actions: <Type, Action<Intent>>{
              if (syncopathySimpleMode)
                OpenFilesIntent: CallbackAction<OpenFilesIntent>(
                  onInvoke: (_) =>
                      SimpleMode.pickAndLoadFiles(context.read<PlayerModel>()),
                ),
              // Aimed at whichever session owns playback, not at the local
              // player: with HereSphere in charge, the pause key was stopping
              // an idle mpv while the headset carried on.
              TogglePauseIntent: CallbackAction<TogglePauseIntent>(
                onInvoke: (intent) {
                  final session = activeSession.value;
                  if (!session.supports(PlaybackCapability.playPause)) {
                    return null;
                  }
                  session.togglePause();
                  return null;
                },
              ),
              // Playlists are a local-player idea, so these stay local — but
              // only while the local player is the one playing. Skipping a
              // hidden playlist under an external session is a silent surprise.
              NextTrackIntent: CallbackAction<NextTrackIntent>(
                onInvoke: (intent) => videoPlayer.ownsPlayback
                    ? videoPlayer.jumpNextPlaylistEntry()
                    : null,
              ),
              PreviousTrackIntent: CallbackAction<PreviousTrackIntent>(
                onInvoke: (intent) => videoPlayer.ownsPlayback
                    ? videoPlayer.jumpPreviousPlaylistEntry()
                    : null,
              ),
              ToggleHomeModeIntent: CallbackAction<ToggleHomeModeIntent>(
                onInvoke: (intent) => settingsModel.homeDeviceEnabled.value =
                    !settingsModel.homeDeviceEnabled.value,
              ),
              ToggleManualIntent: CallbackAction<ToggleManualIntent>(
                onInvoke: (intent) {
                  playerModel.toggleManualControl();
                  return null;
                },
              ),
              StartOrPauseManualIntent:
                  CallbackAction<StartOrPauseManualIntent>(
                    onInvoke: (intent) {
                      playerModel.startOrPauseManual();
                      return null;
                    },
                  ),
            },
            child: widget.child,
          ),
        );
      },
    );
  }
}

/// The keys that steer manual strokes.
///
/// Apart from [GlobalShortcuts] because they are arrow keys, which the app
/// itself uses to move the focus. These have to sit below it to be asked first,
/// and only exist while they have something to steer: under manual control, on
/// the pages that show it.
class ManualShortcuts extends StatefulWidget {
  const ManualShortcuts({super.key, required this.child});

  final Widget child;

  @override
  State<ManualShortcuts> createState() => _ManualShortcutsState();
}

class _ManualShortcutsState extends State<ManualShortcuts> {
  final GlobalShortcutManager _shortcutManager = GlobalShortcutManager();

  static const Map<AppShortcut, Intent> _intents = {
    ShortcutDefinitions.manualFaster: AdjustManualIntent(speed: 1),
    ShortcutDefinitions.manualSlower: AdjustManualIntent(speed: -1),
    ShortcutDefinitions.manualZoneUp: AdjustManualIntent(zone: 1),
    ShortcutDefinitions.manualZoneDown: AdjustManualIntent(zone: -1),
    ShortcutDefinitions.nextManualPreset: StepManualPresetIntent(1),
    ShortcutDefinitions.previousManualPreset: StepManualPresetIntent(-1),
  };

  @override
  void dispose() {
    _shortcutManager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsModel>();
    final manual = settings.manual;

    return SignalBuilder(
      builder: (context) {
        final page = activePageIndex.value;
        final custom = settings.customShortcuts.value;
        final enabled =
            manual.active.value &&
            (page == playerPageIndex || page == manualPageIndex);
        _shortcutManager.shortcuts = {
          if (enabled)
            for (final MapEntry(key: shortcut, value: intent)
                in _intents.entries)
              // Held down, the arrows go on, but presets would race past.
              (custom[shortcut.id] ?? shortcut.defaultBinding).toActivator(
                repeats: intent is AdjustManualIntent,
              ): intent,
        };

        return Shortcuts.manager(
          manager: _shortcutManager,
          child: Actions(
            actions: {
              StepManualPresetIntent: CallbackAction<StepManualPresetIntent>(
                onInvoke: (intent) {
                  manual.presets.step(intent.by);
                  return null;
                },
              ),
              AdjustManualIntent: CallbackAction<AdjustManualIntent>(
                onInvoke: (intent) {
                  manual
                    ..setSpeedPercent(
                      manual.speedPercent.value +
                          intent.speed * ManualControl.step,
                    )
                    ..shiftZone(intent.zone * ManualControl.step);
                  return null;
                },
              ),
            },
            child: widget.child,
          ),
        );
      },
    );
  }
}
