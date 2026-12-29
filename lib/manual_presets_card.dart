import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/model/json/manual_settings.dart';
import 'package:syncopathy/model/manual_presets.dart';
import 'package:syncopathy/model/settings_model.dart';

/// The saved presets, to choose from and to change.
class ManualPresetChips extends StatelessWidget {
  const ManualPresetChips({super.key});

  @override
  Widget build(BuildContext context) {
    final presets = context.read<SettingsModel>().manual.presets;
    return SignalBuilder(
      builder: (context) {
        final active = presets.active.value;
        final modified = presets.modified.value;
        if (presets.all.value.isEmpty) {
          return const Text(
            'Save the settings below to come back to them with one tap, also '
            'while the device is moving.',
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in presets.all.value)
              ChoiceChip(
                label: Text(
                  preset == active && modified
                      ? '${preset.name} (modified)'
                      : preset.name,
                ),
                selected: preset == active,
                tooltip: preset == active && modified
                    ? 'Go back to how it was saved'
                    : null,
                // Also for the one that is chosen, to undo changes to it.
                onSelected: (_) => presets.choose(preset),
              ),
          ],
        );
      },
    );
  }
}

/// Saves the current settings as a preset, and changes the chosen one.
class ManualPresetActions extends StatelessWidget {
  const ManualPresetActions({super.key});

  static Future<void> _add(BuildContext context, ManualPresets presets) async {
    final name = await _askForName(context, 'Save preset');
    if (name != null) presets.add(name);
  }

  static Future<void> _rename(
    BuildContext context,
    ManualPresets presets,
    ManualPreset preset,
  ) async {
    final name = await _askForName(
      context,
      'Rename preset',
      initialValue: preset.name,
      confirmLabel: 'Rename',
    );
    if (name != null) presets.rename(preset.id, name);
  }

  static Future<void> _remove(
    BuildContext context,
    ManualPresets presets,
    ManualPreset preset,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete preset?'),
        content: Text(
          'Delete “${preset.name}”? The strokes stay as they are now.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) presets.remove(preset.id);
  }

  static Future<String?> _askForName(
    BuildContext context,
    String title, {
    String initialValue = '',
    String confirmLabel = 'Save',
  }) => showDialog<String>(
    context: context,
    builder: (context) => _NameDialog(
      title: title,
      initialValue: initialValue,
      confirmLabel: confirmLabel,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final presets = context.read<SettingsModel>().manual.presets;
    return SignalBuilder(
      builder: (context) {
        final active = presets.active.value;
        final modified = presets.modified.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.bookmark_add),
              label: const Text('Save as new'),
              onPressed: () => _add(context, presets),
            ),
            if (active != null)
              MenuAnchor(
                builder: (context, controller, _) => IconButton(
                  icon: const Icon(Icons.more_vert),
                  tooltip: 'Change “${active.name}”',
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                ),
                menuChildren: [
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.save),
                    onPressed: modified
                        ? () => presets.update(active.id)
                        : null,
                    child: const Text('Update preset'),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.drive_file_rename_outline),
                    onPressed: () => _rename(context, presets, active),
                    child: const Text('Rename preset'),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.bookmark_remove),
                    onPressed: () => _remove(context, presets, active),
                    child: const Text('Delete preset'),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// Picks a preset where there is only room for one, or nothing while none are
/// saved.
class ManualPresetPicker extends StatelessWidget {
  const ManualPresetPicker({super.key, required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final presets = context.read<SettingsModel>().manual.presets;
    return SignalBuilder(
      builder: (context) {
        final active = presets.active.value;
        final name = active?.name ?? 'Presets';
        if (presets.all.value.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SizedBox(
            width: width,
            child: PopupMenuButton<ManualPreset>(
              tooltip: 'Choose a preset',
              onSelected: presets.choose,
              itemBuilder: (context) => [
                for (final preset in presets.all.value)
                  CheckedPopupMenuItem(
                    value: preset,
                    checked: preset == active && !presets.modified.value,
                    child: Text(preset.name),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    const Icon(Icons.bookmarks_outlined, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        presets.modified.value ? '$name *' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.initialValue,
    required this.confirmLabel,
  });

  final String title;
  final String initialValue;
  final String confirmLabel;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _confirm() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _name,
      autofocus: true,
      maxLength: 40,
      decoration: const InputDecoration(labelText: 'Preset name'),
      onSubmitted: (_) => _confirm(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _confirm, child: Text(widget.confirmLabel)),
    ],
  );
}
