import 'dart:math';
import 'dart:ui';

import 'package:collection/collection.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/helper/buffer_list.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/funscript_algo.dart';
import 'package:syncopathy/model/json/funscript_json.dart';
import 'package:syncopathy/helper/constants.dart';
import 'package:syncopathy/helper/extensions.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/model/manual_trace.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/player/manual_motion.dart';

const int _minViewMs = 1000;
const int _maxViewMs = 10000;

/// Colours each segment by the same dwell-aware, jitter-merged stroke speed as
/// FunscriptAlgorithms.averageSpeed and the heatmap, so the graph, the heatmap
/// and the speed metric always agree. Each coarse stroke's speed is assigned to
/// every action pair it spans. Output unit: remapped pos/ms; [playbackSpeed]
/// scales it linearly.
List<double> _segmentSpeeds(
  List<FunscriptAction> actions,
  double playbackSpeed,
  RangeValues strokeRange,
) {
  if (actions.length < 2) return [];
  final remapScale = (strokeRange.end - strokeRange.start) / 100.0;
  final speeds = List<double>.filled(actions.length - 1, 0.0);
  for (final s in FunscriptAlgorithms.strokeSegments(actions)) {
    final speed = s.speed * playbackSpeed * remapScale / 1000.0;
    for (int k = s.start; k < s.end; k++) {
      speeds[k] = speed;
    }
  }
  return speeds;
}

class ScrollingGraph extends StatefulWidget {
  final ReadonlySignal<MediaFunscript?> currentlyOpen;
  final ReadonlySignal<double> videoPosition;
  final ReadonlySignal<double> playbackRate;
  final ReadonlySignal<RangeValues> strokeRange;
  final Signal<Duration> viewDuration;

  /// Manual strokes the script has just taken over from, shown until they have
  /// scrolled out of sight.
  final Signal<ManualHandover?> handover;

  const ScrollingGraph({
    super.key,
    required this.currentlyOpen,
    required this.videoPosition,
    required this.viewDuration,
    required this.playbackRate,
    required this.strokeRange,
    required this.handover,
  });

  @override
  State<ScrollingGraph> createState() => _ScrollingGraphState();
}

class _ScrollingGraphState extends State<ScrollingGraph> with EffectDispose {
  late final ReadonlySignal<List<FunscriptAction>> actions;
  late final ReadonlySignal<List<double>> speeds;
  // minor optimization to not have this buffer be allocated by the _GraphPainter and GC'd
  final BufferList<Offset> pointBuffer = BufferList(initialValue: Offset(0, 0));
  // Paints are reused across repaints; only their theme-derived colors are
  // refreshed on build, so the painter no longer re-allocates five Paints per
  // frame while the cursor scrolls.
  final _GraphPaints _paints = _GraphPaints();

  @override
  void initState() {
    super.initState();

    actions = computed(() {
      final script = widget.currentlyOpen.value?.funscript;
      final actions = script?.processedActions.value ?? const [];
      final handover = widget.handover.value;
      if (handover == null || actions.isEmpty) return actions;
      return [
        ...handover.path,
        for (final a in actions)
          if (a.at > handover.resumeAfter) a,
      ];
    });
    speeds = computed(
      () => _segmentSpeeds(
        actions.value,
        widget.playbackRate.value,
        widget.strokeRange.value,
      ),
    );
    effectAdd([
      effect(() {
        final handover = widget.handover.value;
        if (handover == null) return;
        final sinceMs = widget.videoPosition.value * 1000 - handover.at;
        // Out of sight, or the video went back to before it. The script may be
        // offset against the video by a moment.
        if (sinceMs < -1000 || sinceMs > _maxViewMs / 2 + 1000) {
          untracked(() => widget.handover.value = null);
        }
      }),
    ]);
  }

  @override
  void dispose() {
    effectDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GraphZoom(
      viewDuration: widget.viewDuration,
      child: SignalBuilder(
        builder: (context) {
          final position = widget.videoPosition.value;
          final viewDuration = widget.viewDuration.value;
          _paints.updateColors(Theme.of(context));
          return ClipRect(
            child: CustomPaint(
              painter: _GraphPainter(
                actions: actions.value,
                videoPosition: Duration(
                  milliseconds: (position * 1000).round(),
                ),
                viewDuration: viewDuration,
                speeds: speeds.value,
                pointBuffer: pointBuffer,
                paints: _paints,
              ),
              size: Size.infinite,
            ),
          );
        },
      ),
    );
  }
}

