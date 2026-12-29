import 'dart:async';

import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/deovr_remote_protocol.dart';
import 'package:syncopathy/logging.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/player/playback_session.dart';
import 'package:syncopathy/player/smooth_video_signals.dart';

/// How far the reported position may drift from the predicted one before it is
/// read as a seek rather than as jitter.
///
/// State arrives about once a second, so normal error is tens of milliseconds
/// plus whatever the network adds. Three quarters of a second is comfortably
/// above that and far below any seek a person makes on purpose.
const double externalSeekThresholdSeconds = 0.75;

/// How long `seeking` stays raised after a discontinuity.
///
/// Device backends act on the falling edge — that is when they rebuild their
/// buffer around the new position — so the pulse only has to be long enough to
/// be observed, with the new position already in place when it clears.
const Duration externalSeekPulse = Duration(milliseconds: 150);

/// Wall time the clock may fail to advance, while the player claims to be
/// playing, before playback is treated as stalled.
///
/// The players report no buffering state of their own, so this is inferred. It is
/// deliberately conservative: two reports in a row that did not move the
/// playhead. Calling a stall early would chop up normal playback; calling it
/// late only costs a little extrapolation past a stall that already happened.
const Duration externalStallAfter = Duration(milliseconds: 1200);

/// Predicted advance below which a report is too short to judge. Under this,
/// the reports are close enough together that "did it move" is noise.
const double _stallProbeSeconds = 0.1;

/// Fraction of the predicted advance the clock must beat to count as moving.
/// Well under a tenth of expected is not slow playback, it is stopped playback.
const double _stallFraction = 0.1;

/// A [PlaybackSession] fed by an external player that Syncopathy only watches.
///
/// The timestamp channel arrives about once a second and is authoritative: it
/// corrects the extrapolated clock, exposes seeks as discontinuities, and — by
/// arriving at all — is the proof that a player is still on the other end. A
/// player that also announces its transitions as they happen can feed those in
/// through [reportOpened], [reportPlaying], [reportPaused] and [close], which
/// land sooner than the next snapshot would.
///
/// Knows no particular player. What differs between them stays in their own
/// integration, which translates into the calls here.
///
/// Nothing here commands the player. [attachCommands] can grant that later, and
/// only then does the session advertise the matching capabilities.
class ExternalPlaybackSession extends PlaybackSession {
  @override
  final String sessionName;

  @override
  final Signal<MediaFile?> currentMedia = signal(null);
  @override
  final Signal<String> loadedPath = signal('');
  @override
  final Signal<double?> duration = signal(null);
  @override
  final Signal<bool> paused = signal(true);
  @override
  final Signal<bool> buffering = signal(false);
  @override
  final Signal<bool> seeking = signal(false);
  @override
  final Signal<double> rawPosition = signal(0.0);
  @override
  final Signal<double> playbackSpeed = signal(1.0);
  @override
  final Signal<bool> loopFile = signal(false);
  @override
  final Signal<int?> videoWidth = signal(null);
  @override
  final Signal<int?> videoHeight = signal(null);

  final Signal<Set<PlaybackCapability>> _capabilities = signal(const {});
  @override
  ReadonlySignal<Set<PlaybackCapability>> get capabilities => _capabilities;

  final Signal<bool> _channelHealthy = signal(false);

  /// Whether the player is reporting its clock, whatever it has open.
  ReadonlySignal<bool> get channelHealthy => _channelHealthy;

  /// Whether the clock can be trusted.
  ///
  /// Requires both a live timestamp channel and media we resolved to a library
  /// entry: without the channel nothing is correcting the extrapolation, and
  /// without the entry there is no script to drive from. Either way
  /// `TimesourceModel` folds this into `paused`, so the device stops rather
  /// than running on a guess.
  @override
  late final ReadonlySignal<bool> connected = computed(
    () => _channelHealthy.value && currentMedia.value != null,
  );

