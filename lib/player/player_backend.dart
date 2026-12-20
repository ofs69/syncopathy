import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/player/player_backend_type.dart';

class ActionBuffer {
  static const int maxBufferSize = 15;
  final int id;
  final List<FunscriptAction> allActions;
  final int startIndex;
  final int endIndex;

  int get tailPointIndex => (id * maxBufferSize) + (endIndex - startIndex);
  int get tailPointThreshold => (id * maxBufferSize);
  int get bufferLength => endIndex - startIndex;

  ActionBuffer({
    required this.id,
    required this.allActions,
    required this.startIndex,
    required this.endIndex,
  });

  List<FunscriptAction> toActions() => allActions.sublist(startIndex, endIndex);

  static ActionBuffer? fromActions(
    int bufferIndex,
    List<FunscriptAction> actions,
  ) {
    final startIndex = bufferIndex * ActionBuffer.maxBufferSize;
    final endIndex = min(
      startIndex + ActionBuffer.maxBufferSize,
      actions.length,
    );
    if (endIndex - startIndex < 0 || startIndex < 0) {
      return null;
    }
    return ActionBuffer(
      id: bufferIndex,
      allActions: actions,
      startIndex: startIndex,
      endIndex: endIndex,
    );
  }

  static ActionBuffer? fromActionsIndex(
    int actionIndex,
    List<FunscriptAction> actions,
  ) {
    final bufferId = actionIndex ~/ ActionBuffer.maxBufferSize;
    return ActionBuffer.fromActions(bufferId, actions);
  }
}

abstract class PlayerBackend with EffectDispose {
  ReadonlySignal<bool> get connected;
  ReadonlySignal<bool> get isConnecting;

  bool get isBluetooth;

  /// Optional guided setup and progress text for the toolbar.
  VoidCallback? setupAction(BuildContext context) => null;
  String get setupLabel => 'Set up LAN';
  String? get connectionProgress => null;
  bool get canCancelConnection => true;
  String get disconnectMessage => isBluetooth
      ? 'Reconnecting requires scanning for the device again.'
      : 'Playback on the device will stop. You can reconnect at any time.';

  final PlayerBackendType backendType;

  // HACK: this should be readonly
  final Signal<int?> debugPlaybackDelta = signal(null);

  final BatteryModel batteryModel;
  final SettingsModel settingsModel;

  final TimesourceModel timesource;
  final ReadonlySignal<MediaFunscript?> currentlyOpen;
  late final ReadonlySignal<List<FunscriptAction>?> currentActions = computed(
    () {
      final funscript = currentlyOpen.value?.funscript;
      final actions = funscript?.processedActions.value;
      if (actions?.isEmpty ?? true) {
        return null;
      }
      return actions;
    },
  );

  PlayerBackend({
    required this.timesource,
    required this.currentlyOpen,
    required this.settingsModel,
    required this.batteryModel,
    required this.backendType,
  });

  Widget settingsWidget(BuildContext context);
  Future<void> tryConnect();
  Future<void> dispose() async {
    effectDispose();
  }
}

// TODO: rewrite the command based logic
abstract class ICommandBackendBase {
  void positionWithDuration(double relPos, int moveOverTimeMs);
}

class CommandPacket {
  final int actualMoveToPos;
  final int moveOverTimeMs;

  final int deviceMaxPos;
  final int deviceMinPos;

  int get logicalMoveToPos => actualMoveToPos.clamp(deviceMinPos, deviceMaxPos);

  CommandPacket(
    this.actualMoveToPos,
    this.moveOverTimeMs,
    this.deviceMaxPos,
    this.deviceMinPos,
  );
}

mixin CommandPacketBackend on ICommandBackendBase {
  void Function() commandEffect(
    TimesourceModel timesource,
    SettingsModel settingsModel,
    ReadonlySignal<List<FunscriptAction>?> currentActions,
  ) {
    return effect(() {
      final currentTime =
          timesource.smoothPosition.value +
          (settingsModel.offsetMs.value / 1000.0);
      final actions = currentActions.value;
      final isPaused = timesource.paused.value;
      final playbackSpeed = timesource.playbackSpeed.value;
      final homeMode = settingsModel.homeDeviceEnabled.value;
      final homeTarget = settingsModel.homeTarget.value;

      if (homeMode) {
        untracked(() {
          updateCommand(
            CommandPacket(
              homeTarget.position,
              settingsModel.homeMoveDurationMs.value,
              settingsModel.max.value,
              settingsModel.min.value,
            ),
          );
        });
        return;
      }

      if (actions != null && !isPaused) {
        final currentMs = (currentTime * 1000.0).round();
        final index = Funscript.getActionBefore(currentMs, actions);

        if (index >= 0 && index < actions.length) {
          final action = actions[index];
          final strokeDuration =
              ((action.at - currentMs).toDouble() / playbackSpeed).round();

          untracked(() {
            updateCommand(
              CommandPacket(
                action.pos,
                strokeDuration,
                settingsModel.max.value,
                settingsModel.min.value,
              ),
            );
          });
        }
      }
    });
  }

  int _lastCommandPosition = -1;

  // Skip commands whose implied device speed (pos/s) exceeds this; the motor
  // cannot honour them and they only cause jitter.
  // TODO: make this a user setting.
  static const int ignoreSpeedThreshold = 500;

  /// Sends [cmd] to the device unless it is a no-op or physically too fast.
  /// [moveToPos] is the 0-100 position actually commanded — device backends pass
  /// the raw position and let the device clamp to its stroke range, others pass
  /// the already-clamped position. Does nothing when [shouldSend] is false.
  void sendCommand(
    CommandPacket cmd, {
    required int moveToPos,
    required bool shouldSend,
  }) {
    if (!shouldSend) return;
    if (cmd.moveOverTimeMs > 0 &&
        cmd.logicalMoveToPos != _lastCommandPosition) {
      final speed =
          (_lastCommandPosition - cmd.logicalMoveToPos).abs().toDouble() /
          (cmd.moveOverTimeMs / 1000.0);
      if (speed >= ignoreSpeedThreshold) return;
      positionWithDuration(
        (moveToPos / 100.0).clamp(0.0, 1.0),
        cmd.moveOverTimeMs,
      );
      _lastCommandPosition = cmd.logicalMoveToPos;
    }
  }

  void updateCommand(CommandPacket cmd);
}
