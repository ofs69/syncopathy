import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/funscript_algo.dart';
import 'package:syncopathy/helper/debouncer.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/model/auto_home.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/json/buttplug_backend_settings.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/json/handy_native_web_backend_settings.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';
import 'package:syncopathy/platform/playback_media/playback_media.dart';
import 'package:syncopathy/player/buttplug_stroker_backend.dart';
import 'package:syncopathy/player/handy_native_command_backend.dart';
import 'package:syncopathy/player/handy_native_hsp_bt_backend.dart';
import 'package:syncopathy/player/handy_native_hsp_web_backend.dart';
import 'package:syncopathy/player/lan/handy_lan_stub.dart'
    if (dart.library.io) 'package:syncopathy/player/lan/handy_lan_backend.dart'
    as lan;
import 'package:syncopathy/player/manual_motion.dart';
import 'package:syncopathy/player/manual_rehearsal.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/player_backend.dart';
import 'package:syncopathy/player/player_backend_type.dart';

class MediaFunscript {
  final MediaFile media;
  final Funscript funscript;
  MediaFunscript({required this.media, required this.funscript});
}

class PlayerModel with EffectDispose {
  // A video shorter than this (seconds) is treated as not yet loaded.
  static const double _minValidDurationSeconds = 0.1;
  // Debounce before (re)processing a funscript after settings/media change.
  static const int _processingDebounceMs = 300;
  // A video must play uninterrupted this long before it counts as viewed.
  static const int _viewCountDebounceMs = 5000;

  final SettingsModel _settings;
  final BatteryModel _batteryModel;
  final Future<Funscript?> Function(String path) _loadFunscript;
  final TimesourceModel timeSource;

  /// The player that currently owns the clock. Read through the signal on every
  /// access — never cached — so an external player taking over is picked up by
  /// the effects below without rebuilding them.
  final ReadonlySignal<PlaybackSession> _session;

  late final Signal<PlayerBackend?> playerBackend;

  /// The open media and the script that goes with it, written as one value.
  ///
  /// A pair rather than a computed over two signals on purpose. The script is
  /// loaded asynchronously after the session reports new media, so for as long
  /// as that load is in flight the two disagree — and a computed that read both
  /// would publish the new media paired with the previous script, handing the
  /// device the wrong timeline for the video now playing. Writing them together,
  /// once the load resolves, means every value this ever holds is a pair that
  /// actually belongs together.
  final Signal<MediaFunscript?> _currentlyOpen = signal(null);

  /// Bumped when a load starts, so one that has been overtaken — the session
  /// moved on, or closed the media — is dropped instead of publishing a pair
  /// that is already out of date.
  int _loadGeneration = 0;

  late final ReadonlySignal<MediaFunscript?> currentlyOpen;

  final Signal<Funscript?> simpleModeFunscript = signal(null);
  final Signal<int> selectedFunscriptIndex = signal(0);

  bool _videoViewCounted = false;
  bool _skipToActionProcessed = false;

  final AutoHomeController _autoHome = AutoHomeController();

  /// Whether Home Mode is on because playback paused rather than because the
  /// user switched it on. The home button shows the two apart.
  ReadonlySignal<bool> get autoHomeEngaged => _autoHome.engaged;

  final Debouncer _processingDebouncer = Debouncer(
    milliseconds: _processingDebounceMs,
  );
  final Debouncer _viewCountDebouncer = Debouncer(
    milliseconds: _viewCountDebounceMs,
  );

