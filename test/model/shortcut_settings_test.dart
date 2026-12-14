import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/model/shortcut_settings.dart';

void main() {
  test('shipped bindings have unique ids and non-conflicting keys', () {
    final all = ShortcutDefinitions.all;
    expect(all.map((s) => s.id).toSet(), hasLength(all.length));
    expect(all.map((s) => s.defaultBinding).toSet(), hasLength(all.length));
    expect(ShortcutDefinitions.togglePause.defaultBinding.toString(), 'Space');
    for (final shortcut in all) {
      final binding = shortcut.defaultBinding;
      expect(binding.toActivator().trigger, shortcut.defaultActivator.trigger);
      expect(ShortcutBinding.fromJson(binding.toJson()), binding);
    }
  });

  test('each combination of modifiers survives storage and conversion', () {
    final bindings = <ShortcutBinding>{};
    for (var mask = 0; mask < 16; mask++) {
      final activator = SingleActivator(
        LogicalKeyboardKey.keyK,
        control: mask & 1 != 0,
        alt: mask & 2 != 0,
        shift: mask & 4 != 0,
        meta: mask & 8 != 0,
      );
      final binding = ShortcutBinding.fromActivator(activator);
      final restored = ShortcutBinding.fromJson(binding.toJson());
      expect(restored, binding);
      expect(restored.hashCode, binding.hashCode);
      final key = restored.toActivator();
      expect(
        (key.trigger, key.control, key.alt, key.shift, key.meta),
        (
          activator.trigger,
          activator.control,
          activator.alt,
          activator.shift,
          activator.meta,
        ),
      );
      bindings.add(restored);
    }
    expect(bindings, hasLength(16));
    expect(bindings.last.toString(), 'Ctrl + Alt + Shift + Meta + K');
  });
}
