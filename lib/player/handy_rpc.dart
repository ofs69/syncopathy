import 'dart:async';
import 'dart:math';

import 'package:fixnum/fixnum.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/helper/debouncer.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/player/handy_native_hsp_mixin.dart';
import 'package:syncopathy/player/handy_telemetry.dart';

/// Native commands shared by BLE and LAN. Each transport owns its framing,
/// clock estimation and request lifetime.
abstract class HandyRpc with EffectDispose implements IHspCommands {
  static const maxInt32 = 2147483647;
  int serverTime();
  Future<Response?> sendRequestFuture(Request request);
  void sendRequest(Request request);

  ReadonlySignal<HspState?> get hspState => _hspState;
  final Signal<HspState?> _hspState = signal(null);

  late final telemetry = HandyTelemetry(sendRequestFuture);

  final Signal<int> _strokeRangeMin;
  final Signal<int> _strokeRangeMax;

  // Called when threshold is reached or starving
  Function(bool)? hspThresholdReached; // bool = starving
  // Called when paused on starving notification is received
  Function()? hspPausedOnStarving;

  Function()? hspLooped;

  HandyRpc(this._strokeRangeMin, this._strokeRangeMax);
  final _applyStrokeRangeDebouncer = Debouncer(milliseconds: 500);
  bool _disposed = false;

  void disposeRpc() {
    _disposed = true;
    effectDispose();
    telemetry.dispose();
    _applyStrokeRangeDebouncer.dispose();
  }

  Future<void> syncStroke() async {
    final range = await sliderStrokeGet();
    if (_disposed) return;
    if (range != null) {
      batch(() {
        _strokeRangeMin.value = range.$1;
        _strokeRangeMax.value = range.$2;
      });
    }
    // Only user changes should write the range. Starting the debounce in
    // the constructor can overwrite the device before a slow read completes.
    var initial = true;
    effectAdd([
      effect(() {
        final min = _strokeRangeMin.value;
        final max = _strokeRangeMax.value;
        if (!initial) {
          _applyStrokeRangeDebouncer.run(() async {
            try {
              await sliderStrokeSet(min, max);
            } on TimeoutException {
              Logger.warning('Handy did not acknowledge the stroke range.');
            }
          });
        }
        initial = false;
      }),
    ]);
  }

  void handleNotification(RpcMessage message) {
    switch (message.notification.whichNotification()) {
      // HSP NOTIFICATIONS
      case Notification_Notification.notificationHspThresholdReached:
        _hspState.value =
            message.notification.notificationHspThresholdReached.state;
        hspThresholdReached?.call(false);
        break;
      case Notification_Notification.notificationHspStateChanged:
        _hspState.value =
            message.notification.notificationHspStateChanged.state;
        break;
      case Notification_Notification.notificationHspLooping:
        _hspState.value = message.notification.notificationHspLooping.state;
        hspLooped?.call();
        break;
      case Notification_Notification.notificationHspStarving:
        _hspState.value = message.notification.notificationHspStarving.state;
        hspThresholdReached?.call(true);
        break;
      case Notification_Notification.notificationHspResumedOnNonStarving:
        _hspState.value =
            message.notification.notificationHspResumedOnNonStarving.state;
        break;
      case Notification_Notification.notificationHspPausedOnStarving:
        _hspState.value =
            message.notification.notificationHspPausedOnStarving.state;
        hspPausedOnStarving?.call();
        break;

      case Notification_Notification.notificationBatteryChanged:
        final update = message.notification.notificationBatteryChanged;
        if (update.hasState()) telemetry.batteryChanged(update.state);
        break;

      // UNHANDLED NOTIFICATION
      default:
        break;
    }
  }

  Future<(int, int)?> sliderStrokeGet() async {
    final request = RequestSliderStrokeGet();
    final response = await sendRequestFuture(
      Request(requestSliderStrokeGet: request),
    );
    if (response != null && response.hasResponseSliderStrokeGet()) {
      final get = response.responseSliderStrokeGet;
      final min = (get.min * 100.0).round().clamp(0, 100);
      final max = (get.max * 100.0).round().clamp(0, 100);
      return (min, max);
    }
    return null;
  }

