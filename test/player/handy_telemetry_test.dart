import 'dart:async';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart' as rpc;
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/player/handy_ble.dart';
import 'package:syncopathy/player/handy_telemetry.dart';

rpc.Response battery(int level) => rpc.Response(
  responseBatteryGet: ResponseBatteryGet(state: BatteryState(level: level)),
);

void main() {
  test('a truncated BLE frame does not kill the decoder', () async {
    final worker = ProtobufWorker();
    addTearDown(worker.dispose);
    await worker.spawn();
    final frame = rpc.RpcMessage(
      type: rpc.MessageType.MESSAGE_TYPE_RESPONSE,
      response: battery(58),
    ).writeToBuffer();
    final next = worker.deserializeStream.first.timeout(
      const Duration(seconds: 3),
    );
    worker.sendToDeserialize(Uint8List.sublistView(frame, 0, frame.length - 1));
    worker.sendToDeserialize(frame);
    expect((await next).response.responseBatteryGet.state.level, 58);
  });

  test('USB-only devices report supply problems without a fake battery', () {
    final caps = ResponseCapabilitiesGet(usbVoltageMeasure: true);
    final status = powerStatus(
      caps,
      BatteryState(usbVoltage: 12.5, notSupportedCharger: true, charging: true),
    )!;
    expect(status.level, isNull);
    expect(status.warning, isTrue);
    expect(status.charging, isFalse);
    expect(status.details, 'Unsupported charger\nUSB supply 12.50 V');
    expect(powerStatus(caps, BatteryState()), isNull);
    expect(
      powerStatus(ResponseCapabilitiesGet(), BatteryState(level: 100)),
      isNull,
    );
  });

  test(
    'connected charger is distinct from charging and unsupported sensors stay hidden',
    () {
      final caps = ResponseCapabilitiesGet(battery: true);
      final state = BatteryState(
        level: 58,
        chargerConnected: true,
        batteryVoltage: 15.073,
        batteryTemperature: 25.5,
        usbVoltage: 17,
      );
      final status = powerStatus(caps, state)!;
      expect(
        status.details,
        'Battery 58%\nCharger connected\nBattery voltage 15.07 V',
      );
      expect(status.charging, isFalse);
      caps.batteryTemperatureMeasure = true;
      caps.usbVoltageMeasure = true;
      state.charging = true;
      state.lowVoltageDetected = true;
      final updated = powerStatus(caps, state)!;
      expect(updated.details, contains('25.5 °C'));
      expect(updated.details, contains('17.00 V'));
      expect(updated.charging, isTrue);
      expect(updated.warning, isTrue);
    },
  );

  test(
    'unknown public-info RPC leaves power polling usable and skips later probes',
    () {
      fakeAsync((clock) {
        final calls = <rpc.Request_Params>[];
        final telemetry = HandyTelemetry((req) async {
          calls.add(req.whichParams());
          if (req.hasRequestBatteryGet()) return battery(58);
          return rpc.Response(
            error: rpc.Error(
              code: HandyErrorCodes.ERROR_UNKNOWN_REQUEST_TYPE.value,
            ),
          );
        });
        telemetry.start(ResponseCapabilitiesGet(battery: true, slider: 1));
        clock.elapse(const Duration(seconds: 7));
        expect(telemetry.power.value?.level, 58);
        expect(telemetry.details.value, isEmpty);
        expect(calls, [
          rpc.Request_Params.requestBatteryGet,
          rpc.Request_Params.requestPublicInfoGet,
          rpc.Request_Params.requestBatteryGet,
          rpc.Request_Params.requestBatteryGet,
        ]);
        telemetry.dispose();
        clock.elapse(const Duration(seconds: 30));
        expect(calls, hasLength(4));
      });
    },
  );
  test(
    'slow reads never overlap, timeouts recover and disposal ignores late replies',
    () {
      fakeAsync((clock) {
        final reads = <Completer<rpc.Response?>>[];
        final telemetry = HandyTelemetry((req) async {
          if (!req.hasRequestBatteryGet()) return null;
          final result = Completer<rpc.Response?>();
          reads.add(result);
          return result.future;
        });
        telemetry.start(ResponseCapabilitiesGet(battery: true));
        clock.elapse(const Duration(seconds: 7));
        expect(reads, hasLength(1));
        reads.single.completeError(TimeoutException('dropped'));
        clock.elapse(const Duration(seconds: 3));
        reads.last.complete(battery(55));
        clock.flushMicrotasks();
        expect(telemetry.power.value?.level, 55);
        for (var i = 1; i <= 3; i++) {
          clock.elapse(const Duration(seconds: 3));
          reads.last.complete(null);
          clock.flushMicrotasks();
          expect(telemetry.power.value?.level, i == 3 ? null : 55);
        }
        clock.elapse(const Duration(seconds: 14));
        expect(reads, hasLength(5));
        clock.elapse(const Duration(seconds: 1));
        expect(reads, hasLength(6));
        telemetry.batteryChanged(BatteryState(level: 56));
        expect(telemetry.power.value?.level, 56);
        telemetry.dispose();
        reads.last.complete(battery(11));
        clock.elapse(const Duration(seconds: 30));
        expect(telemetry.power.value?.level, 56);
        expect(reads, hasLength(6));
      });
    },
  );
  for (final mask in [1, 32]) {
    test(
      'FW 4.4 shows the modified Fluid profile with calibration mask $mask',
      () {
        fakeAsync((clock) {
          final telemetry = HandyTelemetry((req) async {
            final reply = switch (req.whichParams()) {
              rpc.Request_Params.requestPublicInfoGet => rpc.Response(
                responsePublicInfoGet: ResponsePublicInfoGet(
                  fwVersion: '4.4.0',
                  hwModelNumber: 2,
                  hwModelVariantNumber: 1,
                ),
              ),
              rpc.Request_Params.requestSlideProfileGet => rpc.Response(
                responseSlideProfileGet: ResponseSlideProfileGet(
                  profile: SlideProfile.SLIDE_PROFILE_FLUID,
                  modified: true,
                ),
              ),
              rpc.Request_Params.requestFfCalibrationGet => rpc.Response(
                responseFfCalibrationGet: ResponseFfCalibrationGet(
                  state: FfCalibrationState(applied: true, profileMask: mask),
                ),
              ),
              _ => fail('Unexpected request ${req.whichParams()}'),
            };
            return rpc.Response.fromBuffer(reply.writeToBuffer());
          });
          telemetry.start(ResponseCapabilitiesGet(slider: 1));
          clock.flushMicrotasks();
          expect(telemetry.details.value, contains('Firmware 4.4.0'));
          expect(telemetry.details.value, contains('fluid (modified)'));
          expect(
            telemetry.details.value,
            contains(
              mask == 32 ? 'Calibration active' : 'Calibration inactive',
            ),
          );
          expect(telemetry.power.value, isNull);
          telemetry.dispose();
        });
      },
    );
  }
}
