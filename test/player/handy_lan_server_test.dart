@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/generated/notifications.pb.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/lan/handy_lan_pairing.dart';
import 'package:syncopathy/player/lan/handy_lan_server.dart';

import '../support/handy_lan_peer.dart';

void main() {
  late HandyLanServer server;
  late String url;
  late Completer<HandyLanSession> ready;
  late Completer<Object?> lost;
  final min = signal(0);
  final max = signal(100);
  setUp(() async {
    ready = Completer();
    lost = Completer();
    final path = HandyPairing.newPath();
    server = await HandyLanServer.bind(
      host: '127.0.0.1',
      port: 0,
      path: path,
      minStroke: min,
      maxStroke: max,
      onAttached: () {},
      onReady: (s) => ready.complete(s),
      onLost: (error) => lost.complete(error),
    );
    url = 'ws://127.0.0.1:${server.port}$path';
    addTearDown(server.close);
  });

  test('only the paired path accepts a single non-browser peer', () async {
    await expectLater(
      WebSocket.connect('${url}x'),
      throwsA(isA<WebSocketException>()),
    );
    await expectLater(
      WebSocket.connect(url, headers: {'Origin': 'https://example.test'}),
      throwsA(isA<WebSocketException>()),
    );
    final peer = HandyLanPeer(await WebSocket.connect('$url?device=fixture'));
    await ready.future;
    await expectLater(
      WebSocket.connect(url),
      throwsA(isA<WebSocketException>()),
    );
    expect(peer.commands.first.hasRequestPublicInfoGet(), isTrue);
  });

  test(
    'a malformed frame stops the active mode and clears the session',
    () async {
      final peer = HandyLanPeer(await WebSocket.connect(url));
      final session = await ready.future;
      peer.socket.add('unexpected text');
      expect(await lost.future, isA<FormatException>());
      expect(session.closed, isTrue);
      await peer.stopped.future;
    },
  );

  test('home and playback switch firmware modes in command order', () async {
    final peer = HandyLanPeer(await WebSocket.connect(url));
    final link = await ready.future;
    link.positionWithDuration(0.5, 800);
    link.hspSetup(streamId: 2);
    await link.getClockOffset();
    final calls = peer.commands;
    final home = calls.indexWhere((r) => r.hasRequestHdspXpTSet());
    expect(calls[home - 1].requestModeSet.mode, Mode.MODE_HDSP);
    expect(calls[home + 1].requestModeSet.mode, Mode.MODE_HSP);
    expect(calls[home + 2].requestHspSetup.streamId, 2);
    expect(link.hspState.value?.streamId, 2);
  });

  test(
    'binary RPC checks firmware, syncs clocks, streams HSP and stops on close',
    () async {
      final peer = HandyLanPeer(await WebSocket.connect(url));
      final link = await ready.future;
      expect((min.value, max.value), (10, 90));
      expect(peer.commands.any((r) => r.hasRequestSliderStrokeSet()), isFalse);
      expect(peer.commands.last.requestModeSet.mode, Mode.MODE_HSP);
      final sync = peer.commands.singleWhere(
        (r) => r.hasRequestClockOffsetSet(),
      );
      expect(
        sync.requestClockOffsetSet.clockOffset.toInt(),
        closeTo(link.serverTime() - 100, 1000),
      );
      peer.socket.add(
        RpcMessage(
          type: MessageType.MESSAGE_TYPE_REQUEST,
          request: Request(
            id: 123,
            requestServerTimeGet: RequestServerTimeGet(),
          ),
        ).writeToBuffer(),
      );
      final time = await peer.time.future;
      expect(time.id, 123);
      expect(
        time.responseServerTimeGet.time.toInt(),
        closeTo(link.serverTime(), 500),
      );
      link.hspSetup(streamId: 7);
      link.hspAdd(
        [FunscriptAction(at: 345, pos: 64)],
        flush: true,
        tailPointStreamIndex: 1,
        tailPointThreshold: 0,
      );
      link.hspPlay(
        startTime: 123,
        playbackRate: 1,
        loop: false,
        pauseOnStarving: false,
      );
      await peer.playing.future;
      expect(
        peer.commands.map((r) => r.id).toSet().length,
        peer.commands.length,
      );
      final add = peer.commands
          .singleWhere((r) => r.hasRequestHspAdd())
          .requestHspAdd;
      expect((add.points.single.t, add.points.single.x), (345, 64));
      final threshold = Completer<bool>();
      link.hspThresholdReached = threshold.complete;
      peer.socket.add(
        RpcMessage(
          type: MessageType.MESSAGE_TYPE_NOTIFICATION,
          notification: Notification(
            notificationHspThresholdReached: NotificationHspThresholdReached(
              state: HspState(streamId: 7, points: 3),
            ),
          ),
        ).writeToBuffer(),
      );
      expect(await threshold.future, isFalse);
      expect(link.hspState.value?.points, 3);
      await server.close();
      expect(peer.stopped.isCompleted, isTrue);
    },
  );

  test('loss clears pending requests and permits a fresh handshake', () async {
    final peer = HandyLanPeer(await WebSocket.connect(url));
    final link = await ready.future;
    final pending = link.getClockOffset();
    await pending;
    final pendingBattery = link.sendRequestFuture(
      Request(requestBatteryGet: RequestBatteryGet()),
    );
    await peer.socket.close();
    await lost.future;
    expect(await pendingBattery, isNull);
    expect(link.closed, isTrue);
    ready = Completer();
    HandyLanPeer(await WebSocket.connect(url));
    expect(await ready.future, isNot(same(link)));
  });

  test('rejects unsupported firmware before any device writes', () async {
    final peer = HandyLanPeer(await WebSocket.connect(url), firmware: '4.3.0');
    expect(await lost.future, isA<HandyFirmwareException>());
    expect(ready.isCompleted, isFalse);
    expect(peer.commands, hasLength(1));
  });
}
