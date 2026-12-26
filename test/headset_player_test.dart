import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/headset_player.dart';
import 'package:syncopathy/model/json/settings.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';

import 'support/fake_videoframevr.dart';

class _FakeKeyValueStore implements IKeyValueStore {
  final Map<String, Map<String, dynamic>> values = {};

  @override
  Future<Map<String, dynamic>?> get(String key) async => values[key];

  @override
  Future<void> put(String key, Map<String, dynamic> jsonMap) async =>
      values[key] = jsonMap;
}

void main() {
  late _FakeKeyValueStore store;

  setUp(() {
    store = _FakeKeyValueStore();
    getIt.registerSingleton<IKeyValueStore>(store);
    addTearDown(() => getIt.unregister<IKeyValueStore>());
  });

  Future<SettingsModel> load(Map<String, dynamic> stored) async {
    store.values[Settings.key] = {...Settings().toJson(), ...stored};
    final settings = SettingsModel();
    addTearDown(settings.dispose);
    await settings.load();
    return settings;
  }

  /// What the next start would find.
  Future<(bool, bool)> saved() async {
    final before = store.values[Settings.key];
    await eventually(
      () => !identical(store.values[Settings.key], before),
      'saved',
    );
    final json = store.values[Settings.key]!;
    return (
      json['hereSphereEnabled'] as bool,
      json['videoFrameVrEnabled'] as bool,
    );
  }

  test('a profile from before there was a choice keeps HereSphere', () async {
    store.values[Settings.key] = Settings(hereSphereEnabled: true).toJson()
      ..removeWhere((key, _) => key.startsWith('videoFrameVr'));
    final settings = SettingsModel();
    addTearDown(settings.dispose);
    await settings.load();
    expect(settings.headsetPlayer.value, HeadsetPlayer.hereSphere);
    expect(await saved(), (true, false));
  });

  test('none is chosen until the user does', () async {
    final settings = await load({});
    expect(settings.headsetPlayer.value, HeadsetPlayer.none);
    expect(settings.hereSphereEnabled.value, isFalse);
    expect(settings.videoFrameVrEnabled.value, isFalse);
    expect(await saved(), (false, false));
  });

  test('two switched on at once come down to one', () async {
    final settings = await load({
      'hereSphereEnabled': true,
      'videoFrameVrEnabled': true,
    });
    expect(settings.headsetPlayer.value, HeadsetPlayer.hereSphere);
    expect(settings.videoFrameVrEnabled.value, isFalse);
    expect(await saved(), (true, false));
  });

  test('the choice survives a restart', () async {
    final settings = await load({'hereSphereEnabled': true});
    await saved();
    settings.headsetPlayer.value = HeadsetPlayer.videoFrameVr;
    expect(settings.hereSphereEnabled.value, isFalse);
    expect(await saved(), (false, true));

    final next = SettingsModel();
    addTearDown(next.dispose);
    await next.load();
    expect(next.headsetPlayer.value, HeadsetPlayer.videoFrameVr);
    expect(await saved(), (false, true));
  });
}
