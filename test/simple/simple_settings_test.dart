import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:http/http.dart' as http;
import 'package:syncopathy/player/handy_web.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/json/handy_native_web_backend_settings.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/shortcut_settings.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store_web.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/player_backend_type.dart';
import 'package:syncopathy/settings_page.dart';
import 'package:syncopathy/web/start_modal.dart';

import '../support/fake_playback_session.dart';

void main() {
  test('Handy debug output omits connection and application keys', () async {
    final original = debugPrint;
    final logs = <String>[];
    debugPrint = (String? text, {int? wrapWidth}) => logs.add(text ?? '');
    addTearDown(() => debugPrint = original);
    await RatelimitMiddleware().interceptRequest(
      request: http.Request(
        'GET',
        Uri.parse(
          'https://example.test/events?ck=synthetic-key&apikey=example-app-key',
        ),
      ),
    );
    expect(logs.join(), contains('/events'));
    expect(logs.join(), isNot(contains('synthetic-key')));
    expect(logs.join(), isNot(contains('example-app-key')));
  });
  test('Open files replaces the playlist shortcuts only in Simple Mode', () {
    final simple = ShortcutDefinitions.forMode(simple: true);
    expect(simple, contains(ShortcutDefinitions.openFiles));
    expect(simple, isNot(contains(ShortcutDefinitions.nextTrack)));
    expect(simple, isNot(contains(ShortcutDefinitions.previousTrack)));
    final binding = ShortcutDefinitions.openFiles.defaultBinding;
    expect(binding.keyId, LogicalKeyboardKey.keyO.keyId);
    expect(binding.control, isTrue);
    final library = ShortcutDefinitions.forMode(simple: false);
    expect(library, isNot(contains(ShortcutDefinitions.openFiles)));
    expect(
      library,
      containsAll([
        ShortcutDefinitions.previousTrack,
        ShortcutDefinitions.nextTrack,
      ]),
    );
  });

  for (final blocked in [false, true]) {
    testWidgets(
      'welcome fits a narrow screen and honors storage availability ($blocked)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 570));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        SharedPreferences.setMockInitialValues({'dismissedStartModal': 1});
        final store = blocked
            ? KeyValueStore(
                preferences: () async => throw StateError('blocked'),
              )
            : KeyValueStore();
        getIt.registerSingleton<IKeyValueStore>(store);
        addTearDown(() => getIt.unregister<IKeyValueStore>());
        expect(
          await store.dismissedModalVersion(),
          lessThan(StartupModal.currentModalVersion),
        );
        bool? dismiss;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => dismiss = await showDialog<bool>(
                  context: context,
                  builder: (_) => const StartupModal(),
                ),
                child: const Text('Show'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Show'));
        await tester.pumpAndSettle();
        expect(find.text('Welcome to Syncopathy Web'), findsOneWidget);
        expect(find.text('Download desktop app'), findsOneWidget);
        expect(
          find.text(KeyValueStore.warning),
          blocked ? findsOneWidget : findsNothing,
        );
        final remember = find.text("Don't show again");
        if (blocked) {
          expect(remember, findsNothing);
        } else {
          await tester.tap(remember);
          await tester.pump();
        }
        await tester.tap(find.text('Get started'));
        await tester.pumpAndSettle();
        expect(dismiss, !blocked);
      },
    );
  }

  testWidgets(
    'connection key starts masked and browser settings describe storage and data flow',
    (tester) async {
      syncopathySimpleMode = true;
      addTearDown(() => syncopathySimpleMode = false);
      SharedPreferences.setMockInitialValues({});
      getIt.registerSingleton<IKeyValueStore>(KeyValueStore());
      addTearDown(() => getIt.unregister<IKeyValueStore>());
      final settings = SettingsModel();
      final active = ActivePlaybackSession(FakePlaybackSession());
      final model = PlayerModel(
        settings,
        TimesourceModel.fromSession(active.session),
        active.session,
        BatteryModel(),
      );
      addTearDown(model.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider.value(value: settings),
            Provider.value(value: model),
          ],
          child: const MaterialApp(home: Scaffold(body: SettingsPage())),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Reconnect automatically'),
        kIsWeb ? findsNothing : findsOneWidget,
      );
      expect(find.text('Next Track'), findsNothing);
      expect(find.text('Open files'), findsOneWidget);
      if (kIsWeb) {
        expect(find.text('Check for updates'), findsNothing);
        for (final label in [
          'Web version',
          'Release notes',
          'Download desktop app',
        ]) {
          expect(find.text(label), findsOneWidget);
        }
      }
      settings.playerBackendType.value =
          PlayerBackendType.handyStrokerStreamingWeb;
      await tester.pumpAndSettle();
      final field = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Connection Key',
      );
      expect(tester.widget<TextField>(field).obscureText, isTrue);
      if (kIsWeb) {
        expect(find.textContaining('movement data'), findsOneWidget);
        expect(find.textContaining('saved in this browser'), findsOneWidget);
      }
      await tester.enterText(field, 'synthetic-key');
      await tester.tap(find.byTooltip('Show connection key'));
      await tester.pump();
      expect(tester.widget<TextField>(field).obscureText, isFalse);
      await tester.tap(find.byTooltip('Hide connection key'));
      await tester.pump();
      expect(tester.widget<TextField>(field).obscureText, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await model.playerBackend.value?.dispose();
      // A stale range subscription would schedule a new timer after disposal.
      settings.min.value = 10;
      final saved = await KVStore.get(HandyNativeWebBackendSettings.key);
      expect(saved?['connectionKey'], 'synthetic-key');
    },
  );
}