  PlayerModel(
    this._settings,
    this.timeSource,
    this._session,
    this._batteryModel, {
    Future<Funscript?> Function(String path) loadFunscript = Funscript.fromFile,
  }) : _loadFunscript = loadFunscript {
    playerBackend = signal(null);

    currentlyOpen = _currentlyOpen;

    if (syncopathySimpleMode) {
      simpleModeEffects();
    } else {
      regularEffects();
    }

    effectAdd([
      effect(() {
        final session = _session.value;
        final duration = session.duration.value;
        final funscript = currentlyOpen.value?.funscript;

        if (duration == null ||
            duration < _minValidDurationSeconds ||
            funscript == null) {
          return;
        }

        if (_skipToActionProcessed) return;

        // Skip to first stroke if enabled
        untracked(() {
          // A session that does not accept seeks — an external player we only
          // observe — silently keeps its own start position.
          if (_settings.skipToAction.value &&
              session.supports(PlaybackCapability.seek)) {
            _skipToActionProcessed = true;
            final actions = funscript.originalActions;
            if (actions.isNotEmpty) {
              final startTime = FunscriptAlgorithms.findFirstStroke(actions);
              // Skipping ahead is the point. Someone already past the first
              // stroke would be thrown back to it instead.
              if (session.joinsMidPlayback &&
                  session.rawPosition.value * 1000 >= startTime) {
                return;
              }
              session.seekTo(Duration(milliseconds: startTime));
            }
          }
        });
      }),
      effect(() {
        final backendType = _settings.playerBackendType.value;
        untracked(() async => await _updateBackend(backendType, _batteryModel));
      }),
      _autoHomeOnPauseEffect(),
      _returnOnNewMediaEffect(),
      effect(() {
        // A device that comes back must not start moving by itself, and one
        // that connects while there was none has yet to be started.
        final connected = deviceConnected.value;
        untracked(() {
          if (connected) {
            manual.rehearsing.value = false;
            manual.trace.clear();
          } else {
            manual.running.value = false;
          }
        });
      }),
      ...ManualRehearsal(
        settings: _settings,
        timesource: timeSource,
        script: () => currentlyOpen.value?.funscript.processedActions.value,
        deviceConnected: deviceConnected,
      ).effects(),
    ]);
  }

  VoidCallback _returnOnNewMediaEffect() {
    String? previous;
    return effect(() {
      final path = _session.value.currentMedia.value?.mediaPath;
      if (path == null || path == previous) return;
      previous = path;
      untracked(() {
        if (manual.returnOnNewMedia.value) returnToScript();
      });
    });
  }

  ManualControl get manual => _settings.manual;

  late final ReadonlySignal<bool> deviceConnected = computed(
    () => playerBackend.value?.connected.value ?? false,
  );

  /// How fast the script has been moving the device over the last few seconds,
  /// or null when it is not. Without a device, how fast it would have.
  double? _scriptSpeed() {
    final script = currentlyOpen.value?.funscript.processedActions.value;
    if (script == null ||
        timeSource.paused.value ||
        _settings.deviceDriver.value != DeviceDriver.script) {
      return null;
    }
    return ManualMotion.recentSpeed(
      script,
      timeSource.currentSmoothMs + _settings.offsetMs.value,
      timeSource.playbackSpeed.value,
    );
  }

  /// Puts the device under manual control. While a script is moving it, the
  /// strokes carry on at the script's speed; an idle device waits for
  /// [startManual].
  void takeManualControl() => untracked(() {
    if (manual.active.value) return;
    final speed = _scriptSpeed();
    manual.trace.clear();
    batch(() {
      if (speed != null && manual.matchScriptSpeed.value) {
        manual.matchSpeed(speed);
      }
      if (speed != null) _setMoving();
      manual.source.value = MotionSource.manual;
    });
  });

  /// Gives the device back to the script.
  void returnToScript() => batch(() {
    manual.source.value = MotionSource.script;
    pauseManual();
  });

  void toggleManualControl() =>
      manual.active.peek() ? returnToScript() : takeManualControl();

  void _setMoving() =>
      (deviceConnected.value ? manual.running : manual.rehearsing).value = true;

  /// Sets the strokes going, releasing a device that Home Mode has parked.
  /// Without a device they only show in the graph.
  void startManual() => untracked(() {
    batch(() {
      manual.source.value = MotionSource.manual;
      _setMoving();
      _settings.homeDeviceEnabled.value = false;
    });
  });

  void pauseManual() => batch(() {
    manual.running.value = false;
    manual.rehearsing.value = false;
  });

  /// Only while manual control is on, so that a stray key press cannot set the
  /// device moving.
  void startOrPauseManual() {
    if (!manual.active.peek()) return;
    final moving =
        manual.moving.peek() &&
        _settings.deviceDriver.peek() == DeviceDriver.manual;
    moving ? pauseManual() : startManual();
  }

