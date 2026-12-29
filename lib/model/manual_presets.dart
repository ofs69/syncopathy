import 'package:signals/signals.dart';
import 'package:syncopathy/model/json/manual_settings.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:uuid/uuid.dart';

/// The strokes the user has saved, to swap between.
class ManualPresets {
  ManualPresets(this._manual);

  final ManualControl _manual;

  final Signal<List<ManualPreset>> all = signal(const []);
  final Signal<String?> activeId = signal(null);

  /// The one chosen last, even when its settings have been changed since.
  late final ReadonlySignal<ManualPreset?> active = computed(
    () => all.value.where((preset) => preset.id == activeId.value).firstOrNull,
  );

  /// Whether the settings are no longer those of the [active] preset.
  late final ReadonlySignal<bool> modified = computed(
    () =>
        active.value != null &&
        active.value!.settings != _manual.settings.value,
  );

  void choose(ManualPreset preset) => batch(() {
    activeId.value = preset.id;
    _manual.apply(preset.settings);
  });

  /// Goes to the next preset, or with -1 to the previous one, round and round.
  void step(int by) => untracked(() {
    final presets = all.value;
    if (presets.isEmpty) return;
    final current = presets.indexWhere((p) => p.id == activeId.value);
    final next = current < 0 ? (by > 0 ? 0 : -1) : current + by;
    choose(presets[next % presets.length]);
  });

  /// Saves the current settings as a new preset.
  void add(String name) => batch(() {
    final preset = ManualPreset(
      id: const Uuid().v4(),
      name: name.trim(),
      settings: _manual.settings.value,
    );
    all.value = [...all.value, preset];
    activeId.value = preset.id;
  });

  /// Saves the current settings to the preset with this [id].
  void update(String id) =>
      _replace(id, settings: untracked(() => _manual.settings.value));

  void rename(String id, String name) => _replace(id, name: name.trim());

  void _replace(String id, {String? name, ManualSettings? settings}) =>
      all.value = [
        for (final preset in all.peek())
          preset.id != id
              ? preset
              : ManualPreset(
                  id: id,
                  name: name ?? preset.name,
                  settings: settings ?? preset.settings,
                ),
      ];

  void remove(String id) => batch(() {
    all.value = [
      for (final preset in all.peek())
        if (preset.id != id) preset,
    ];
    if (activeId.peek() == id) activeId.value = null;
  });
}
