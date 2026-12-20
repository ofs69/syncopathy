import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/notification_feed.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/handy_web.dart';

void main() {
  test('allows release builds from 4.4 and compares versions numerically', () {
    for (final version in [
      '4.4',
      'v4.4.0',
      '4.4.0+ff286564',
      '4.10.0',
      '5.0',
    ]) {
      requireHandyFirmware(version);
    }
  });

  test('older, pre-release and unverified versions fail closed', () {
    for (final version in [
      '4.3.99',
      '4.4.0-rc.1',
      '',
      '4',
      '4.4.x',
      'unknown',
    ]) {
      expect(
        () => requireHandyFirmware(version),
        throwsA(isA<HandyFirmwareException>()),
        reason: version,
      );
    }
  });

  group('Handy Wi-Fi', () {
    late AlertManager alerts;
    late List<String> requests;
    late HandyWeb handy;
    late Signal<int> min;
    late Signal<int> max;
    setUp(() {
      alerts = AlertManager();
      getIt.registerSingleton<AlertManager>(alerts);
      addTearDown(() => getIt.unregister<AlertManager>());
      requests = [];
      min = signal(0);
      max = signal(100);
    });

    Future<bool> connect(String? firmware, {bool clockFailure = false}) {
      final client = MockClient((request) async {
        final url = request.url;
        requests.add('${request.method} ${url.pathSegments.last}');
        final data = switch (url.pathSegments.last) {
          'info' => {
            'result': {
              'fw_status': 0,
              'fw_version': ?firmware,
              'fw_feature_flags': '',
              'hw_model_no': 4,
              'hw_model_name': 'Handy',
              'hw_model_variant': 0,
              'session_id': 'fixture',
            },
          },
          'servertime' => {
            'server_time': DateTime.now().millisecondsSinceEpoch,
          },
          'clocksync' =>
            clockFailure
                ? {}
                : {
                    'result': {'time': 123, 'clock_offset': 42, 'rtd': 100},
                  },
          'stroke' => {
            'result': {
              'min': 0.1,
              'max': 0.9,
              'min_absolute': 3,
              'max_absolute': 120.66,
            },
          },
          'sse' => null,
          _ => throw StateError('Unexpected endpoint'),
        };
        if (url.pathSegments.last == 'clocksync') {
          expect(url.queryParameters, {'s': 'true'});
        }
        return http.Response(data == null ? '' : jsonEncode(data), 200);
      });
      return http.runWithClient(() {
        handy = HandyWeb(min, max);
        addTearDown(handy.dispose);
        return handy.connect('fixture', 'fixture');
      }, () => client);
    }

    for (final version in ['4.3.9', null, 'unknown']) {
      test(
        'rejects $version before clock sync, range or event stream',
        () async {
          expect(await connect(version), isFalse);
          expect(handy.connected.value, isFalse);
          expect(requests, ['GET info']);
          expect(alerts.alerts.single.message, contains('4.4'));
        },
      );
    }

    test('failed clock setup does not publish a ready connection', () async {
      expect(await connect('4.4', clockFailure: true), isFalse);
      expect(handy.connected.value, isFalse);
      expect(requests.last, 'GET clocksync');
      expect(alerts.alerts.single.message, contains('clock'));
    });

    test(
      'verifies firmware and syncs before reading the range without echoing it',
      () async {
        expect(await connect('4.4.0+ff286564'), isTrue);
        expect(handy.connected.value, isTrue);
        expect((min.value, max.value), (10, 90));
        await Future<void>.delayed(const Duration(milliseconds: 550));
        expect(requests, [
          'GET info',
          ...List.filled(10, 'GET servertime'),
          'GET clocksync',
          'GET stroke',
          'GET sse',
        ]);
        min.value = 15;
        await handy.disconnect();
        await Future<void>.delayed(const Duration(milliseconds: 550));
        expect(requests.last, 'GET sse');
      },
    );
  });
}
