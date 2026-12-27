import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/focus_numeric_input.dart';
import 'package:syncopathy/manual_controls.dart';
import 'package:syncopathy/manual_presets_card.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/shortcut_settings.dart';
import 'package:syncopathy/scrolling_graph.dart';

/// Everything about manual control in one place. The panel beside the video
/// works on the same state, so the two always agree.
class ManualPage extends StatelessWidget {
  const ManualPage({super.key});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 600;
    final gap = narrow ? 12.0 : 20.0;
    final cards = [
      const _StrokesCard(),
      const _ShapeCard(),
      const _VariationCard(),
      const _SwitchingCard(),
    ];
    return SingleChildScrollView(
      padding: EdgeInsets.all(narrow ? 12 : 24),
      child: Column(
        children: [
          const SizedBox(width: double.infinity, child: _StatusCard()),
          SizedBox(height: gap),
          const _GraphCard(),
          SizedBox(height: gap),
          const SizedBox(
            width: double.infinity,
            child: _Card(
              title: 'Presets',
              action: ManualPresetActions(),
              children: [ManualPresetChips()],
            ),
          ),
          SizedBox(height: gap),
          MasonryGridView.count(
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            crossAxisCount: (size.width / 500).clamp(1, 3).toInt(),
            itemCount: cards.length,
            mainAxisSpacing: gap,
            crossAxisSpacing: gap,
            itemBuilder: (context, index) => cards[index],
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    this.subtitle,
    this.action,
    required this.children,
  });

  final String title;
  final String? subtitle;
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
                ?action,
              ],
            ),
            if (subtitle case final subtitle?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Who has the device, and the way to change that.
class _StatusCard extends StatelessWidget {
  const _StatusCard();

  static (IconData, String, String) _status(
    PlayerModel model,
    SettingsModel settings,
  ) {
    final driver = settings.deviceDriver.value;
    if (!model.deviceConnected.value) {
      return driver == DeviceDriver.manual && model.manual.moving.value
          ? (
              Icons.swipe_vertical,
              'Running without a device',
              'One that connects now stands still until you start it.',
            )
          : (
              Icons.link_off,
              'No device connected',
              'You can still start, and watch the strokes in the graph.',
            );
    }
    return switch (driver) {
      DeviceDriver.home => (
        Icons.home,
        'Parked by Home Mode',
        'Start manual control to release it, or tap the home button.',
      ),
      DeviceDriver.manual when model.manual.running.value => (
        Icons.swipe_vertical,
        'You are in control',
        'The video plays on by itself.',
      ),
      DeviceDriver.manual => (
        Icons.pause_circle_outline,
        'Manual control is ready',
        'The device stands still until you start it.',
      ),
      DeviceDriver.script when model.currentlyOpen.value == null => (
        Icons.show_chart,
        'No script is open',
        'You can control the device manually without one.',
      ),
      DeviceDriver.script => (
        Icons.show_chart,
        'The script is in control',
        'Take over at any time. The device carries on without stopping.',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final model = context.read<PlayerModel>();
    final settings = context.read<SettingsModel>();
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SignalBuilder(
          builder: (context) {
            final (icon, title, detail) = _status(model, settings);
            return Wrap(
              spacing: 24,
              runSpacing: 16,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 32,
                      color: model.manual.active.value
                          ? theme.colorScheme.primary
                          : null,
                    ),
                    const SizedBox(width: 16),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: theme.textTheme.titleLarge),
                          Text(detail),
                        ],
                      ),
                    ),
                  ],
                ),
                const Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [MotionSourceSwitch(), ManualRunButton()],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The strokes as the settings below shape them, moving along while they are
/// made. The graph over the video is out of sight on this tab.
class _GraphCard extends StatelessWidget {
  const _GraphCard();

  static const double _height = 130;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
        child: Column(
          children: [
            SizedBox(
              height: _height,
              child: ManualGraph(
                manual: settings.manual,
                stroke: settings.manualStroke,
                strokeRange: settings.minMaxRange,
                viewDuration: settings.funscriptGraphViewDuration,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'The fainter part is what comes next with the settings below.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _StrokesCard extends StatelessWidget {
  const _StrokesCard();

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsModel>();
    final manual = settings.manual;
    return _Card(
      title: 'Strokes',
      action: const ManualMotionSettingsButton(),
      children: [
        SignalBuilder(
          builder: (context) => _ValueRow(
            icon: Icons.speed,
            title: 'Speed',
            subtitle: manualRhythm(settings),
            slider: const ManualSpeedSlider(),
            fields: [
              FocusNumericInput(
                label: '%',
                value: manual.speedPercent.value.toDouble(),
                min: 0,
                max: 100,
                onChanged: (value) => manual.setSpeedPercent(value.round()),
              ),
            ],
          ),
        ),
        SignalBuilder(
          builder: (context) {
            final (:low, :high) = manual.zone.value;
            return _ValueRow(
              icon: Icons.height,
              title: 'Depth',
              subtitle: manualTravelLabel(settings),
              slider: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  valueIndicatorColor: Theme.of(context).colorScheme.primary,
                ),
                child: const ManualZoneSlider(showLabels: true),
              ),
              below: Row(
                children: [
                  Expanded(
                    child: FocusNumericInput(
                      label: 'Min',
                      value: low.toDouble(),
                      min: 0,
                      max: 100,
                      onChanged: (value) =>
                          manual.setZone(value.round(), manual.zone.value.high),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: FocusNumericInput(
                      label: 'Max',
                      value: high.toDouble(),
                      min: 0,
                      max: 100,
                      onChanged: (value) =>
                          manual.setZone(manual.zone.value.low, value.round()),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ShapeCard extends StatelessWidget {
  const _ShapeCard();

  static String _balanceText(int balance) => balance == 0
      ? 'Up and down take the same time.'
      : 'The way ${balance > 0 ? 'up' : 'down'} is slower: '
            '${50 + balance.abs() ~/ 2}% of the time.';

  static String _holdText(int ms) =>
      ms == 0 ? 'No rest.' : 'Rests for ${(ms / 1000).toStringAsFixed(2)} s.';

  @override
  Widget build(BuildContext context) {
    final manual = context.read<SettingsModel>().manual;
    return _Card(
      title: 'Shape',
      action: TextButton(
        onPressed: manual.resetShape,
        child: const Text('Reset'),
      ),
      children: [
        SignalBuilder(
          builder: (context) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.rounded_corner, size: 20),
            title: const Text('Smooth reversals'),
            subtitle: const Text('Ease into and out of each turn.'),
            value: manual.smoothReversals.value,
            onChanged: (value) => manual.smoothReversals.value = value,
          ),
        ),
        _ShapeSlider(
          icon: Icons.balance,
          title: 'Up and down balance',
          value: manual.balance,
          describe: _balanceText,
          min: -ManualControl.maxBalance,
          max: ManualControl.maxBalance,
          step: 5,
        ),
        _ShapeSlider(
          icon: Icons.vertical_align_top,
          title: 'Rest at the top',
          value: manual.holdHighMs,
          describe: _holdText,
          max: ManualControl.maxHoldMs,
          step: 50,
        ),
        _ShapeSlider(
          icon: Icons.vertical_align_bottom,
          title: 'Rest at the bottom',
          value: manual.holdLowMs,
          describe: _holdText,
          max: ManualControl.maxHoldMs,
          step: 50,
        ),
      ],
    );
  }
}

class _VariationCard extends StatelessWidget {
  const _VariationCard();

  @override
  Widget build(BuildContext context) {
    final manual = context.read<SettingsModel>().manual;
    return _Card(
      title: 'Variation',
      subtitle:
          'Gradual changes over several strokes. Each slider goes to '
          '${ManualControl.maxVariationPercent}%.',
      action: TextButton(
        onPressed: manual.resetVariation,
        child: const Text('Reset'),
      ),
      children: [
        _ShapeSlider(
          icon: Icons.expand,
          title: 'Length',
          variationName: 'Length variation',
          value: manual.lengthVariation,
          describe: (value) {
            if (value == 0) return 'All the same length.';
            final (:low, :high) = manual.zone.value;
            final width = high - low;
            final shortfall = ManualStroke.maxShortfall(width, value / 100);
            if (shortfall == 0) return 'Increase depth to vary length.';
            return 'Up to ${(100 * shortfall / width).round()}% shorter.';
          },
        ),
        _ShapeSlider(
          icon: Icons.waves,
          title: 'Pace',
          variationName: 'Pace variation',
          value: manual.paceVariation,
          describe: (value) => value == 0
              ? 'A steady pace.'
              : 'Up to ${(value * ManualStroke.maxPaceChange).round()}% '
                    'slower or faster.',
        ),
        _ShapeSlider(
          icon: Icons.balance,
          title: 'Balance',
          variationName: 'Balance variation',
          value: manual.balanceVariation,
          describe: (value) {
            if (value == 0) return 'The same every time.';
            const most = ManualControl.maxBalance;
            final shift = (value * most ~/ 100).clamp(
              0,
              most + manual.balance.value.abs(),
            );
            return 'Shifts up to ${shift ~/ 2}% of the time.';
          },
        ),
        _ShapeSlider(
          icon: Icons.hourglass_bottom,
          title: 'Rests',
          variationName: 'Rest variation',
          value: manual.holdVariation,
          describe: (value) =>
              manual.holdLowMs.value == 0 && manual.holdHighMs.value == 0
              ? 'Set a rest under Shape first.'
              : value == 0
              ? 'The same every time.'
              : value > 100
              ? 'From no rest to $value% longer.'
              : 'Up to $value% shorter or longer.',
        ),
      ],
    );
  }
}

class _ShapeSlider extends StatelessWidget {
  const _ShapeSlider({
    required this.icon,
    required this.title,
    this.variationName,
    required this.value,
    required this.describe,
    this.min = 0,
    this.max = ManualControl.maxVariationPercent,
    this.step = 10,
  });

  final IconData icon;
  final String title;

  /// For screen readers, which do not see the card the slider is on.
  final String? variationName;
  final Signal<int> value;
  final String Function(int) describe;
  final int min;
  final int max;
  final int step;

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) => _ValueRow(
      icon: icon,
      title: title,
      subtitle: describe(value.value),
      subtitleAlign: TextAlign.end,
      slider: NamedSlider(
        name: variationName ?? title,
        child: Slider(
          value: value.value.toDouble(),
          min: min.toDouble(),
          max: max.toDouble(),
          divisions: (max - min) ~/ step,
          label: variationName == null ? null : '${value.value}%',
          semanticFormatterCallback: variationName == null
              ? null
              : (v) => '${v.round()}%',
          // Neutral in the middle, so neither side is the filled one.
          activeColor: min < 0
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : null,
          thumbColor: Theme.of(context).colorScheme.primary,
          onChanged: (v) => value.value = v.round(),
        ),
      ),
    ),
  );
}

class _SwitchingCard extends StatelessWidget {
  const _SwitchingCard();

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsModel>();
    final manual = settings.manual;
    return _Card(
      title: 'Switching',
      subtitle:
          'Taking over from a playing script starts at once. Otherwise the '
          'device waits until you start it.',
      children: [
        SignalBuilder(
          builder: (context) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Take over at the script\'s speed'),
            subtitle: const Text(
              'Sets the speed to what the script was doing. When off, the '
              'device changes to the speed set above.',
            ),
            secondary: const Icon(Icons.sync_alt),
            value: manual.matchScriptSpeed.value,
            onChanged: (value) => manual.matchScriptSpeed.value = value,
          ),
        ),
        SignalBuilder(
          builder: (context) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Return to the script with a new video'),
            subtitle: const Text(
              'When off, manual control goes on until you switch back.',
            ),
            secondary: const Icon(Icons.movie_outlined),
            value: manual.returnOnNewMedia.value,
            onChanged: (value) => manual.returnOnNewMedia.value = value,
          ),
        ),
        const Divider(height: 24),
        SignalBuilder(
          builder: (context) => Column(
            children: [
              for (final shortcut in ShortcutDefinitions.manual)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(shortcut.description)),
                      const SizedBox(width: 12),
                      Text(
                        shortcutKey(settings, shortcut),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'You can change these keys in Settings.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleAlign = TextAlign.start,
    required this.slider,
    this.fields = const [],
    this.below,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final TextAlign subtitleAlign;
  final Widget slider;
  final List<Widget> fields;
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 12),
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(width: 12),
              if (subtitle case final subtitle?)
                Expanded(
                  child: Text(
                    subtitle,
                    textAlign: subtitleAlign,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(child: slider),
              for (final field in fields) ...[
                const SizedBox(width: 8),
                SizedBox(width: 72, child: field),
              ],
            ],
          ),
          ?below,
        ],
      ),
    );
  }
}
