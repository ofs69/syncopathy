import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/constants.dart';
import 'package:syncopathy/helper/extensions.dart';
import 'package:syncopathy/manual_presets_card.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/shortcut_settings.dart';

/// Asks the home page to show the Manual tab.
class OpenManualTab extends Notification {
  const OpenManualTab();
}

/// The key [shortcut] is on, for tooltips and hints.
String shortcutKey(SettingsModel settings, AppShortcut shortcut) =>
    (settings.customShortcuts.value[shortcut.id] ?? shortcut.defaultBinding)
        .toString();

/// Chooses whether the script or the user moves the device.
class MotionSourceSwitch extends StatelessWidget {
  const MotionSourceSwitch({super.key, this.compact = false});

  /// A single button that turns manual control on and off, where there is no
  /// room to name both sources.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final model = context.read<PlayerModel>();
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) {
        final active = model.manual.active.value;
        final key = shortcutKey(settings, ShortcutDefinitions.toggleManual);
        final tooltip = active
            ? 'Return to the script ($key)'
            : 'Take manual control ($key)';
        if (compact) {
          return IconButton(
            isSelected: active,
            icon: const Icon(Icons.swipe_vertical_outlined),
            selectedIcon: const Icon(Icons.swipe_vertical),
            tooltip: tooltip,
            onPressed: model.toggleManualControl,
          );
        }
        return SegmentedButton<MotionSource>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            side: BorderSide(color: Colors.white.withAlphaF(0.2)),
          ),
          segments: [
            ButtonSegment(
              value: MotionSource.script,
              icon: const Icon(Icons.show_chart, semanticLabel: 'Script'),
              tooltip: active ? tooltip : 'The script is in control',
            ),
            ButtonSegment(
              value: MotionSource.manual,
              icon: const Icon(Icons.swipe_vertical, semanticLabel: 'Manual'),
              tooltip: active ? 'You are in control' : tooltip,
            ),
          ],
          selected: {model.manual.source.value},
          onSelectionChanged: (selection) =>
              selection.single == MotionSource.manual
              ? model.takeManualControl()
              : model.returnToScript(),
        );
      },
    );
  }
}

/// Shows on every tab that the user, and not the script, has the device, and
/// gives it back.
class ManualChip extends StatelessWidget {
  const ManualChip({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.read<PlayerModel>();
    return SignalBuilder(
      builder: (context) => model.manual.active.value
          ? IconButton(
              // The green of the Home button beside it when that is on.
              icon: Icon(Icons.swipe_vertical, color: successColor),
              tooltip: 'Manual control is on. Tap to return to the script.',
              onPressed: model.returnToScript,
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Starts and pauses the strokes, which only show in the graph while no device
/// is connected.
class ManualRunButton extends StatelessWidget {
  const ManualRunButton({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.read<PlayerModel>();
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) {
        final connected = model.deviceConnected.value;
        final driving = settings.deviceDriver.value == DeviceDriver.manual;
        final running = driving && model.manual.moving.value;
        final key = shortcutKey(
          settings,
          ShortcutDefinitions.startOrPauseManual,
        );
        final what = connected ? 'the device' : 'the strokes';
        return Tooltip(
          message: running
              ? 'Pause $what ($key)'
              : connected
              ? 'Start moving the device ($key)'
              : 'Start without a device ($key)',
          child: FilledButton.icon(
            icon: Icon(running ? Icons.pause : Icons.play_arrow),
            label: Text(running ? 'Pause' : 'Start'),
            onPressed: running ? model.pauseManual : model.startManual,
          ),
        );
      },
    );
  }
}

/// Names a slider for screen readers, which it has no way to do itself.
class NamedSlider extends StatelessWidget {
  const NamedSlider({super.key, required this.name, required this.child});

  final String name;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(label: name, child: child),
  );
}

class ManualSpeedSlider extends StatelessWidget {
  const ManualSpeedSlider({super.key});

  @override
  Widget build(BuildContext context) {
    final manual = context.read<SettingsModel>().manual;
    return SignalBuilder(
      builder: (context) => NamedSlider(
        name: 'Speed',
        child: Slider(
          value: manual.speedPercent.value.toDouble(),
          max: 100,
          onChanged: (value) => manual.setSpeedPercent(value.round()),
        ),
      ),
    );
  }
}

class ManualZoneSlider extends StatelessWidget {
  const ManualZoneSlider({super.key, this.showLabels = false});

  /// Shows the values above the thumbs while they are dragged. Not for a
  /// slider turned upright, which would turn them as well.
  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    final manual = context.read<SettingsModel>().manual;
    return SignalBuilder(
      builder: (context) {
        final (:low, :high) = manual.zone.value;
        return Semantics(
          label: 'Depth',
          child: RangeSlider(
            values: RangeValues(low.toDouble(), high.toDouble()),
            max: 100,
            divisions: 100,
            labels: showLabels ? RangeLabels('$low', '$high') : null,
            onChanged: (values) =>
                manual.setZone(values.start.round(), values.end.round()),
          ),
        );
      },
    );
  }
}

/// The quick version of manual control, docked beside the video: speed, depth
/// and a way to stop. Upright, because that is the way the device moves.
class ManualPanel extends StatelessWidget {
  const ManualPanel({super.key, required this.showDetailsButton});

  /// Whether the Manual tab can be reached from here, which it cannot while the
  /// player covers the navigation.
  final bool showDetailsButton;

  static const double _sliderLength = 190;
  static const double _columnWidth = 72;

  @override
  Widget build(BuildContext context) {
    final manual = context.read<SettingsModel>().manual;
    final model = context.read<PlayerModel>();
    return GestureDetector(
      // A tap beside a control is not a tap on the video.
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () {},
      child: Padding(
        padding: const EdgeInsets.all(12),
        // Shrinks as a whole in a low window rather than lose its button.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.grey.shade900.withAlphaF(0.85),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: Colors.white.withAlphaF(0.2)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SignalBuilder(
                builder: (context) {
                  final (:low, :high) = manual.zone.value;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const ManualPresetPicker(width: 2 * _columnWidth),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _upright(
                            'Speed',
                            const ManualSpeedSlider(),
                            '${manual.speedPercent.value}%',
                          ),
                          _upright(
                            'Depth',
                            const ManualZoneSlider(),
                            '$low–$high',
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const ManualRhythm(),
                      if (!model.deviceConnected.value)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'No device connected',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const ManualRunButton(),
                          if (showDetailsButton)
                            IconButton(
                              icon: const Icon(Icons.tune),
                              tooltip: 'More manual settings',
                              onPressed: () =>
                                  const OpenManualTab().dispatch(context),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _upright(String label, Widget slider, String value) => SizedBox(
    width: _columnWidth,
    child: Column(
      children: [
        Text(label),
        SizedBox(
          height: _sliderLength,
          // Turned so that right, which is more, becomes up.
          child: RotatedBox(quarterTurns: 3, child: slider),
        ),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    ),
  );
}

/// How many strokes a minute the settings come to.
class ManualRhythm extends StatelessWidget {
  const ManualRhythm({super.key, this.style});

  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) => Text(
        '${settings.manualStroke.value.strokesPerMinute.round()} strokes/min',
        style: style,
      ),
    );
  }
}
