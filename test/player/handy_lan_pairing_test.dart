@TestOn('vm')
library;

import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/lan/handy_lan_pairing.dart';

void main() {
  test(
    'onboarding wire IDs match firmware and backup survives a failed acknowledgement',
    () async {
      final original = ServerSettings(
        environment: 0,
        customServerHost: 'previous',
        customServerPort: 443,
        customServerPath: '/original',
        customServerQuery: 'test',
        customServerCertificateType: 2,
      );
      final pairing = HandyPairing(
        'device',
        'Handy',
        '192.168.1.3',
        HandyPairing.newPath(),
        original,
      );
      final saved = HandyPairing.fromJson(pairing.toJson())!;
      expect(saved.path, matches(RegExp(r'^/handy/[a-f0-9]{24}$')));
      expect(saved.path, isNot(HandyPairing.newPath()));
      expect(saved.original, original);
      expect(
        Request(
          requestSettingsServerGet: RequestSettingsServerGet(),
        ).writeToBuffer(),
        [0xda, 0x7d, 0],
      );
      expect(
        Request(requestSettingsServerSet: ServerSettings()).writeToBuffer(),
        [0xe2, 0x7d, 0],
      );
      var device = original;
      final rpc = HandyOnboarding((req) async {
        if (req.hasRequestSettingsServerSet()) {
          final payload = req.requestSettingsServerSet;
          expect([
            payload.hasEnvironment_7,
            payload.hasCustomServerHost_8,
            payload.hasCustomServerPort_9,
            payload.hasCustomServerPath_10,
            payload.hasCustomServerQuery_11,
            payload.hasCustomServerCertificateType_12,
          ], everyElement(isTrue));
          device = payload;
          throw TimeoutException('lost ack');
        }
        return Response(responseSettingsServerGet: device);
      });
      await rpc.writeAndVerify(saved.target);
      expect(device.customServerPort, 8845);
      expect(device.environment, 3);
      expect(device.customServerCertificateType, 1);
      await rpc.writeAndVerify(saved.original);
      expect(HandyOnboarding.matches(original, device), isTrue);
    },
  );

  test(
    'a mismatched readback fails instead of claiming the device is paired',
    () async {
      final rpc = HandyOnboarding(
        (req) async =>
            Response(responseSettingsServerGet: ServerSettings(environment: 0)),
      );
      await expectLater(
        rpc.writeAndVerify(ServerSettings(environment: 3)),
        throwsA(isA<LanProblem>()),
      );
    },
  );

  test('unsupported firmware cannot progress to setup', () async {
    final rpc = HandyOnboarding((req) async {
      expect(req.hasRequestPublicInfoGet(), isTrue);
      return Response(
        responsePublicInfoGet: ResponsePublicInfoGet(fwVersion: '4.3.1'),
      );
    });
    await expectLater(
      rpc.wifiAddress(),
      throwsA(isA<HandyFirmwareException>()),
    );
  });

  final pair = HandyPairing(
    'device',
    'Handy',
    '127.0.0.1',
    HandyPairing.newPath(),
    ServerSettings(
      environment: 3,
      customServerHost: 'previous',
      customServerQuery: 'private',
    ),
  );
  test(
    'a disconnect during SET keeps the backup and is not confirmation',
    () async {
      final restored = HandyPairing.fromJson(pair.pendingRestore().toJson())!;
      expect(restored.restorePending, isTrue);
      expect(restored.original, pair.original);
      expect(HandyPairing.fromJson(pair.toJson())!.restorePending, isFalse);
      var writes = 0;
      final api = HandyOnboarding((req) async {
        if (req.hasRequestSettingsServerGet()) {
          return Response(responseSettingsServerGet: pair.target);
        }
        final write = req.requestSettingsServerSet;
        expect(write, ServerSettings(environment: 0, hasEnvironment_7: true));
        writes++;
        return null;
      });
      expect(await api.restoreOfficial(expected: pair.target), isFalse);
      expect(writes, 1);
    },
  );

  test('auto restore never overwrites a different server', () async {
    final api = HandyOnboarding((req) async {
      expect(req.hasRequestSettingsServerGet(), isTrue);
      return Response(responseSettingsServerGet: pair.original);
    });
    await expectLater(
      api.restoreOfficial(expected: pair.target),
      throwsA(isA<LanProblem>()),
    );
  });

  test('verified Production needs no SET or saved pairing', () async {
    final api = HandyOnboarding((req) async {
      expect(req.hasRequestSettingsServerGet(), isTrue);
      return Response(
        responseSettingsServerGet: ServerSettings(environment: 0),
      );
    });
    expect(await api.restoreOfficial(), isTrue);
  });

  test(
    'a SET acknowledgement alone does not establish a successful restore',
    () async {
      final api = HandyOnboarding(
        (req) async => req.hasRequestSettingsServerGet()
            ? Response(responseSettingsServerGet: pair.target)
            : Response(),
      );
      expect(await api.restoreOfficial(), isFalse);
    },
  );
}
