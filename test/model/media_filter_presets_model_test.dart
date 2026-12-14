import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/media_library/filter/media_filter_preset.dart';
import 'package:syncopathy/model/media_filter_presets_model.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';

class _Store implements IKeyValueStore {
  final values = <String, String>{};
  @override
  Future<Map<String, dynamic>?> get(String key) async =>
      values.containsKey(key) ? jsonDecode(values[key]!) : null;
  @override
  Future<void> put(String key, Map<String, dynamic> json) async {
    values[key] = jsonEncode(json);
  }
}

void main() {
  const empty = MediaFilterSnapshot([]);
  const changed = MediaFilterSnapshot([MediaFilterGroupSnapshot('or', [])]);
  late MediaFilterPresetsModel model;
  late _Store store;
  setUp(() {
    store = _Store();
    getIt.registerSingleton<IKeyValueStore>(store);
    addTearDown(() => getIt.unregister<IKeyValueStore>());
    model = MediaFilterPresetsModel();
    addTearDown(model.dispose);
  });

  test('editing and selecting persist independently across restarts', () async {
    final a = await model.add('  A  ', empty);
    final b = await model.add('B', empty);
    expect(a.name, 'A');
    expect(model.activePreset.value, same(b));
    await model.activate(a.id);
    await model.rename(a.id, ' New ');
    await model.rename(a.id, ' ');
    await model.update(a.id, changed);
    await model.remove(b.id);
    final restored = MediaFilterPresetsModel();
    addTearDown(restored.dispose);
    await restored.load();
    final selected = restored.activePreset.value!;
    expect(restored.presets.single, same(selected));
    expect(selected.id, a.id);
    expect(selected.name, 'New');
    expect(restored.matches(changed, selected), isTrue);
    expect(restored.matches(empty, selected), isFalse);
    await restored.remove(a.id);
    expect(restored.activePresetId.value, isNull);
    expect(restored.presets, isEmpty);
  });

  test('batched edits notify observers of the active preset', () async {
    final a = await model.add('A', empty);
    final names = <String?>[];
    addTearDown(
      effect(() {
        names.add(model.activePreset.value?.name);
      }),
    );
    late Future<void> saved;
    batch(() {
      saved = model.rename(a.id, 'B');
    });
    await saved;
    expect(names, ['A', 'B']);
  });

  test(
    'a corrupt entry and stale selection do not hide valid presets',
    () async {
      const key = MediaFilterPresetsModel.key;
      await model.load();
      await store.put(key, {
        'schemaVersion': MediaFilterPresetsModel.schemaVersion,
        'activePresetId': 'missing',
        'presets': [
          null,
          {'id': 'broken'},
          const MediaFilterPreset(
            id: 'ok',
            name: 'Usable',
            snapshot: empty,
          ).toJson(),
        ],
      });
      await model.load();
      expect(model.presets.single.name, 'Usable');
      expect(model.activePresetId.value, isNull);
      await model.activate('ok');
      await model.activate('unknown');
      expect(model.activePreset.value, isNull);
    },
  );

  test('an unknown schema is ignored without overwriting it', () async {
    const key = MediaFilterPresetsModel.key;
    final value = {
      'schemaVersion': 999,
      'presets': [
        const MediaFilterPreset(
          id: 'new',
          name: 'Future',
          snapshot: empty,
        ).toJson(),
      ],
    };
    await store.put(key, value);
    await model.load();
    expect(model.presets, isEmpty);
    expect(await store.get(key), value);
  });
}