  /// Built on first use rather than in the constructor: it drives a [Ticker],
  /// which needs a scheduler binding, and a caller that only reads the raw
  /// clock should not be made to provide one.
  SmoothVideoSignals? _smooth;

  SmoothVideoSignals get _smoothSignals => _smooth ??= SmoothVideoSignals(
    rawPosition,
    // Extrapolation must stop the moment the clock stops being
    // authoritative, not just when the player says it paused.
    computed(() => paused.value || !connected.value),
    playbackSpeed,
    buffering,
  );

  @override
  ReadonlySignal<double> get smoothPosition => _smoothSignals.smoothPosition;

  /// Resolves an event id or a streamed resource to a library entry.
  final MediaFile? Function(String? id, String? resource) _resolve;

  /// Opens a library entry through the integration's own media server.
  /// Unlike transport commands, this can be used before we have a clock.
  final bool Function(MediaFile media)? _open;

  /// Sends a command to the player, or null while none may be sent.
  ExternalPlayerCommandSink? _commands;

  /// Whether the next report should look its media up again.
  bool _retryResolve = false;

  /// Last position we were told, and when we were told it. The pair is what a
  /// prediction is built from, and what a seek is measured against.
  double? _authoritativeTime;
  DateTime? _authoritativeAt;

  /// When the playhead last actually moved, for the stall detector.
  DateTime? _lastAdvanceAt;

  Timer? _seekPulse;

  ExternalPlaybackSession({
    required this.sessionName,
    required MediaFile? Function(String? id, String? resource) resolve,
    bool Function(MediaFile media)? open,
  }) : _resolve = resolve,
       _open = open;

  /// Grants the session the right to command the player.
  ///
  /// Separate from construction because it is a user decision, not a structural
  /// one: observing a player and driving it are different permissions, and
  /// the capabilities the UI enables follow this.
  void attachCommands(ExternalPlayerCommandSink? commands) {
    _commands = commands;
    // No commands, no capabilities: every transport call then throws, and the
    // UI disables the control rather than offering one that does nothing.
    _capabilities.value = commands == null
        ? const {}
        : {
            ...commands.capabilities,
            if (_open != null) PlaybackCapability.openMedia,
          };
  }

  /// The library changed, so media that matched nothing is worth another look.
  ///
  /// A player can be running long before the library has loaded, and it names
  /// its video over and over without it ever becoming news. Acted on by the
  /// next report rather than here, because that is what brings the position:
  /// matching first would start the device at the beginning of the script.
  void noteLibraryChanged() {
    if (untracked(() => currentMedia.value) == null) _retryResolve = true;
  }

  /// An external player may have been running long before it was noticed.
  @override
  bool get joinsMidPlayback => true;

  /// Reports whether the timestamp channel is delivering state.
  void setChannelHealthy(bool healthy) {
    // Read untracked: the caller is an effect watching the channel's health,
    // and a plain read here would make that effect depend on the signal it is
    // about to write — so it would re-run and immediately undo itself.
    if (untracked(() => _channelHealthy.value) == healthy) return;
    _channelHealthy.value = healthy;
    if (!healthy) {
      // Nothing is correcting the clock any more. Freeze it where it stands
      // instead of letting the last known speed carry it onward.
      _authoritativeTime = null;
      _authoritativeAt = null;
      _lastAdvanceAt = null;
      buffering.value = false;
    }
  }

  /// The player announced that it opened [id].
  void reportOpened({String? id, double? time}) {
    _openMedia(id: id, resource: null);
    if (time != null) _applyPosition(time);
    paused.value = true;
  }

  /// The player announced that it started playing.
  void reportPlaying({String? id, double? time, double? speed}) {
    if (currentMedia.value == null) _openMedia(id: id, resource: null);
    if (time != null) _applyPosition(time);
    if (speed != null && speed > 0) playbackSpeed.value = speed;
    paused.value = false;
  }