/// Manual strokes in the look of the script's graph: the ones made, the ones
/// planned and, fainter, how they would go on with the current settings.
class ManualGraph extends StatefulWidget {
  const ManualGraph({
    super.key,
    required this.manual,
    required this.stroke,
    required this.strokeRange,
    required this.viewDuration,
  });

  final ManualControl manual;
  final ReadonlySignal<ManualStroke> stroke;
  final ReadonlySignal<RangeValues> strokeRange;
  final ReadonlySignal<Duration> viewDuration;

  @override
  State<ManualGraph> createState() => _ManualGraphState();
}

class _ManualGraphState extends State<ManualGraph>
    with SingleTickerProviderStateMixin, EffectDispose {
  /// How far ahead the preview is laid out, and when it is laid out again.
  static const int _previewMs = _maxViewMs;
  static const int _previewBelowMs = _maxViewMs ~/ 2 + 500;

  final BufferList<Offset> _pointBuffer = BufferList(
    initialValue: Offset(0, 0),
  );
  final _GraphPaints _paints = _GraphPaints();
  late final Ticker _ticker;
  late final Signal<int> _nowMs;

  /// Moves on when the preview is about to run out.
  late final Signal<int> _previewFrom;
  late final ReadonlySignal<
    ({List<FunscriptAction> actions, List<double> speeds, int previewFrom})
  >
  _path;

  ManualTrace get _trace => widget.manual.trace;

  @override
  void initState() {
    super.initState();
    _nowMs = signal(_trace.nowMs);
    _previewFrom = signal(_trace.nowMs);
    _path = computed(() {
      final actions = _withPreview(_previewFrom.value);
      return (
        actions: actions.$1,
        speeds: _segmentSpeeds(actions.$1, 1, widget.strokeRange.value),
        previewFrom: actions.$2,
      );
    });
    _ticker = createTicker((_) => _advance());
    effectAdd([
      effect(() {
        final running = _trace.running.value;
        // Also when standing still: the strokes may have been cleared.
        _trace.points.value;
        untracked(() {
          _advance();
          if (running == _ticker.isActive) return;
          running ? _ticker.start() : _ticker.stop();
        });
      }),
    ]);
  }

  void _advance() {
    final now = _trace.nowMs;
    batch(() {
      _nowMs.value = now;
      final from = _previewFrom.value;
      // Also behind it, when a trace that was cleared began anew.
      if (now - from > _previewMs - _previewBelowMs || now < from) {
        _previewFrom.value = now;
      }
    });
  }

  /// The recorded strokes and how they go on until some time after [now], and
  /// where the one turns into the other.
  (List<FunscriptAction>, int) _withPreview(int now) {
    final stroke = widget.stroke.value;
    // Not the strokes from before the script took over again.
    final known = widget.manual.active.value
        ? _trace.points.value
        : const <FunscriptAction>[];
    final points = known.isEmpty
        ? [FunscriptAction(at: now, pos: stroke.low)]
        : known;
    final last = points.last;
    final (stroke: firstStroke, :upward) = _trace.next;
    // In the same drift as the device's, so these are the strokes to come.
    final motion = ManualMotion(drift: _trace.drift, firstStroke: firstStroke)
      ..start(last.pos, upward: upward);
    final until = now + _previewMs - last.at;
    while (motion.points.last.at < until) {
      motion.extendTo(until, stroke);
    }
    return (
      [
        ...points,
        for (final a in motion.points.skip(1))
          FunscriptAction(at: last.at + a.at, pos: a.pos),
      ],
      last.at,
    );
  }

  @override
  void dispose() {
    effectDispose();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(
      builder: (context) {
        final (:actions, :speeds, :previewFrom) = _path.value;
        _paints.updateColors(Theme.of(context));
        return ClipRect(
          child: CustomPaint(
            painter: _GraphPainter(
              actions: actions,
              videoPosition: Duration(milliseconds: _nowMs.value),
              viewDuration: widget.viewDuration.value,
              speeds: speeds,
              pointBuffer: _pointBuffer,
              paints: _paints,
              previewFrom: previewFrom,
            ),
            size: Size.infinite,
          ),
        );
      },
    );
  }
}

/// Lets the scroll wheel zoom a graph.
class GraphZoom extends StatelessWidget {
  const GraphZoom({super.key, required this.viewDuration, required this.child});

  final Signal<Duration> viewDuration;
  final Widget child;

