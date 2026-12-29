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
import 'package:syncopathy/player/shared_motion_settings.dart';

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

/// Depth is relative to the configured range. Only show a second pair of
/// numbers when it explains a difference in travel.
String? manualTravelLabel(SettingsModel settings) {
  final stroke = settings.manualStroke.value;
  final min = settings.min.value;
  final max = settings.max.value;
  final low = ManualStroke.devicePosition(stroke.low, min, max);
  final high = ManualStroke.devicePosition(stroke.high, min, max);
  if (settings.manual.zone.value == (low: low, high: high)) return null;
  return 'Device travel $low–$high%';
}

String manualRhythm(SettingsModel settings, {bool compact = false}) {
  final stroke = settings.manualStroke.value;
  final speed = ManualControl.speedAt(settings.manual.speedPercent.value);
  final count = stroke.strokesPerMinute.round();
  final rate = compact ? '$count/min' : '$count strokes/min';
  return switch (stroke.limitingFactor(speed)) {
    ManualSpeedLimit.slew => '$rate · Slew limit',
    ManualSpeedLimit.motor => '$rate · Motor limit',
    null => '$count strokes/min',
  };
}

class ManualMotionSettingsButton extends StatelessWidget {
  const ManualMotionSettingsButton({super.key, this.inPanel = false});

  final bool inPanel;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return Tooltip(
      message: 'Edit stroke range, slew rate limit and direction',
      child: TextButton.icon(
        // Keep the sliders still when the travel readout changes.
        style: inPanel
            ? TextButton.styleFrom(
                minimumSize: const Size(176, 48),
                padding: EdgeInsets.zero,
              )
            : null,
        icon: const Icon(Icons.tune, size: 18),
        label: inPanel
            ? SignalBuilder(
                builder: (_) =>
                    Text(manualTravelLabel(settings) ?? 'Device limits'),
              )
            : const Text('Device limits'),
        onPressed: () {
          final model = context.read<PlayerModel>();
          showDialog<void>(
            context: context,
            builder: (context) => _SharedMotionDialog(
              settings: settings,
              onPause: model.pauseManual,
            ),
          );
        },
      ),
    );
  }
}

class _SharedMotionDialog extends StatelessWidget {
  const _SharedMotionDialog({required this.settings, required this.onPause});

  final SettingsModel settings;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 540;
    return AlertDialog(
      title: const Text('Device limits'),
      scrollable: true,
      insetPadding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: short ? 8 : 16,
      ),
      titlePadding: short ? const EdgeInsets.fromLTRB(16, 12, 16, 0) : null,
      contentPadding: short
          ? const EdgeInsets.fromLTRB(16, 4, 16, 0)
          : const EdgeInsets.fromLTRB(24, 8, 24, 8),
      actionsPadding: short ? const EdgeInsets.fromLTRB(8, 0, 8, 8) : null,
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Applies immediately to manual control and script playback.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            SizedBox(height: short ? 8 : 16),
            Text(
              'Stroke Range',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            StrokeRangeEditor(settings: settings),
            const SizedBox(height: 8),
            SlewRateEditor(settings: settings, compact: true),
            InvertEditor(settings: settings, compact: true),
          ],
        ),
      ),
      actions: [
        SignalBuilder(
          builder: (context) =>
              settings.manual.moving.value &&
                  settings.deviceDriver.value == DeviceDriver.manual
              ? FilledButton.icon(
                  onPressed: onPause,
                  icon: const Icon(Icons.pause),
                  label: const Text('Pause'),
                )
              : const SizedBox.shrink(),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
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
    final settings = context.read<SettingsModel>();
    final manual = settings.manual;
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
                            '$low–$high%',
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(manualRhythm(settings, compact: true)),
                      const ManualMotionSettingsButton(inPanel: true),
                      if (!model.deviceConnected.value)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'No device connected',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const ManualRunButton(),
                          if (showDetailsButton)
                            IconButton(
                              icon: const Icon(Icons.arrow_forward),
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