  /// The player announced that it paused.
  void reportPaused({double? time}) {
    if (time != null) _applyPosition(time);
    // Pause is the one transition that must never be late: the device is
    // moving until this lands.
    paused.value = true;
  }

  /// Applies an authoritative state report from the timestamp channel.
  void applySnapshot(DeoVrSnapshot snapshot) {
    final resource = snapshot.resource;
    if (resource != null && (resource != loadedPath.value || _retryResolve)) {
      _retryResolve = false;
      _openMedia(id: null, resource: resource);
    }

    final reportedDuration = snapshot.duration;
    if (reportedDuration != null && reportedDuration > 0) {
      duration.value = reportedDuration;
    }
    final speed = snapshot.playbackSpeed;
    if (speed != null && speed > 0) playbackSpeed.value = speed;

    // An unrecognised state counts as paused. Guessing "playing" would keep the
    // device running on a state this build does not understand.
    paused.value = !snapshot.isPlaying;

    final time = snapshot.currentTime;
    if (time != null) _applyPosition(time);
  }

  /// The player reported that it has nothing open.
  void applyReset() => close();

  /// Drops the current media, leaving the session connected but idle.
  void close() {
    _seekPulse?.cancel();
    _seekPulse = null;
    batch(() {
      currentMedia.value = null;
      loadedPath.value = '';
      duration.value = null;
      rawPosition.value = 0.0;
      paused.value = true;
      seeking.value = false;
      buffering.value = false;
      videoWidth.value = null;
      videoHeight.value = null;
    });
    _authoritativeTime = null;
    _authoritativeAt = null;
    _lastAdvanceAt = null;
  }

  void _openMedia({String? id, String? resource}) {
    final media = _resolve(id, resource);
    final previous = currentMedia.value;
    if (media == null) {
      // Streaming something the library does not know. There is no script to
      // drive from, so the session stays disconnected rather than pretending.
      // Said once per file, not again each time the library changes.
      if (resource == null || resource != loadedPath.value) {
        Logger.warning(
          '$sessionName opened media Syncopathy could not resolve',
        );
      }
      batch(() {
        currentMedia.value = null;
        loadedPath.value = resource ?? '';
      });
      return;
    }

    if (previous?.id == media.id) {
      // Same entry, refreshed identity — a snapshot naming the URL after an
      // event already named the id. Nothing about the clock changes.
      if (resource != null) loadedPath.value = resource;
      return;
    }

    Logger.info('$sessionName opened library entry ${media.id}');
    batch(() {
      currentMedia.value = media;
      loadedPath.value = resource ?? media.mediaPath;
      duration.value = media.metadata.target?.duration;
      videoWidth.value = media.metadata.target?.width;
      videoHeight.value = media.metadata.target?.height;
      rawPosition.value = 0.0;
      buffering.value = false;
    });
    _authoritativeTime = null;
    _authoritativeAt = null;
    _lastAdvanceAt = null;
  }

