import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/focus_numeric_input.dart';
import 'package:syncopathy/model/settings_model.dart';

class StrokeRangeEditor extends StatelessWidget {
  const StrokeRangeEditor({super.key, required this.settings});

  final SettingsModel settings;

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(
      builder: (context) {
        final currentRange = settings.minMaxRange.value;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                valueIndicatorColor: Theme.of(context).colorScheme.primary,
              ),
              child: RangeSlider(
                values: currentRange,
                min: 0,
                max: 100,
                divisions: 100,
                labels: RangeLabels(
                  settings.min.value.round().toString(),
                  settings.max.value.round().toString(),
                ),
                onChanged: (values) {
                  settings.min.value = values.start.toInt();
                  settings.max.value = values.end.toInt();
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Expanded(
                  child: FocusNumericInput(
                    label: 'Min',
                    unfocusOnTapOutside: true,
                    value: settings.min.value.toDouble(),
                    min: 0,
                    max: 100,
                    onChanged: (value) {
                      settings.min.value = value.toInt();
                      if (settings.min.value > settings.max.value) {
                        settings.max.value = settings.min.value;
                      }
                    },
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FocusNumericInput(
                    label: 'Max',
                    unfocusOnTapOutside: true,
                    value: settings.max.value.toDouble(),
                    min: 0,
                    max: 100,
                    onChanged: (value) {
                      settings.max.value = value.toInt();
                      if (settings.max.value < settings.min.value) {
                        settings.min.value = settings.max.value;
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class SlewRateEditor extends StatelessWidget {
  const SlewRateEditor({
    super.key,
    required this.settings,
    this.compact = false,
  });

  final SettingsModel settings;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(
      builder: (context) {
        final limit = settings.slewMaxRateOfChange.value;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              contentPadding: compact ? EdgeInsets.zero : null,
              secondary: compact ? null : const Icon(Icons.speed),
              title: const Text('Slew Rate Limit'),
              subtitle: compact
                  ? null
                  : const Text(
                      'Limits speed in percent of full travel per second.',
                    ),
              value: limit >= 0,
              onChanged: (enabled) =>
                  settings.slewMaxRateOfChange.value = enabled ? 400 : -1,
            ),
            if (limit >= 0)
              Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: limit,
                      min: 100,
                      max: 1000,
                      divisions: 90,
                      label: '${limit.round()}%/s',
                      onChanged: (value) =>
                          settings.slewMaxRateOfChange.value = value,
                    ),
                  ),
                  SizedBox(
                    width: 80,
                    child: FocusNumericInput(
                      label: '%/s',
                      unfocusOnTapOutside: true,
                      value: limit,
                      min: 100,
                      max: 1000,
                      onChanged: (value) =>
                          settings.slewMaxRateOfChange.value = value,
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class InvertEditor extends StatelessWidget {
  const InvertEditor({super.key, required this.settings, this.compact = false});

  final SettingsModel settings;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(
      builder: (context) => SwitchListTile(
        contentPadding: compact ? EdgeInsets.zero : null,
        secondary: compact ? null : const Icon(Icons.swap_vert),
        title: const Text('Invert'),
        subtitle: compact
            ? null
            : const Text('Swaps the top and bottom of each stroke.'),
        value: settings.invert.value,
        onChanged: (value) => settings.invert.value = value,
      ),
    );
  }
}
