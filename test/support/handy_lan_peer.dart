import 'dart:async';
import 'dart:io';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';

class HandyLanPeer {
  final WebSocket socket;
  final commands = <Request>[];
  final time = Completer<Response>();
  final playing = Completer<void>();
  final stopped = Completer<void>();
  ConnectionMode mode = ConnectionMode.CONNECTION_MODE_WIFI_AND_BLE;
  ServerSettings? server;
  bool dropOnRestore = false;
  bool ignoreWifiOnly = false;

  HandyLanPeer(this.socket, {String firmware = '4.4.0', this.server}) {
    socket.listen((bytes) {
      final message = RpcMessage.fromBuffer(bytes as List<int>);
      if (message.hasResponse()) {
        time.complete(message.response);
        return;
      }
      final req = message.request;
      commands.add(req);
      final reply = Response(id: req.id);
      switch (req.whichParams()) {
        case Request_Params.requestConnectionModeGet:
          reply.responseConnectionModeGet = ResponseConnectionModeGet(
            mode: mode,
          );
        case Request_Params.requestConnectionModeSet:
          if (!ignoreWifiOnly) mode = req.requestConnectionModeSet.mode;
        case Request_Params.requestSettingsServerGet:
          reply.responseSettingsServerGet = server!;
        case Request_Params.requestSettingsServerSet:
          server = ServerSettings(
            environment: req.requestSettingsServerSet.environment,
          );
          if (dropOnRestore) {
            unawaited(socket.close());
            return;
          }
        case Request_Params.requestPublicInfoGet:
          reply.responsePublicInfoGet = ResponsePublicInfoGet(
            fwVersion: firmware,
          );
        case Request_Params.requestSliderStrokeGet:
          reply.responseSliderStrokeGet = ResponseSliderStrokeGet(
            min: 0.1,
            max: 0.9,
          );
        case Request_Params.requestCapabilitiesGet:
          reply.responseCapabilitiesGet = ResponseCapabilitiesGet();
        case Request_Params.requestClockOffsetGet:
          reply.responseClockOffsetGet = ResponseClockOffsetGet(time: 100);
        case Request_Params.requestClockOffsetSet:
          reply.responseClockOffsetSet = ResponseClockOffsetSet();
        case Request_Params.requestModeSet:
          reply.responseModeSet = ResponseModeSet(
            mode: req.requestModeSet.mode,
          );
        case Request_Params.requestHspSetup:
          reply.responseHspSetup = ResponseHspSetup(
            state: HspState(
              streamId: req.requestHspSetup.streamId,
              maxPoints: 100,
              playState: HspPlayState.HSP_STATE_STOPPED,
            ),
          );
        case Request_Params.requestHspPlay:
          playing.complete();
        case Request_Params.requestStopCurrentMode:
          stopped.complete();
        case Request_Params.requestBatteryGet:
          return; // Hold a request open until disconnection.
        default:
          break;
      }
      socket.add(
        RpcMessage(
          type: MessageType.MESSAGE_TYPE_RESPONSE,
          response: reply,
        ).writeToBuffer(),
      );
    });
  }
}
