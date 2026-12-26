import 'package:syncopathy/player/handy_native_hsp_mixin.dart';
import 'package:syncopathy/player/handy_web_backend_base.dart';
import 'package:syncopathy/player/player_backend_type.dart';

class HandyNativeHspWebBackend extends HandyWebBackendBase
    with HandyNativeHspMixin {
  HandyNativeHspWebBackend({
    required super.timesource,
    required super.currentlyOpen,
    required super.settingsModel,
    required super.batteryModel,
    required super.webSettings,
  }) : super(backendType: PlayerBackendType.handyStrokerStreamingWeb) {
    effectAdd(addEffects());
  }

  // Every change is a request to a rate-limited server and takes longer to get
  // to the device.
  @override
  Duration get manualUpdateInterval => const Duration(milliseconds: 500);
  @override
  Duration get manualLead => const Duration(milliseconds: 600);

  @override
  Future<void> tryConnect() async {
    await super.tryConnect();
    if (!connected.value) return;
    hspThresholdReachedHandler = handleThresholdReached;
    hspLoopedHandler = handleLoop;
    hspSetup();
  }
}
