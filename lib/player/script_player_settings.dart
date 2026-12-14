import 'package:material_ui/material_ui.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/app_fonts.dart';
import 'package:syncopathy/focus_numeric_input.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/player/handy_native_hsp_mixin.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/settings_overlay.dart';

class ScriptPlayerSettings extends StatefulWidget {
  const ScriptPlayerSettings({super.key});

  @override
  State<ScriptPlayerSettings> createState() => _ScriptPlayerSettingsState();
}

class _ScriptPlayerSettingsState extends State<ScriptPlayerSettings> {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: MediaQuery.of(context).size.width,
        ),
        child: MasonryGridView.count(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          crossAxisCount: (MediaQuery.of(context).size.width / 500.0)
              .clamp(1, 3)
              .toInt(),
          mainAxisSpacing: 24, // Vertical gap between cards
          crossAxisSpacing: 24, // Horizontal gap between
          itemCount: 3,
          itemBuilder: (context, index) {
            switch (index) {
              case 0:
                return SettingsOverlay.settingsCard(
                  width: 450,
                  title: 'Funscript',
                  children: [
                    _buildRdpEpsilonSettings(context),
                    _buildSlewRateSettings(context),
                    _buildFunscriptStats(context),
                    _buildIntensitySettings(context),
                    _buildPchipSmoothSettings(context),
                    _buildInvertSettings(context),
                    _buildRemapFullRangeSettings(context),
                  ],
                );
              case 1:
                return SettingsOverlay.settingsCard(
                  width: 450,
                  title: 'Stroke Range',
                  children: [_buildMinMaxSettings(context)],
                );
              case 2:
                return SettingsOverlay.settingsCard(
                  width: 450,
                  title: 'Timing',
                  children: [_buildTimingSettings(context)],
                );
              default:
                return const SizedBox.shrink();
            }
          },
        ),
      ),
    );
  }

  Widget _buildSliderWithNumericInput(
    BuildContext context, {
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
    String? label,
    bool showNumericInput = true,
  }) {
    final slider = Slider(
      value: value,
      min: min,
      max: max,
      divisions: divisions,
      label: label ?? value.round().toString(),
      onChanged: onChanged,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: showNumericInput
          ? Row(
              children: [
                Expanded(flex: 3, child: slider),
                Expanded(
                  flex: 1,
                  child: FocusNumericInput(
                    value: value,
                    min: min,
                    max: max,
                    onChanged: onChanged,
                  ),
                ),
              ],
            )
          : slider,
    );
  }

  Widget _buildRdpEpsilonSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) {
        final rdpEpsilon = settings.rdpEpsilon.value;
        return Column(
          children: [
            SwitchListTile(
              title: const Text('Funscript Simplification (RDP Epsilon)'),
              subtitle: const Text(
                'Reduces the number of points in the funscript. Higher values mean more simplification.',
              ),
              value: rdpEpsilon >= 0,
              onChanged: (value) {
                settings.rdpEpsilon.value = value ? 7.0 : -1;
              },
              secondary: const Icon(Icons.timeline),
              isThreeLine: true,
            ),
            if (rdpEpsilon >= 0)
              _buildSliderWithNumericInput(
                context,
                value: rdpEpsilon,
                min: 0,
                max: 50,
                divisions: 50,
                onChanged: (value) {
                  settings.rdpEpsilon.value = value;
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildPchipSmoothSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) {
        final smoothInterval = settings.pchipSmoothInterval.value;
        return Column(
          children: [
            SwitchListTile(
              title: const Text('Spline Smoothing'),
              subtitle: const Text(
                'Modify the funscript adding spline smoothing.',
              ),
              value: smoothInterval != null,
              onChanged: (value) {
                settings.pchipSmoothInterval.value = value ? 50 : null;
              },
              secondary: const Icon(Icons.route_rounded),
              isThreeLine: true,
            ),
            if (smoothInterval != null) ...[
              _buildSliderWithNumericInput(
                context,
                value: smoothInterval.toDouble(),
                min: 50,
                max: 100,
                divisions: 5,
                onChanged: (value) {
                  settings.pchipSmoothInterval.value = value.toInt();
                },
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildSlewRateSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) {
        final slewMaxRateOfChange = settings.slewMaxRateOfChange.value;
        return Column(
          children: [
            SwitchListTile(
              title: const Text('Slew Rate Limit'),
              subtitle: const Text(
                'Modify the funscript limiting the rate of change, preventing jerky movements. Measured in percent per second.',
              ),
              value: slewMaxRateOfChange >= 0,
              onChanged: (value) {
                settings.slewMaxRateOfChange.value = value ? 400 : -1;
              },
              secondary: const Icon(Icons.speed),
              isThreeLine: true,
            ),
            if (slewMaxRateOfChange >= 0)
              _buildSliderWithNumericInput(
                context,
                value: slewMaxRateOfChange,
                min: 100,
                max: 1000,
                divisions: 90,
                onChanged: (value) {
                  settings.slewMaxRateOfChange.value = value;
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildInvertSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) => SwitchListTile(
        title: const Text('Invert'),
        subtitle: const Text('Inverts the funscript actions.'),
        value: settings.invert.value,
        onChanged: (value) {
          settings.invert.value = value;
        },
        secondary: const Icon(Icons.swap_vert),
        isThreeLine: true,
      ),
    );
  }

  Widget _buildRemapFullRangeSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) => SwitchListTile(
        title: const Text('Remap to Full Range'),
        subtitle: const Text(
          "Remaps the funscript actions to use the full 0-100 range. The Handy will still remap into the range specified by the stroke range setting.",
        ),
        value: settings.remapFullRange.value,
        onChanged: (value) {
          settings.remapFullRange.value = value;
        },
        secondary: const Icon(Icons.fullscreen),
        isThreeLine: true,
      ),
    );
  }

  Widget _buildFunscriptStats(BuildContext context) {
    final playerModel = context.read<PlayerModel>();
    return SignalBuilder(
      builder: (context) {
        final currentlyOpen = playerModel.currentlyOpen.value;
        if (currentlyOpen == null) return const SizedBox.shrink();
        final funscript = currentlyOpen.funscript;

        final speed = funscript.averageSpeed.value;
        final min = funscript.averageMin.value;
        final max = funscript.averageMax.value;

        return ListTile(
          leading: const Icon(Icons.analytics_outlined),
          title: const Text('Processed Script Stats'),
          subtitle: Text(
            'Avg Speed: ${speed.toStringAsFixed(1)} | Avg Min: ${min.round()} | Avg Max: ${max.round()}',
          ),
        );
      },
    );
  }

  Widget _buildIntensitySettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    return SignalBuilder(
      builder: (context) {
        final intensity = settings.intensity.value;
        return Column(
          children: [
            SwitchListTile(
              title: const Text('Intensity'),
              subtitle: const Text(
                'Increases the stroke length of each stroke, resulting in higher speed.',
              ),
              value: intensity != null,
              onChanged: (value) {
                settings.intensity.value = value ? 1.0 : null;
              },
              secondary: const Icon(Icons.bolt),
              isThreeLine: true,
            ),
            if (intensity != null)
              _buildSliderWithNumericInput(
                context,
                value: intensity * 100.0,
                min: 100,
                max: 500,
                divisions: 20,
                label: intensity.toStringAsFixed(1),
                showNumericInput: false,
                onChanged: (value) {
                  settings.intensity.value = value / 100.0;
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildMinMaxSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();

    return SignalBuilder(
      builder: (context) {
        final currentRange = settings.minMaxRange.value;
        return Column(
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

  Widget _buildTimingSettings(BuildContext context) {
    final settings = context.read<SettingsModel>();
    final activeSession = context.read<ActivePlaybackSession>();
    final playerModel = context.read<PlayerModel>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ListTile(
          leading: Icon(Icons.speed_outlined),
          title: Text('Playback Speed'),
          subtitle: Text('Adjust playback speed while the video is paused.'),
          isThreeLine: true,
        ),
        SignalBuilder(
          builder: (context) {
            // Aimed at whichever session owns playback: with an external
            // player in charge this was retuning an idle mpv while the script
            // kept running at the old rate. A session that will not accept a
            // speed change disables the slider rather than swallowing it.
            final session = activeSession.session.value;
            final canSetSpeed =
                session.paused.value &&
                session.supports(PlaybackCapability.setSpeed);
            return Slider(
              value: session.playbackSpeed.value,
              min: 0.5,
              max: 2.0,
              divisions: 15,
              label: session.playbackSpeed.value.toStringAsFixed(2),
              onChanged: canSetSpeed ? session.setSpeed : null,
            );
          },
        ),
        const ListTile(
          leading: Icon(Icons.timer_outlined),
          title: Text('Timing Offset'),
          subtitle: Text(
            'Adjusts the timing of the script. A positive value makes actions happen earlier, a negative value makes them happen later. Change is applied immediately.',
          ),
          isThreeLine: true,
        ),
        SignalBuilder(
          builder: (context) => _buildSliderWithNumericInput(
            context,
            value: settings.offsetMs.value.toDouble(),
            min: -500,
            max: 500,
            divisions: 200,
            onChanged: (value) {
              settings.offsetMs.value = value.toInt();
            },
          ),
        ),
        SignalBuilder(
          builder: (context) {
            final currentDelta =
                playerModel.playerBackend.value?.debugPlaybackDelta.value;
            if (currentDelta == null) return const SizedBox.shrink();
            return ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: Text('Playback Delta: $currentDelta ms'),
              subtitle: const Text(
                "This is calculated by taking the current video player time and subtracting the current time the handy sends back.\nTake this with a grain of salt but it's useful for tweaking the time offset.",
              ),
              isThreeLine: true,
            );
          },
        ),
        SignalBuilder(
          builder: (context) {
            final backend = playerModel.playerBackend.value;
            if (backend case HandyNativeHspMixin hspMixin) {
              final hspState = hspMixin.hspStateAdapter.value;
              if (hspState == null) return const SizedBox.shrink();
              return ListTile(
                leading: const Icon(Icons.bug_report),
                title: Text('Stats for nerds'),
                subtitle: Text(
                  hspState.toString(),
                  style: const TextStyle(fontFamily: AppFonts.mono),
                ),
                isThreeLine: true,
              );
            }
            return const SizedBox.shrink();
          },
        ),
      ],
    );
  }
}
