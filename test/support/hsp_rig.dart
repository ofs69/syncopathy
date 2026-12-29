import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/model/funscript.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/handy_native_hsp_mixin.dart';
import 'package:syncopathy/player/manual_motion.dart';
import 'package:syncopathy/player/playback_session.dart';

import 'fake_hsp_device.dart';
import 'fake_playback_session.dart';

/// Strokes from [lo] to [hi] and back, one end every [step] ms, for two minutes.
List<FunscriptAction> strokes({
  required int step,
  required int lo,
  required int hi,
}) => [
  for (var at = 0, i = 0; at <= 120000; at += step, i++)
    FunscriptAction(at: at, pos: i.isEven ? lo : hi),
];

MediaFile mediaNamed(String name) => MediaFile(
  name: name,
  mediaPath: 'Q:/media/$name.mp4',
  fileHash: name,
  playCount: 0,
  fileNotFound: false,
);

/// The production HSP backend between a scripted player and a simulated Handy,
/// with manual control on top.
class HspRig {
  HspRig(int seed, {int minLatencyMs = 20, int maxLatencyMs = 120})
    : random = Random(seed) {
    session = FakePlaybackSession()
      ..capabilities.value = PlaybackCapability.values.toSet()
      ..duration.value = 120.0;
    timesource = TimesourceModel.fromSession(
      ActivePlaybackSession(session).session,
    );
    device = FakeHspDevice(
      random: random,
      minLatencyMs: minLatencyMs,
      maxLatencyMs: maxLatencyMs,
      compensatesLatency: true,
    );
    backend = FakeHspBackend(
      device: device,
      timesource: timesource,
      currentlyOpen: currentlyOpen,
      settingsModel: settings,
    );
  }

  final Random random;
  final settings = SettingsModel();
  late final FakePlaybackSession session;
  late final TimesourceModel timesource;
  late final FakeHspDevice device;
  late final FakeHspBackend backend;
  final Signal<MediaFunscript?> currentlyOpen = signal(null);

  ManualControl get manual => settings.manual;

  int nowMs = 0;

  /// Where the simulated Handy was at every 10 ms while it was playing, null
  /// while it was not.
  final List<double?> path = [];

  bool get playing =>
      device.playState == HspStateAdapterPlayState.hspStatePlaying;

  double get position =>
      ManualMotion.positionAt(device.points, device.currentTime);

  /// Runs the world for [ms]. The player's clock is exact, so whatever the
  /// device does wrong is the backend's doing.
  void run(FakeAsync async, int ms) {
    final end = nowMs + ms;
    while (nowMs < end) {
      nowMs += 10;
      async.elapse(const Duration(milliseconds: 10));
      if (!session.paused.value) {
        session.rawPosition.value += 0.01 * session.playbackSpeed.value;
      }
      device.advanceTo(nowMs);
      path.add(playing && device.points.isNotEmpty ? position : null);
    }
  }

  void open(List<FunscriptAction> actions) {
    final script = Funscript(
      json: FunscriptJson(actions: actions),
      filePath: 'script.funscript',
    );
    script.processedActions.value = actions;
    currentlyOpen.value = MediaFunscript(
      media: mediaNamed('video'),
      funscript: script,
    );
  }

  /// Opens [actions] and plays them for a few seconds from [from] seconds in.
  void playScript(
    FakeAsync async,
    List<FunscriptAction> actions, {
    double from = 10,
    double speed = 1,
  }) {
    session
      ..rawPosition.value = from
      ..playbackSpeed.value = speed;
    open(actions);
    run(async, 400);
    session.paused.value = false;
    run(async, 4000);
  }

  void takeOver() => batch(() {
    manual.running.value = true;
    manual.source.value = MotionSource.manual;
  });

  void handBack() => batch(() {
    manual.source.value = MotionSource.script;
    manual.running.value = false;
  });

  /// Commands sent to the device since [mark], by name.
  List<String> sentSince(int mark) => [
    for (final line in device.log.skip(mark))
      if (line.split('  -> ') case [_, final command]) command.split('(').first,
  ];

  /// The fastest the device moved since sample [from], in positions per second
  /// over 50 ms, and whether it ever stopped playing for longer than the play
  /// command behind a replacement takes to follow it.
  ({double topSpeed, bool stopped}) motionSince(int from) {
    final samples = path.sublist(from);
    var top = 0.0;
    for (var i = 5; i < samples.length; i++) {
      final a = samples[i - 5];
      final b = samples[i];
      if (a != null && b != null) top = max(top, (b - a).abs() / 0.05);
    }
    var gap = 0;
    var longestGap = 0;
    for (final sample in samples) {
      gap = sample == null ? gap + 10 : 0;
      longestGap = max(longestGap, gap);
    }
    return (topSpeed: top, stopped: longestGap > device.maxLatencyMs);
  }

  /// What is wrong with a device that should be following [script], or null.
  String? scriptProblem(List<FunscriptAction> script) {
    if (device.streamId != device.setupsSent.last) {
      return 'on stream ${device.streamId}, expected ${device.setupsSent.last}';
    }
    if (session.paused.value) return playing ? 'playing a paused script' : null;
    if (!playing) return 'is ${device.playState} while the video plays';
    final lag = device.currentTime - timesource.currentRawMs;
    if (lag.abs() > 150) return 'is $lag ms off the video';
    final expected = ManualMotion.positionAt(script, device.currentTime);
    if ((position - expected).abs() > 2) {
      return 'is at $position, the script at $expected';
    }
    if (device.points.last.at < device.currentTime + 1000) return 'runs dry';
    return null;
  }

  /// What is wrong with a device that should be under manual control, or null.
  String? manualProblem() {
    if (!manual.running.value) return playing ? 'moves while paused' : null;
    if (device.streamId != device.setupsSent.last) {
      return 'on stream ${device.streamId}, expected ${device.setupsSent.last}';
    }
    if (!playing) return 'is ${device.playState} while manual runs';
    if (device.loop) return 'loops, so it would not stop by itself';
    final ahead = device.points.last.at - device.currentTime;
    if (ahead < 500) return 'has only $ahead ms left';
    final trace = manual.trace;
    final drawn = ManualMotion.positionAt(trace.points.value, trace.nowMs);
    // The two clocks may be a command's delay apart.
    final near = [
      for (var ms = -150; ms <= 150; ms += 10)
        ManualMotion.positionAt(device.points, device.currentTime + ms),
    ];
    if (drawn < near.reduce(min) - 2 || drawn > near.reduce(max) + 2) {
      return 'is at $position, the graph at $drawn';
    }
    final (:low, :high) = manual.zone.value;
    // A full stroke at the slowest speed, on top of what is buffered.
    final longest = 4500 + (high - low) / 30 * 1000 * 1.6;
    if (ahead > longest) return 'would keep moving for $ahead ms';
    final upcoming = device.points.where((p) => p.at > device.currentTime + 50);
    final varied = manual.lengthVariation.value > 0;
    if (upcoming.any(
      (p) =>
          varied ? p.pos < low || p.pos > high : p.pos != low && p.pos != high,
    )) {
      return 'leaves the zone: ${upcoming.map((p) => p.pos)}';
    }
    return null;
  }

  void dispose(FakeAsync async) {
    backend.dispose();
    async.flushTimers();
  }
}