  Future<(int, int)?> sliderStrokeSet(int min, int max) async {
    final request = RequestSliderStrokeSet(
      min: (min / 100.0).clamp(0.0, 1.0),
      max: (max / 100.0).clamp(0.0, 1.0),
    );
    final response = await sendRequestFuture(
      Request(requestSliderStrokeSet: request),
    );
    if (response != null && response.hasResponseSliderStrokeSet()) {
      final get = response.responseSliderStrokeSet;
      final min = (get.min * 100.0).round().clamp(0, 100);
      final max = (get.max * 100.0).round().clamp(0, 100);
      return (min, max);
    }
    return null;
  }

  /// Samples physical position and speed independently of the HSP script clock.
  Future<ResponseSliderStateGet?> sliderStateGet() async {
    final response = await sendRequestFuture(
      Request(requestSliderStateGet: RequestSliderStateGet()),
    );
    if (response == null ||
        response.hasError() ||
        !response.hasResponseSliderStateGet()) {
      return null;
    }
    return response.responseSliderStateGet;
  }

  /// Samples one regulator tick. Check valid and timeUs before comparing
  /// position with the script, since an idle motor can repeat an old tick.
  Future<ResponseSlideSnapshotGet?> slideSnapshotGet() async {
    final response = await sendRequestFuture(
      Request(requestSlideSnapshotGet: RequestSlideSnapshotGet()),
    );
    if (response == null ||
        response.hasError() ||
        !response.hasResponseSlideSnapshotGet()) {
      return null;
    }
    return response.responseSlideSnapshotGet;
  }

  Future<HspState?> hspStateGet() async {
    final request = RequestHspStateGet();
    final response = await sendRequestFuture(
      Request(requestHspStateGet: request),
    );
    if (response != null && response.hasResponseHspStateGet()) {
      final hspState = response.responseHspStateGet.state;
      return hspState;
    }
    return null;
  }

  /// Session-only setting for controlled playback comparisons. Every HSP
  /// setup resets it. Verify the device echo before starting the script.
  Future<bool> hspScriptSpeedSet(bool enabled) async {
    final stream = _hspState.value;
    if (stream == null || stream.playState != HspPlayState.HSP_STATE_STOPPED) {
      return false;
    }
    final reply = await sendRequestFuture(
      Request(
        requestHspScriptSpeedSet: RequestHspScriptSpeedSet(
          scriptSpeed: enabled,
        ),
      ),
    );
    if (reply == null ||
        reply.hasError() ||
        !reply.responseHspScriptSpeedSet.hasState() ||
        !identical(stream, _hspState.value)) {
      return false;
    }
    final state = reply.responseHspScriptSpeedSet.state;
    if (state.streamId != stream.streamId ||
        state.playState != HspPlayState.HSP_STATE_STOPPED ||
        state.scriptSpeed != enabled) {
      return false;
    }
    _hspState.value = state;
    return true;
  }

  @override
  void positionWithDuration(double relPos, int moveOverTimeMs) {
    final request = RequestHdspXpTSet(
      xp: relPos,
      t: moveOverTimeMs,
      stopOnTarget: true,
    );
    sendRequest(Request(requestHdspXpTSet: request));
  }

