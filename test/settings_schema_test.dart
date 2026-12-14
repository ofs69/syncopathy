import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/heresphere/heresphere_mode.dart';
import 'package:syncopathy/media_library/filter/media_filter_logic.dart';
import 'package:syncopathy/model/json/media_library_settings.dart';
import 'package:syncopathy/model/json/settings.dart';
import 'package:syncopathy/player/hwdec_mode.dart';
import 'package:syncopathy/player/player_backend_type.dart';

void main() {
  test('settings schema matches persisted enum values and defaults', () {
    final properties = Settings.jsonSchema['properties'] as Map;
    final defaults = Settings().toJson();

    void check(String key, Iterable<Settings> choices) {
      final field = properties[key] as Map;
      final values = choices.map((settings) => settings.toJson()[key]);
      expect(field['enum'], unorderedEquals(values), reason: key);
      if (key != 'hwdecMode') {
        expect(field['default'], defaults[key], reason: key);
      }
    }

    check(
      'playerBackendType',
      PlayerBackendType.values.map((v) => Settings(playerBackendType: v)),
    );
    check('hwdecMode', HwdecMode.values.map((v) => Settings(hwdecMode: v)));
    check(
      'hereSphereDeviceOwner',
      HereSphereDeviceOwner.values.map(
        (v) => Settings(hereSphereDeviceOwner: v),
      ),
    );
  });

  test(
    'library schema describes both sorting and individual filter values',
    () {
      final properties = MediaLibrarySettings.jsonSchema['properties'] as Map;
      final sorting = properties['sortOption'] as Map;
      expect(sorting['default'], MediaLibrarySettings().toJson()['sortOption']);
      expect(
        sorting['enum'],
        unorderedEquals(
          SortOption.values.map(
            (v) => MediaLibrarySettings(sortOption: v).toJson()['sortOption'],
          ),
        ),
      );
      final filters = MediaLibrarySettings(
        visibilityFilters: VideoFilter.values,
      );
      expect(
        properties['visibilityFilters']['items']['enum'],
        unorderedEquals(filters.toJson()['visibilityFilters']),
      );
    },
  );

  test('existing JSON settings retain enum values across a round trip', () {
    const saved = {
      'playerBackendType': 'buttplugStrokerCommand',
      'hwdecMode': 'none',
      'hereSphereDeviceOwner': 'hereSphere',
      'offsetMs': -125,
    };
    final settings = jsonDecode(jsonEncode(Settings.fromJson(saved))) as Map;
    for (final entry in saved.entries) {
      expect(settings[entry.key], entry.value);
    }
    final library = MediaLibrarySettings.fromJson({
      'sortOption': 'playCount',
      'visibilityFilters': ['hideFavorite', 'hideUnrated'],
    });
    expect(library.toJson()['sortOption'], 'playCount');
    expect(library.toJson()['visibilityFilters'], [
      'hideFavorite',
      'hideUnrated',
    ]);
  });
}