  /// Parks the device while playback is paused and releases it on resume, as
  /// long as [SettingsModel.autoHomeOnPause] is on. [AutoHomeController] holds
  /// the rules; this only feeds it the current state.
  ///
  /// Home Mode is tracked as well as written, so a toggle by the user's own
  /// hand is noticed and hands ownership of the park back to them. Writing it
  /// re-runs the effect once more, which the controller then sees as a state
  /// it already knows and leaves alone.
  VoidCallback _autoHomeOnPauseEffect() {
    return effect(() {
      final autoHomeOnPause = _settings.autoHomeOnPause.value;
      // Under manual control the device does not stand still with the video, so
      // there is nothing to park.
      final paused = timeSource.paused.value && !manual.active.value;
      final homeEnabled = _settings.homeDeviceEnabled.value;

      untracked(() {
        final next = _autoHome.nextHomeState(
          autoHomeOnPause: autoHomeOnPause,
          paused: paused,
          homeEnabled: homeEnabled,
        );
        if (next != null) _settings.homeDeviceEnabled.value = next;
      });
    });
  }

  void _processFunscript(Funscript funscript, FunscriptProcessParams params) {
    _processingDebouncer.run(() async {
      final modifiedActions = compute(
        FunscriptAlgorithms.processForHandy,
        params,
      );
      funscript.processedActions.value = await modifiedActions;
    }, leading: true);
  }

  /// Reads every processing-relevant setting (plus the current playback speed)
  /// synchronously so the surrounding effect tracks them, and returns a builder
  /// that turns a script's actions + duration into [FunscriptProcessParams].
  /// Shared by the simple- and regular-mode effects, which differ only in where
  /// the funscript comes from.
  FunscriptProcessParams Function(
    List<FunscriptAction> actions,
    double duration,
  )
  _snapshotProcessParams(PlaybackSession session) {
    final invert = _settings.invert.value;
    final intensity = _settings.intensity.value;
    final playbackSpeed = session.playbackSpeed.value;
    final strokeRange = _settings.minMaxRange.value;
    final slewMaxRateOfChange = _settings.slewMaxRateOfChange.value;
    final rdpEpsilon = _settings.rdpEpsilon.value;
    final remapFullRange = _settings.remapFullRange.value;
    final smoothIntervalMs = _settings.pchipSmoothInterval.value;

    return (actions, duration) => FunscriptProcessParams(
      actions: actions,
      invert: invert,
      intensity: intensity,
      totalDuration: duration,
      playbackSpeed: playbackSpeed,
      strokeRange: strokeRange,
      slewMaxRateOfChangePerSecond: slewMaxRateOfChange < 0
          ? null
          : slewMaxRateOfChange,
      rdpEpsilon: rdpEpsilon < 0 ? null : rdpEpsilon,
      remapRange: remapFullRange ? (0, 100) : null,
      smoothIntervalMs: smoothIntervalMs,
    );
  }

  final simpleLoading = signal(false);
  final simpleError = signal<String?>(null);
  final simpleNotice = signal<String?>(null);

  Future<void>? _openingMedia;
  MediaFile? _scriptMedia;

  void cancelSimpleSelection() {
    _loadGeneration++;
    simpleLoading.value = false;
    simpleNotice.value = null;
    simpleError.value = null;
  }

  void unloadSimpleScript() {
    cancelSimpleSelection();
    simpleModeFunscript.value = null;
  }

  /// A close can arrive during an asynchronous read or an uncancellable open.
  /// Queue the close behind the decoder and ahead of any subsequent selection.
  Future<void> closeSimpleMedia(Future<void> Function() close) async {
    unloadSimpleScript();
    final pending = _openingMedia;
    final done = Completer<void>();
    _openingMedia = done.future;
    try {
      if (pending != null) await pending;
      await close();
    } finally {
      if (identical(_openingMedia, done.future)) _openingMedia = null;
      done.complete();
    }
  }

