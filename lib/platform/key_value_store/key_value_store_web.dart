import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';

/// Browser privacy settings can block even obtaining the storage object.
/// A failed or quota-limited write must not break the next read this session.
class KeyValueStore extends IKeyValueStore {
  final Future<SharedPreferences> Function() _preferences;
  final _session = <String, String>{};

  KeyValueStore({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  @override
  Future<Map<String, dynamic>?> get(String key) async {
    try {
      final raw = _session[key] ?? (await _preferences()).getString(key);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> put(String key, Map<String, dynamic> json) async {
    final raw = jsonEncode(json);
    _session[key] = raw;
    try {
      await (await _preferences()).setString(key, raw);
    } catch (_) {
      // The session copy remains available without persistent storage.
    }
  }

  Future<int> dismissedModalVersion() async {
    try {
      return (await _preferences()).getInt('dismissedStartModal') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> dismissModal(int version) async {
    try {
      await (await _preferences()).setInt('dismissedStartModal', version);
    } catch (_) {
      // The dialog can still be dismissed for this visit.
    }
  }
}
