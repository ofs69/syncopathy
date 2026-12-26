import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/player/manual_command_feed.dart';
import 'package:syncopathy/player/manual_motion.dart';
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

  /// Sent as it is, because it was timed for this very moment. Script moves are
  /// derived anew on every frame and go through a filter for repeats and moves
  /// the motor cannot follow.
  final bool immediate;

  int get logicalMoveToPos => immediate
      // The zone is a part of the stroke range, so it is scaled into it. Cutting
      // it off would leave the device waiting at the edge of the range.
      ? (deviceMinPos + actualMoveToPos * (deviceMaxPos - deviceMinPos) / 100)
            .round()
      : actualMoveToPos.clamp(deviceMinPos, deviceMaxPos);

  CommandPacket(
    this.actualMoveToPos,
    this.moveOverTimeMs,
    this.deviceMaxPos,
    this.deviceMinPos, {
    this.immediate = false,
  });
}

mixin CommandPacketBackend on ICommandBackendBase {
  /// How long the device takes to come to rest when manual control pauses.
  static const int _haltMs = 100;

  ReadonlySignal<bool> get connected;

  ManualCommandFeed? _manualFeed;

  /// Everything that moves the device: the script and Home Mode on one side,
  /// manual control on the other.
  List<void Function()> commandEffects(
    TimesourceModel timesource,
    SettingsModel settingsModel,
    ReadonlySignal<List<FunscriptAction>?> currentActions,
  ) => [
    _manualEffect(timesource, settingsModel, currentActions),
    effect(() {
      final stroke = settingsModel.manualStroke.value;
      untracked(() => _manualFeed?.update(stroke));
    }),
    _scriptEffect(timesource, settingsModel, currentActions),
    () {
      if (_manualFeed case final feed?) {
        settingsModel.manual.trace.stop(feed.position, stroke: feed.strokeNow);
        feed.dispose();
        _manualFeed = null;
      }
    },
  ];

  void Function() _manualEffect(
    TimesourceModel timesource,
    SettingsModel settingsModel,
    ReadonlySignal<List<FunscriptAction>?> currentActions,
  ) {
    final trace = settingsModel.manual.trace;
    var previous = DeviceDriver.script;
    int? restingPosition;

    void move(int position, int durationMs) => updateCommand(
      CommandPacket(
        position,
        durationMs,
        settingsModel.max.value,
        settingsModel.min.value,
        immediate: true,
      ),
    );

    return effect(() {
      final driver = settingsModel.deviceDriver.value;
      final running =
          driver == DeviceDriver.manual && settingsModel.manual.running.value;
      final isConnected = connected.value;
      untracked(() {
        if (!isConnected) {
          if (_manualFeed case final feed?) {
            trace.stop(feed.position, stroke: feed.strokeNow);
            feed.dispose();
            _manualFeed = null;
          }
          // Whatever connects next may be anywhere.
          restingPosition = null;
          previous = driver;
          return;
        }
        final script = currentActions.value;
        final scriptPlaying =
            previous == DeviceDriver.script &&
            script != null &&
            !timesource.paused.value;
        final scriptTime =
            timesource.currentSmoothMs + settingsModel.offsetMs.value;

        if (_manualFeed case final feed?) {
          restingPosition = feed.position.round();
          trace.stop(restingPosition!, stroke: feed.strokeNow);
          feed.dispose();
          _manualFeed = null;
          // There is no command to stop, but a move to where it already is
          // comes to the same thing. The script or Home Mode sends its own.
          if (driver == DeviceDriver.manual ||
              script == null ||
              timesource.paused.value) {
            move(restingPosition!, _haltMs);
          } else if (driver == DeviceDriver.script) {
            // The script's next move sets off from where the last one ended.
            trace.handBack(
              now: scriptTime,
              rate: timesource.playbackSpeed.value,
              path: const [],
              resumeAfter: scriptTime,
            );
          }
        } else if (scriptPlaying) {
          restingPosition = ManualMotion.positionAt(script, scriptTime).round();
          if (driver == DeviceDriver.manual && !running) {
            move(restingPosition!, _haltMs);
          }
        } else if (previous == DeviceDriver.home) {
          restingPosition = settingsModel.homeTarget.value.position;
        }

        if (running) {
          final feed = _manualFeed = ManualCommandFeed(
            move: (position, durationMs) {
              move(position, durationMs);
              if (_manualFeed case final feed?) {
                trace.plan(feed.points, feed.nowMs, 1, next: feed.next);
              }
            },
            stroke: settingsModel.manualStroke.value,
            motion: ManualMotion(
              drift: trace.drift,
              firstStroke: trace.next.stroke,
            ),
          );
          if (scriptPlaying) {
            trace.takeOver(script, scriptTime, timesource.playbackSpeed.value);
            feed.takeOver(script, scriptTime);
          } else {
            feed.start(restingPosition);
          }
        } else if (driver == DeviceDriver.manual && restingPosition != null) {
          trace.stop(restingPosition!);
        }
        previous = driver;
      });
    });
  }

  void Function() _scriptEffect(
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
      final driver = settingsModel.deviceDriver.value;
      final homeTarget = settingsModel.homeTarget.value;

      if (driver == DeviceDriver.manual) return;
      if (driver == DeviceDriver.home) {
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

  /// Set after a manual move. The script's next one has to go out even when it
  /// leads to the same place, because it gets there at a time of its own.
  bool _repeatPosition = false;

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
    if (cmd.immediate) {
      positionWithDuration(
        (moveToPos / 100.0).clamp(0.0, 1.0),
        cmd.moveOverTimeMs,
      );
      _lastCommandPosition = cmd.logicalMoveToPos;
      _repeatPosition = true;
      return;
    }
    if (cmd.moveOverTimeMs > 0 &&
        (_repeatPosition || cmd.logicalMoveToPos != _lastCommandPosition)) {
      final speed =
          (_lastCommandPosition - cmd.logicalMoveToPos).abs().toDouble() /
          (cmd.moveOverTimeMs / 1000.0);
      if (speed >= ignoreSpeedThreshold) return;
      positionWithDuration(
        (moveToPos / 100.0).clamp(0.0, 1.0),
        cmd.moveOverTimeMs,
      );
      _lastCommandPosition = cmd.logicalMoveToPos;
      _repeatPosition = false;
    }
  }

  void updateCommand(CommandPacket cmd);
}