  /// Folds a newly reported position into the clock.
  ///
  /// Everything interesting happens here. A report is one of three things, and
  /// they have to be told apart in the right order:
  ///
  /// - a **stall**, where the playhead did not move although the player claims
  ///   to be playing;
  /// - a **seek**, where it moved somewhere the prediction cannot explain;
  /// - ordinary **drift**, which is just a correction.
  ///
  /// Stall is checked first, and that ordering is the whole trick: once the
  /// prediction has run a second ahead of a frozen clock, a stall reads exactly
  /// like a jump backwards. What separates them is not how far the report is
  /// from the prediction but how far it is from the *previous report* — a
  /// stalled clock has barely moved, a seek has moved a lot.
  void _applyPosition(double time) {
    final now = DateTime.now();
    final previousTime = _authoritativeTime;
    final previousAt = _authoritativeAt;
    _authoritativeTime = time;
    _authoritativeAt = now;

    if (previousTime == null || previousAt == null) {
      // Nothing to compare against — the first report after opening, or after
      // the channel came back. It is a correction by definition, never a seek.
      _noteAdvance(now);
      rawPosition.value = time;
      return;
    }

    final elapsed =
        now.difference(previousAt).inMicroseconds /
        Duration.microsecondsPerSecond;
    // Zero while paused, which is what keeps a pause from ever looking like a
    // stall.
    final expectedAdvance = paused.value ? 0.0 : elapsed * playbackSpeed.value;
    final actualAdvance = time - previousTime;

    if (expectedAdvance > _stallProbeSeconds &&
        actualAdvance.abs() < expectedAdvance * _stallFraction) {
      _noteStall(now);
      rawPosition.value = time;
      return;
    }

    _noteAdvance(now);

    final predicted = previousTime + expectedAdvance;
    if ((time - predicted).abs() > externalSeekThresholdSeconds) {
      // A jump back to the very start of a looping file lands here too, and
      // should: either way a device backend's buffer now describes the wrong
      // part of the timeline and has to be rebuilt.
      _pulseSeek(time);
      return;
    }

    rawPosition.value = time;
  }

  /// The clock moved as expected, so nothing is stalled.
  void _noteAdvance(DateTime now) {
    _lastAdvanceAt = now;
    if (buffering.value) buffering.value = false;
  }

  /// The clock did not move. Once it has failed to move for long enough,
  /// playback is stalled whatever the player says, and extrapolation must stop
  /// with it.
  void _noteStall(DateTime now) {
    final lastAdvance = _lastAdvanceAt ??= now;
    if (now.difference(lastAdvance) >= externalStallAfter && !buffering.value) {
      Logger.debug('$sessionName: clock stalled, holding the device');
      buffering.value = true;
    }
  }

  /// Raises `seeking`, moves the clock, then lowers it.
  ///
  /// The order is the contract: backends rebuild on the falling edge, so the
  /// new position has to be in place before `seeking` clears.
  void _pulseSeek(double time) {
    _seekPulse?.cancel();
    batch(() {
      seeking.value = true;
      rawPosition.value = time;
      buffering.value = false;
    });
    _lastAdvanceAt = DateTime.now();
    _seekPulse = Timer(externalSeekPulse, () {
      _seekPulse = null;
      seeking.value = false;
    });
  }

  /// The way to send [capability], which throws while there is none.
  ExternalPlayerCommandSink _commandsFor(PlaybackCapability capability) {
    final commands = _commands;
    if (commands == null || !commands.capabilities.contains(capability)) {
      unsupported(capability);
    }
    return commands;
  }

  @override
  Future<void> openSingleVideo(MediaFile media) async {
    final open = _open;
    if (_commands == null || open == null) {
      unsupported(PlaybackCapability.openMedia);
    }
    if (!open(media)) throw StateError('Could not send video to $sessionName');
  }

  @override
  void seekTo(Duration position) => _commandsFor(
    PlaybackCapability.seek,
  ).seek(position.inMicroseconds / Duration.microsecondsPerSecond);

  @override
  void togglePause() =>
      _commandsFor(PlaybackCapability.playPause).setPaused(!paused.value);

  @override
  void setSpeed(double speed) =>
      _commandsFor(PlaybackCapability.setSpeed).setSpeed(speed);

  @override
  void dispose() {
    _seekPulse?.cancel();
    _seekPulse = null;
    _smooth?.dispose();
    super.dispose();
  }
}

/// The commands a session may send back to the player.
///
/// An interface rather than the client itself so the session stays testable and
/// cannot reach the socket for anything else.
abstract class ExternalPlayerCommandSink {
  /// Which of the commands below the player obeys. The rest are never sent, and
  /// the UI disables their controls.
  Set<PlaybackCapability> get capabilities;

  void seek(double seconds);
  void setPaused(bool paused);
  void setSpeed(double speed);
}