  void handleResult(Response response) {
    switch (response.whichResult()) {
      case Response_Result.responseHspStateGet:
        _hspState.value = response.responseHspStateGet.state;
        break;
      case Response_Result.responseHspSetup:
        _hspState.value = response.responseHspSetup.state;
        break;
      case Response_Result.responseHspFlush:
        _hspState.value = response.responseHspFlush.state;
        break;
      case Response_Result.responseHspAdd:
        _hspState.value = response.responseHspAdd.state;
        break;
      case Response_Result.responseHspPlay:
        _hspState.value = response.responseHspPlay.state;
        break;
      case Response_Result.responseHspResume:
        _hspState.value = response.responseHspResume.state;
        break;
      case Response_Result.responseHspPause:
        _hspState.value = response.responseHspPause.state;
        break;
      case Response_Result.responseHspCurrentTimeSet:
        _hspState.value = response.responseHspCurrentTimeSet.state;
        break;
      case Response_Result.responseHspLoopSet:
        _hspState.value = response.responseHspLoopSet.state;
        break;
      case Response_Result.responseHspStop:
        _hspState.value = response.responseHspStop.state;
        break;
      default:
    }
  }

  @override
  void hspSetup({int? streamId}) {
    streamId ??= Random().nextInt(maxInt32);
    final request = RequestHspSetup(streamId: streamId);
    sendRequest(Request(requestHspSetup: request));
  }

  @override
  void hspFlush() {
    final request = RequestHspFlush();
    sendRequest(Request(requestHspFlush: request));
  }

  @override
  void hspAdd(
    List<FunscriptAction> points, {
    required bool flush,
    required int? tailPointStreamIndex,
    required int? tailPointThreshold,
  }) {
    final request = RequestHspAdd(
      points: points.map((a) => Point(t: a.at, x: a.pos)).toList(),
      flush: flush,
      tailPointStreamIndex: tailPointStreamIndex,
      tailPointThreshold: tailPointThreshold,
    );
    sendRequest(Request(requestHspAdd: request));
  }

  @override
  void hspPlay({
    required int startTime,
    required double playbackRate,
    required bool loop,
    required bool pauseOnStarving,
  }) {
    final request = RequestHspPlay(
      startTime: startTime,
      loop: loop,
      pauseOnStarving: pauseOnStarving,
      playbackRate: playbackRate,
      serverTime: Int64(serverTime()),
    );
    sendRequest(Request(requestHspPlay: request));
  }

  @override
  void hspResume() {
    final request = RequestHspResume(pickUp: false);
    sendRequest(Request(requestHspResume: request));
  }

  @override
  void hspPause() {
    final request = RequestHspPause();
    sendRequest(Request(requestHspPause: request));
  }

  @override
  void hspCurrentTimeSet({required int currentTime, required double filter}) {
    final request = RequestHspCurrentTimeSet(
      currentTime: currentTime,
      serverTime: Int64(serverTime()),
      filter: filter,
    );
    sendRequest(Request(requestHspCurrentTimeSet: request));
  }

  @override
  void hspStop() {
    final request = RequestHspStop();
    sendRequest(Request(requestHspStop: request));
  }

  @override
  void hspLoop(bool loop) {
    final request = RequestHspLoopSet(loop: loop);
    sendRequest(Request(requestHspLoopSet: request));
  }

  Future<ResponseClockOffsetGet?> getClockOffset() async {
    final request = RequestClockOffsetGet();
    final response = await sendRequestFuture(
      Request(requestClockOffsetGet: request),
    );
    if (response != null && response.hasResponseClockOffsetGet()) {
      final get = response.responseClockOffsetGet;
      return get;
    }
    return null;
  }

  Future<ResponseClockOffsetSet?> setClockOffset(int offset, {int? rtd}) async {
    final request = RequestClockOffsetSet(clockOffset: Int64(offset), rtd: rtd);
    final response = await sendRequestFuture(
      Request(requestClockOffsetSet: request),
    );
    if (response != null && response.hasResponseClockOffsetSet()) {
      final set = response.responseClockOffsetSet;
      return set;
    }
    return null;
  }

  Future<ResponseCapabilitiesGet?> getCapabilities() async {
    final request = RequestCapabilitiesGet();
    final response = await sendRequestFuture(
      Request(requestCapabilitiesGet: request),
    );
    if (response != null && response.hasResponseCapabilitiesGet()) {
      final caps = response.responseCapabilitiesGet;
      return caps;
    }
    return null;
  }
}