  /// A selection owns both files. Parse before switching the video, and
  /// serialize decoder calls (which cannot be cancelled once submitted).
  Future<void> replaceSimpleSelection({
    required MediaFile? media,
    required Future<Funscript> Function()? readScript,
    required Future<void> Function(MediaFile) openMedia,
  }) async {
    final generation = ++_loadGeneration;
    final session = _session.value;
    final initial = session.currentMedia.value;
    final clearingScript =
        initial != null &&
        media != null &&
        readScript == null &&
        simpleModeFunscript.value != null;
    simpleLoading.value = true;
    simpleNotice.value = null;
    simpleError.value = null;
    // A script chosen on an empty player belongs to its first video only.
    final staged = initial == null && readScript == null
        ? simpleModeFunscript.value
        : null;
    simpleModeFunscript.value = null;
    try {
      final script = readScript == null ? staged : await readScript();
      if (generation != _loadGeneration) return;
      final pending = _openingMedia;
      if (pending != null) {
        await pending;
        if (generation != _loadGeneration) return;
      }
      if (media != null) {
        final done = Completer<void>();
        _openingMedia = done.future;
        try {
          await openMedia(media);
        } finally {
          if (identical(_openingMedia, done.future)) _openingMedia = null;
          done.complete();
        }
      }
      if (generation != _loadGeneration || session != _session.value) return;
      final current = session.currentMedia.value;
      if (media != null
          ? current?.mediaPath != media.mediaPath
          : current != initial) {
        return;
      }
      _skipToActionProcessed = false;
      simpleModeFunscript.value = script;
      if (clearingScript) {
        simpleNotice.value = 'Previous script cleared for the new media.';
      } else if (script != null && current == null) {
        simpleNotice.value = 'Script loaded. Open media to start playback.';
      }
    } catch (_) {
      if (generation == _loadGeneration) rethrow;
    } finally {
      if (generation == _loadGeneration) simpleLoading.value = false;
    }
  }

  void simpleModeEffects() {
    effectAdd([
      effect(() async {
        final session = _session.value;
        final media = session.currentMedia.value;
        final funscript = simpleModeFunscript.value;
        if (funscript == null) {
          _processingDebouncer.cancel();
          _scriptMedia = null;
          _currentlyOpen.value = null;
          return;
        }
        if (_scriptMedia != null && media != _scriptMedia) {
          simpleModeFunscript.value = null;
          _currentlyOpen.value = null;
          return;
        }
        _scriptMedia = media;
        final totalDuration = session.duration.value;
        final buildParams = _snapshotProcessParams(session);

        if (media == null ||
            totalDuration == null ||
            totalDuration < _minValidDurationSeconds) {
          _currentlyOpen.value = null;
          return;
        }
        try {
          untracked(() {
            _processFunscript(
              funscript,
              buildParams(funscript.originalActions, totalDuration),
            );
          });
          _currentlyOpen.value = MediaFunscript(
            media: media,
            funscript: funscript,
          );
        } catch (e, st) {
          Logger.error("Failed to process funscript", e, st);
        }
      }),
    ]);
  }

  void regularEffects() {
    effectAdd([
      effect(() async {
        final session = _session.value;
        final media = session.currentMedia.value;
        final index = selectedFunscriptIndex.value;
        final totalDuration = session.duration.value;
        final buildParams = _snapshotProcessParams(session);

        // Claims the write that follows. Anything already in flight has now
        // been overtaken and will drop its result rather than overwrite this.
        final generation = ++_loadGeneration;

        final funscriptFile = (media?.funscripts.length ?? 0) > index
            ? media?.funscripts[index]
            : null;

        if (media == null ||
            funscriptFile == null ||
            totalDuration == null ||
            totalDuration < _minValidDurationSeconds) {
          _currentlyOpen.value = null;
          return;
        }
        try {
          Funscript? funscript;
          final currentFunscript = untracked(
            () => _currentlyOpen.value?.funscript,
          );
          if (currentFunscript == null ||
              (currentFunscript.filePath != funscriptFile.path)) {
            funscript = await _loadFunscript(funscriptFile.path);
            // The load took time; the session may have moved on while it ran.
            if (generation != _loadGeneration) return;
          } else {
            funscript = currentFunscript;
          }

          if (funscript?.likelyScriptToken ?? false) {
            Logger.warning("Script token playback is not supported.");
            return;
          }
          untracked(() {
            if (funscript != null) {
              _processFunscript(
                funscript,
                buildParams(funscript.originalActions, totalDuration),
              );
            }
          });
          _currentlyOpen.value = funscript == null
              ? null
              : MediaFunscript(media: media, funscript: funscript);
        } catch (e, st) {
          Logger.error("Failed to process funscript", e, st);
        }
      }),
      // View counting logic
      effect(() {
        final media = _session.value.currentMedia.value;
        _videoViewCounted = false;

        // Initialize the index with the mainFunscript
        selectedFunscriptIndex.value = media?.mainScriptIndex ?? 0;

        _skipToActionProcessed = false;
      }),
      effect(() {
        final video = currentlyOpen.value?.media;
        final playing = !_session.value.paused.value;
        untracked(() {
          if (video != null && playing && !_videoViewCounted) {
            _viewCountDebouncer.run(() {
              final moreCurrentVideo = currentlyOpen.value?.media;
              if (!_session.value.paused.value) {
                if (moreCurrentVideo == video && !_videoViewCounted) {
                  // Count the view
                  _videoViewCounted = true;
                  video.incrementPlayCount();
                }
              }
            });
          }
        });
      }),
      // View counting logic end
    ]);
  }

