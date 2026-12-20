import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/bluetooth_connector.dart';
import 'package:syncopathy/player/handy_ble.dart';
import 'package:universal_ble/universal_ble.dart';

class _SilentPlatform extends UniversalBlePlatform {
  bool failWrite = false;
  Response? publicReply;
  Response? Function(Request)? onRequest;
  int disconnects = 0;
  final requests = <Request_Params>[];

  @override
  bool get hasAddressDeviceIds => false;

  @override
  Future<void> setNotifiable(
    String deviceId,
    String service,
    String characteristic,
    BleInputProperty property,
  ) async {}

  @override
  Future<void> writeValue(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
    BleOutputProperty property,
  ) async {
    final req = RpcMessage.fromBuffer(value).request;
    requests.add(req.whichParams());
    final response = req.hasRequestPublicInfoGet()
        ? publicReply
        : onRequest?.call(req);
    if (response != null) {
      response.id = req.id;
      final reply = RpcMessage(
        type: MessageType.MESSAGE_TYPE_RESPONSE,
        response: response,
      );
      updateCharacteristicValue(
        deviceId,
        HandyBle.rxUuid,
        reply.writeToBuffer(),
        null,
      );
    }
    if (failWrite) throw StateError('link lost during write');
    // Reproduce a browser write that completes without any notification.
  }

  @override
  Future<BleConnectionState> getConnectionState(String deviceId) async =>
      BleConnectionState.connected;

