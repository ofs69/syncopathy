import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store_web.dart';

void main() {
  test(
    'denied storage allows startup, dismissal and session-only writes',
    () async {
      final store = KeyValueStore(
        preferences: () async => throw StateError('blocked'),
      );
      expect(await store.get('settings'), isNull);
      expect(store.sessionOnly.value, isTrue);
      expect(await store.dismissedModalVersion(), 0);
      await store.dismissModal(1);
      await store.put('settings', {'offset': 42});
      final value = await store.get('settings');
      expect(value, {'offset': 42});
      value!['offset'] = 1;
      expect(await store.get('settings'), {'offset': 42});
    },
  );

  test(
    'invalid persisted data recovers without breaking subsequent saves',
    () async {
      SharedPreferences.setMockInitialValues({
        'settings': '{',
        'other': '[1]',
        'dismissedStartModal': 'invalid',
      });
      final store = KeyValueStore();
      expect(await store.get('settings'), isNull);
      expect(await store.get('other'), isNull);
      expect(await store.dismissedModalVersion(), 0);
      expect(store.sessionOnly.value, isFalse);
      await store.dismissModal(2);
      await store.put('settings', {'offset': 7});
      final next = KeyValueStore();
      expect(await next.get('settings'), {'offset': 7});
      expect(await next.dismissedModalVersion(), 2);
    },
  );
}