  bool _backendMatchesType(PlayerBackendType type) {
    final backend = playerBackend.value;
    return switch (type) {
      PlayerBackendType.buttplugStrokerCommand =>
        backend is ButtplugStrokerBackend,
      PlayerBackendType.handyStrokerCommand =>
        backend is HandyNativeCommandBackend,
      PlayerBackendType.handyStrokerStreamingBluetooth =>
        backend is HandyNativeHspBluetoothBackend,
      PlayerBackendType.handyStrokerStreamingLan =>
        backend?.backendType == type,
      PlayerBackendType.handyStrokerStreamingWeb =>
        backend is HandyNativeHspWebBackend,
    };
  }

  Future<PlayerBackend> _createBackend(
    PlayerBackendType backendType,
    BatteryModel batteryModel,
  ) async {
    switch (backendType) {
      case PlayerBackendType.buttplugStrokerCommand:
        final settings = await KVStore.get(ButtplugBackendSettings.key);
        return ButtplugStrokerBackend(
          timesource: timeSource,
          currentlyOpen: currentlyOpen,
          settingsModel: _settings,
          settings: settings != null
              ? ButtplugBackendSettings.fromJson(settings)
              : ButtplugBackendSettings(),
          batteryModel: batteryModel,
        );
      case PlayerBackendType.handyStrokerCommand:
        return HandyNativeCommandBackend(
          settingsModel: _settings,
          batteryModel: batteryModel,
          timesource: timeSource,
          currentlyOpen: currentlyOpen,
        );
      case PlayerBackendType.handyStrokerStreamingBluetooth:
        return HandyNativeHspBluetoothBackend(
          currentlyOpen: currentlyOpen,
          timesource: timeSource,
          settingsModel: _settings,
          batteryModel: batteryModel,
        );
      case PlayerBackendType.handyStrokerStreamingLan:
        return lan.createLanBackend(
          currentlyOpen: currentlyOpen,
          timesource: timeSource,
          settingsModel: _settings,
          batteryModel: batteryModel,
        );
      case PlayerBackendType.handyStrokerStreamingWeb:
        final settings = await KVStore.get(HandyNativeWebBackendSettings.key);
        return HandyNativeHspWebBackend(
          webSettings: settings != null
              ? HandyNativeWebBackendSettings.fromJson(settings)
              : HandyNativeWebBackendSettings(),
          currentlyOpen: currentlyOpen,
          timesource: timeSource,
          settingsModel: _settings,
          batteryModel: batteryModel,
        );
    }
  }

  Future<void> _updateBackend(
    PlayerBackendType backendType,
    BatteryModel batteryModel,
  ) async {
    // Already running the requested backend type — nothing to swap.
    if (_backendMatchesType(backendType)) return;

    final newBackend = await _createBackend(backendType, batteryModel);
    await playerBackend.value?.dispose();
    playerBackend.value = newBackend;
  }

  void dispose() {
    _loadGeneration++;
    unawaited(playerBackend.value?.dispose());
    _processingDebouncer.dispose();
    _viewCountDebouncer.dispose();
    effectDispose();
  }

  void disconnectBackend() async {
    await playerBackend.value?.dispose();
    playerBackend.value = null;
    await _updateBackend(_settings.playerBackendType.value, _batteryModel);
  }

  void connectBackend() async {
    await playerBackend.value?.dispose();
    playerBackend.value = null;
    await _updateBackend(_settings.playerBackendType.value, _batteryModel);
    // Backends surface their own connection failures; this guard is a
    // backstop so a stray throw can't become an unhandled async error.
    try {
      await playerBackend.value?.tryConnect();
    } catch (e, st) {
      Logger.error("Backend connect failed", e, st);
    }
  }
}