  /// Scales the visible time window by [factor] (>1 zooms out, <1 zooms in),
  /// clamped.
  void _zoom(double factor) {
    viewDuration.value = Duration(
      milliseconds: (viewDuration.value.inMilliseconds * factor).round().clamp(
        _minViewMs,
        _maxViewMs,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (event) {
      if (event is PointerScrollEvent) {
        _zoom(event.scrollDelta.dy > 0 ? 1.1 : 0.9);
      }
    },
    child: child,
  );
}

/// The five Paints the graph draws with. Their static properties are set once;
/// only the theme-derived colors change (via [updateColors]) when the theme
/// changes, so no Paint is allocated per frame.
class _GraphPaints {
  final Paint line = Paint()
    ..strokeWidth = 5.0
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.square
    ..strokeJoin = StrokeJoin.bevel;

  final Paint cursor = Paint()
    ..strokeWidth = 4.0
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  final Paint point = Paint()
    ..strokeWidth = 10.0
    ..style = PaintingStyle.fill
    ..strokeCap = StrokeCap.round;

  final Paint currentPoint = Paint()
    ..strokeWidth = 6.0
    ..style = PaintingStyle.fill
    ..strokeCap = StrokeCap.round;

  final Paint currentPointBackground = Paint()
    ..strokeWidth = 10.0
    ..style = PaintingStyle.fill
    ..strokeCap = StrokeCap.round;

  void updateColors(ThemeData theme) {
    line.color = theme.colorScheme.primary;
    cursor.color = theme.colorScheme.secondary;
    point.color = theme.colorScheme.tertiary;
    currentPoint.color = theme.colorScheme.onSecondary;
    currentPointBackground.color = theme.colorScheme.secondary;
  }
}

// The custom painter that handles the drawing logic.
class _GraphPainter extends CustomPainter {
  final List<FunscriptAction> actions;
  final Duration videoPosition;
  final Duration viewDuration;
  final List<double> speeds;
  final BufferList<Offset> pointBuffer;
  final _GraphPaints paints;

  /// From here on the actions are only a preview, or null when none are.
  final int? previewFrom;

  _GraphPainter({
    required this.actions,
    required this.videoPosition,
    required this.viewDuration,
    required this.speeds,
    required this.pointBuffer,
    required this.paints,
    this.previewFrom,
  });

  static const double _previewOpacity = 0.35;
  static const double customMargin = 8.0;

  static Offset boundSize(
    Size size,
    double strokeWidth,
    double relX,
    double relY,
  ) {
    double x = (strokeWidth / 2.0) + (relX * (size.width - strokeWidth));
    double y =
        (strokeWidth / 2.0) +
        customMargin +
        (relY * (size.height - strokeWidth - (customMargin * 2.0)));
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (actions.length < 2) {
      // Not enough points to draw lines or calculate speed
      return;
    }

    // --- Calculate visible window (plain int ms; no Duration allocations) ---
    final int viewDurationMs = viewDuration.inMilliseconds;
    final int positionMs = videoPosition.inMilliseconds;
    final int halfViewMs = (viewDurationMs / 2).round();
    final int viewStartMs = positionMs - halfViewMs;
    final int viewEndMs = positionMs + halfViewMs;

    // Binary search for the first/last action pairs touching the window.
    final int start = max(
      lowerBound(actions, FunscriptAction(at: viewStartMs, pos: 0)) - 1,
      0,
    );
    final int end = min(
      lowerBound(actions, FunscriptAction(at: viewEndMs, pos: 0)) + 1,
      actions.length,
    );

    final double currentY = _computeCurrentY(positionMs);

    _drawSegments(canvas, size, start, end, viewStartMs, viewDurationMs);
    _drawCursorAndPoints(canvas, size, currentY);
  }

  /// Interpolated vertical position (0..1, inverted) of the cursor at [currentMs].
  double _computeCurrentY(int currentMs) {
    final int current = max(
      lowerBound(actions, FunscriptAction(at: currentMs, pos: 0)) - 1,
      0,
    );
    if (current + 1 >= actions.length) return 0.0;

    final a1 = actions[current];
    final a2 = actions[current + 1];

    final inStrokeMs = currentMs - a1.at;
    final inStrokeRel = inStrokeMs / (a2.at - a1.at).toDouble();

    final a1Pos = a1.pos / 100.0;
    final a2Pos = a2.pos / 100.0;
    final depth = a2Pos - a1Pos;

    return 1.0 - (a1Pos + (depth * inStrokeRel));
  }

  void _drawSegments(
    Canvas canvas,
    Size size,
    int start,
    int end,
    int viewStartMs,
    int viewDurationMs,
  ) {
    final linePaint = paints.line;
    pointBuffer.clear();
    for (int i = start; i < end - 1; i++) {
      final a1 = actions[i];
      final a2 = actions[i + 1];

      double rx1 = (a1.at - viewStartMs) / viewDurationMs;
      double ry1 = 1.0 - (a1.pos / 100.0);
      double rx2 = (a2.at - viewStartMs) / viewDurationMs;
      double ry2 = 1.0 - (a2.pos / 100.0);

      // 1. Skip if the entire segment is off-screen horizontally
      if ((rx1 < 0 && rx2 < 0) || (rx1 > 1.0 && rx2 > 1.0)) {
        continue;
      }

      // 2. Clip Left (if rx1 is negative)
      bool rx1Cliped = false;
      if (rx1 < 0) {
        double t = (0.0 - rx1) / (rx2 - rx1);
        ry1 = ry1 + t * (ry2 - ry1);
        rx1 = 0.0;
        rx1Cliped = true;
      }

      // 3. Clip Right (if rx2 is greater than 1.0)
      bool rx2Cliped = false;
      if (rx2 > 1.0) {
        double t = (1.0 - rx1) / (rx2 - rx1);
        ry2 = ry1 + t * (ry2 - ry1);
        rx2 = 1.0;
        rx2Cliped = true;
      }

      final speed = speeds[i];
      final normalizedSpeed = min(speed / speedNormalizationValue, 1.0);

      final double colorPosition =
          normalizedSpeed * (heatmapGraphColors.length - 1);
      final int fromIndex = colorPosition.floor().clamp(
        0,
        heatmapGraphColors.length - 2,
      );
      final int toIndex = colorPosition.ceil().clamp(
        0,
        heatmapGraphColors.length - 1,
      );
      final double t = colorPosition - fromIndex;

      final previewFrom = this.previewFrom;
      final isPreview = previewFrom != null && a1.at >= previewFrom;
      linePaint.color = Color.lerp(
        heatmapGraphColors[fromIndex],
        heatmapGraphColors[toIndex],
        t,
      )!.withAlphaF(isPreview ? _previewOpacity : 1);

      final p1 = boundSize(size, linePaint.strokeWidth * 2, rx1, ry1);
      final p2 = boundSize(size, linePaint.strokeWidth * 2, rx2, ry2);

      // round cap for the first and last line
      linePaint.strokeCap = (i == start || i == end - 2)
          ? StrokeCap.round
          : StrokeCap.square;

      canvas.drawLine(p1, p2, linePaint);

      if (isPreview) continue;
      if (!rx1Cliped && _showPoint(i)) pointBuffer.add(p1);
      if (!rx2Cliped && _showPoint(i + 1)) pointBuffer.add(p2);
    }
  }

  // Keep every script action visible. On the manual graph, mark turns and
  // rests without covering the curve with dots for the easing samples.
  bool _showPoint(int i) {
    if (previewFrom == null || i == 0 || i == actions.length - 1) return true;
    final before = actions[i].pos - actions[i - 1].pos;
    final after = actions[i + 1].pos - actions[i].pos;
    return before * after <= 0;
  }

  void _drawCursorAndPoints(Canvas canvas, Size size, double currentY) {
    final cursorPaint = paints.cursor;
    final cursorX = size.width / 2.0;
    canvas.drawLine(
      Offset(cursorX, cursorPaint.strokeWidth + (customMargin / 2.0)),
      Offset(
        cursorX,
        size.height - cursorPaint.strokeWidth - (customMargin / 2.0),
      ),
      cursorPaint,
    );
    canvas.drawPoints(PointMode.points, pointBuffer, paints.point);

    // Current position point (a smaller dot over a larger background dot).
    final bgStroke = paints.currentPointBackground.strokeWidth;
    final centerY =
        bgStroke +
        (customMargin / 2.0) +
        currentY * (size.height - (bgStroke * 2.0) - customMargin);
    canvas.drawCircle(
      Offset(cursorX, centerY),
      bgStroke,
      paints.currentPointBackground,
    );
    canvas.drawCircle(
      Offset(cursorX, centerY),
      paints.currentPoint.strokeWidth,
      paints.currentPoint,
    );
  }

  @override
  bool shouldRepaint(covariant _GraphPainter oldDelegate) {
    // Repaint whenever the video position or points change.
    return oldDelegate.videoPosition != videoPosition ||
        oldDelegate.actions != actions ||
        oldDelegate.viewDuration != viewDuration ||
        oldDelegate.speeds != speeds ||
        oldDelegate.previewFrom != previewFrom;
  }
}
