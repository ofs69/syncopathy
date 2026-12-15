import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/player/handy_native_hsp_mixin.dart';

import '../support/fake_hsp_device.dart';

void main() {
  test('4.4 stopped snapshots retain buffer and threshold metadata', () {
    for (final count in [15, 30, 45]) {
      final reply = HspState(
        playState: HspPlayState.HSP_STATE_STOPPED,
        points: count,
        maxPoints: 100000,
        lastPointTime: (count - 1) * 1000,
        tailPointStreamIndex: count,
        tailPointStreamIndexThreshold: count - 15,
      );
      final state = HspStateAdapter.fromNativeState(
        HspState.fromBuffer(reply.writeToBuffer()),
      );
      expect(state.playState, HspStateAdapterPlayState.hspStateStopped);
      expect(state.maxPoints, 100000);
      expect(state.points, count);
      expect(state.lastPointTime, (count - 1) * 1000);
      expect(state.tailPointStreamIndex, count);
      expect(state.tailPointStreamIndexThreshold, count - 15);
    }
  });

  test(
    'simulated 4.4 clock filters corrections and preserves fractional time',
    () {
      final device = FakeHspDevice(
        random: Random(0),
        minLatencyMs: 0,
        maxLatencyMs: 0,
      );
      device.hspSetup(streamId: 1);
      device.hspPlay(
        startTime: 0,
        playbackRate: 0.75,
        loop: false,
        pauseOnStarving: false,
      );
      for (var t = 0; t <= 1000; t++) {
        device.advanceTo(t);
      }
      expect(device.currentTime, 750);
      device.hspCurrentTimeSet(currentTime: 850, filter: 0.9);
      device.advanceTo(1000);
      expect(device.currentTime, 840);
      device.hspCurrentTimeSet(currentTime: 800, filter: 0);
      device.advanceTo(1000);
      expect(device.currentTime, 820);
      device.hspCurrentTimeSet(currentTime: 800, filter: 0.5);
      device.advanceTo(1000);
      expect(device.currentTime, 810);
    },
  );

  test('simulated loop, starvation, refill and setup reset', () {
    final device = FakeHspDevice(
      random: Random(0),
      minLatencyMs: 0,
      maxLatencyMs: 0,
    );
    final events = <bool>[];
    device.onThresholdReached = events.add;
    device.hspSetup(streamId: 1);
    device.hspAdd(
      [
        for (final at in [0, 1000]) FunscriptAction(at: at, pos: 50),
      ],
      flush: true,
      tailPointStreamIndex: 2,
      tailPointThreshold: 1,
    );
    device.hspPlay(
      startTime: 0,
      playbackRate: 1,
      loop: true,
      pauseOnStarving: true,
    );
    device.advanceTo(0);
    device.advanceTo(1050);
    expect(device.currentTime, 50);
    device.hspLoop(false);
    device.advanceTo(1050);
    device.advanceTo(2100);
    expect(device.playState, HspStateAdapterPlayState.hspStateStarving);
    expect(events.where((e) => e), hasLength(1));
    device.hspAdd(
      [FunscriptAction(at: 2000, pos: 50)],
      flush: false,
      tailPointStreamIndex: 3,
      tailPointThreshold: 2,
    );
    device.advanceTo(2100);
    expect(device.playState, HspStateAdapterPlayState.hspStatePlaying);
    device.hspSetup(streamId: 2);
    device.advanceTo(2100);
    expect(device.snapshot().points, 0);
    expect(device.snapshot().currentTime, 0);
    expect(device.snapshot().tailPointStreamIndexThreshold, 0);
    expect(device.snapshot().pauseOnStarving, isFalse);
  });
}
