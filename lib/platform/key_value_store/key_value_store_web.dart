import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';

/// Browser privacy settings can block even obtaining the storage object.
/// A failed or quota-limited write must not break the next read this session.
class KeyValueStore extends IKeyValueStore {
  final Future<SharedPreferences> Function() _preferences;
  final sessionOnly = signal(false);

  static KeyValueStore? get current {
    if (!getIt.isRegistered<IKeyValueStore>()) return null;
    final store = getIt.get<IKeyValueStore>();
    return store is KeyValueStore ? store : null;
  }

  static const warning =
      'Browser storage unavailable. Settings will be lost when you reload or close this tab.';
  final _session = <String, String>{};

  KeyValueStore({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  @override
  Future<Map<String, dynamic>?> get(String key) async {
    try {
      final raw = _session[key] ?? (await _preferences()).get(key);
      if (raw is! String) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    } catch (_) {
      sessionOnly.value = true;
      return null;
    }
  }

  @override
  Future<void> put(String key, Map<String, dynamic> json) async {
    final raw = jsonEncode(json);
    _session[key] = raw;
    try {
      if (!await (await _preferences()).setString(key, raw)) {
        sessionOnly.value = true;
      }
    } catch (_) {
      sessionOnly.value = true;
    }
  }

  Future<int> dismissedModalVersion() async {
    try {
      final version = (await _preferences()).get('dismissedStartModal');
      return version is int ? version : 0;
    } catch (_) {
      sessionOnly.value = true;
      return 0;
    }
  }

  Future<void> dismissModal(int version) async {
    try {
      if (!await (await _preferences()).setInt(
        'dismissedStartModal',
        version,
      )) {
        sessionOnly.value = true;
      }
    } catch (_) {
      sessionOnly.value = true;
    }
  }
}