  @override
  Future<void> disconnect(String deviceId) async {
    disconnects++;
    updateConnection(deviceId, false);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _SilentPlatform platform;
  late HandyBle ble;
  setUp(() {
    platform = _SilentPlatform();
    UniversalBle.setInstance(platform);
    final device = BleDevice(deviceId: 'fixture', name: null);
    BleCharacteristic characteristic(
      String uuid,
      CharacteristicProperty property,
    ) => BleCharacteristic.withMetaData(
      deviceId: device.deviceId,
      serviceId: HandyBle.serviceUuid,
      uuid: uuid,
      properties: [property],
      descriptors: [],
    );
    final link = BtDevice(
      device,
      characteristic(
        HandyBle.txUuid,
        CharacteristicProperty.writeWithoutResponse,
      ),
      characteristic(HandyBle.rxUuid, CharacteristicProperty.notify),
    );
    ble = HandyBle(link, signal(0), signal(100));
    addTearDown(ble.dispose);
  });
  test(
    '4.4 verifies once and accepts speed changes only for the stopped stream',
    () async {
      platform.publicReply = Response(
        responsePublicInfoGet: ResponsePublicInfoGet(
          fwVersion: '4.4.0+ff286564',
        ),
      );
      var state = HspState(
        streamId: 7,
        playState: HspPlayState.HSP_STATE_STOPPED,
      );
      platform.onRequest = (req) => switch (req.whichParams()) {
        Request_Params.requestSliderStrokeGet => Response(
          responseSliderStrokeGet: ResponseSliderStrokeGet(min: 0.1, max: 0.9),
        ),
        Request_Params.requestCapabilitiesGet => Response(
          responseCapabilitiesGet: ResponseCapabilitiesGet(),
        ),
        Request_Params.requestClockOffsetGet => Response(
          responseClockOffsetGet: ResponseClockOffsetGet(time: 123),
        ),
        Request_Params.requestClockOffsetSet => Response(
          responseClockOffsetSet: ResponseClockOffsetSet(),
        ),
        Request_Params.requestHspStateGet => Response(
          responseHspStateGet: ResponseHspStateGet(state: state),
        ),
        Request_Params.requestHspScriptSpeedSet => Response(
          responseHspScriptSpeedSet: ResponseHspScriptSpeedSet(state: state),
        ),
        Request_Params.requestSlideSnapshotGet => Response(
          responseSlideSnapshotGet: ResponseSlideSnapshotGet(
            valid: true,
            position: 61.5,
          ),
        ),
        _ => Response(error: Error(code: 1)),
      };
      await ble.init();
      expect(platform.requests.take(3), [
        Request_Params.requestPublicInfoGet,
        Request_Params.requestSliderStrokeGet,
        Request_Params.requestCapabilitiesGet,
      ]);
      expect(
        platform.requests.where(
          (r) => r == Request_Params.requestPublicInfoGet,
        ),
        hasLength(1),
      );
      expect(
        platform.requests,
        isNot(contains(Request_Params.requestSliderStrokeSet)),
      );
      expect(ble.telemetry.details.value, contains('4.4.0+ff286564'));
      await ble.hspStateGet();
      expect(
        await ble.hspScriptSpeedSet(true),
        isFalse,
        reason: 'mode not echoed',
      );
      state
        ..scriptSpeed = true
        ..streamId = 8;
      expect(
        await ble.hspScriptSpeedSet(true),
        isFalse,
        reason: 'wrong stream',
      );
      expect(ble.hspState.value!.scriptSpeed, isFalse);
      state.streamId = 7;
      expect(await ble.hspScriptSpeedSet(true), isTrue);
      expect(ble.hspState.value!.scriptSpeed, isTrue);
      state.playState = HspPlayState.HSP_STATE_PLAYING;
      await ble.hspStateGet();
      expect(await ble.hspScriptSpeedSet(false), isFalse);
      expect(platform.requests.last, Request_Params.requestHspStateGet);
      expect((await ble.slideSnapshotGet())?.position, 61.5);
    },
  );

  test(
    'script speed requires a stopped stream before sending a request',
    () async {
      expect(await ble.hspScriptSpeedSet(true), isFalse);
      expect(platform.requests, isEmpty);
    },
  );

  for (final (label, reply, reason) in [
    (
      '4.3 unknown request',
      Response(
        error: Error(code: HandyErrorCodes.ERROR_UNKNOWN_REQUEST_TYPE.value),
      ),
      'Update',
    ),
    (
      'reported 4.3',
      Response(
        responsePublicInfoGet: ResponsePublicInfoGet(fwVersion: '4.3.8'),
      ),
      '4.3.8',
    ),
    (
      'missing version',
      Response(responsePublicInfoGet: ResponsePublicInfoGet()),
      'verify',
    ),
    ('unexpected reply', Response(), 'verify'),
    ('device error', Response(error: Error(code: 1)), 'verify'),
  ]) {
    test(
      'rejects $label before stroke reads, clock sync or playback',
      () async {
        platform.publicReply = reply;
        await expectLater(
          ble.init(),
          throwsA(
            isA<HandyFirmwareException>().having(
              (e) => e.message,
              'reason',
              contains(reason),
            ),
          ),
        );
        expect(platform.requests, [Request_Params.requestPublicInfoGet]);
      },
    );
  }
  test(
    'missing first notification names the RPC and never starts playback',
    () async {
      await expectLater(
        ble.init(),
        throwsA(
          isA<HandyReplyTimeout>().having(
            (e) => e.message,
            'RPC',
            contains('requestPublicInfoGet'),
          ),
        ),
      );
      expect(platform.requests, [Request_Params.requestPublicInfoGet]);
      await ble.dispose();
      expect(ble.isConnected.value, isFalse);
      expect(platform.disconnects, 1);
    },
  );
  test(
    'failed write clears connected and shares teardown with observers',
    () async {
      platform.failWrite = true;
      Future<void>? observer;
      final stop = effect(() {
        if (!ble.isConnected.value) observer = ble.dispose();
      });
      addTearDown(stop);
      await ble.init();
      expect(ble.isConnected.value, isFalse);
      expect(observer, same(ble.dispose()));
      await observer;
      expect(platform.disconnects, 1);
      expect(platform.requests, [Request_Params.requestPublicInfoGet]);
    },
  );
}
