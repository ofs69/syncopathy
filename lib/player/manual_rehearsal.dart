import 'package:signals/signals.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/player/manual_command_feed.dart';
import 'package:syncopathy/player/manual_motion.dart';

/// Makes the manual strokes while no device is connected, for the graph alone.
///
/// Goes by [ManualControl.rehearsing], which the device backends do not look
/// at, so a device that connects meanwhile has nothing to join in with.
class ManualRehearsal {
  ManualRehearsal({
    required this.settings,
    required this.timesource,
    required this.script,
    required this.deviceConnected,
  });

  final SettingsModel settings;
  final TimesourceModel timesource;
  final List<FunscriptAction>? Function() script;
  final ReadonlySignal<bool> deviceConnected;

  ManualCommandFeed? _feed;
  DeviceDriver _previous = DeviceDriver.script;

  List<void Function()> effects() => [
    effect(() {
      final driver = settings.deviceDriver.value;
      final connected = deviceConnected.value;
      final running =
          driver == DeviceDriver.manual &&
          settings.manual.rehearsing.value &&
          !connected;
      untracked(() {
        if (running != (_feed != null)) {
          running ? _start() : _stop(driver, connected: connected);
        }
        _previous = driver;
      });
    }),
    effect(() {
      final stroke = settings.manualStroke.value;
      untracked(() => _feed?.update(stroke));
    }),
    () {
      _feed?.dispose();
      _feed = null;
    },
  ];

  num get _scriptTime => timesource.currentSmoothMs + settings.offsetMs.value;

  void _start() {
    final trace = settings.manual.trace;
    final stroke = settings.manualStroke.value;
    final feed = _feed = ManualCommandFeed(
      move: (_, _) {
        if (_feed case final feed?) {
          trace.plan(feed.points, feed.nowMs, 1, next: feed.next);
        }
      },
      stroke: stroke,
      motion: ManualMotion(drift: trace.drift, firstStroke: trace.next.stroke),
    );
    final script = this.script();
    if (_previous == DeviceDriver.script &&
        script != null &&
        !timesource.paused.value) {
      final now = _scriptTime.round();
      trace.takeOver(script, now, timesource.playbackSpeed.value);
      feed.takeOver(script, now);
    } else {
      feed.start(trace.points.value.lastOrNull?.pos ?? stroke.low);
    }
  }

  void _stop(DeviceDriver driver, {required bool connected}) {
    final trace = settings.manual.trace;
    final feed = _feed!;
    _feed = null;
    // A device that has connected is somewhere else entirely.
    connected
        ? trace.clear()
        : trace.stop(feed.position, stroke: feed.strokeNow);
    feed.dispose();
    if (!connected &&
        driver == DeviceDriver.script &&
        script() != null &&
        !timesource.paused.value) {
      final now = _scriptTime.round();
      trace.handBack(
        now: now,
        rate: timesource.playbackSpeed.value,
        path: const [],
        resumeAfter: now,
      );
    }
  }
}
