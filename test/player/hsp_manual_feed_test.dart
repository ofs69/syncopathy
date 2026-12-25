import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/model/manual_control.dart';
import 'package:syncopathy/player/hsp_manual_feed.dart';

void main() {
  ManualStroke stroke(double speed) =>
      ManualStroke(low: 0, high: 100, speed: speed);

  /// Drags the speed from [from] to [to] over two seconds. Returns where the
  /// device was, 0-100, as each replacement reached it.
  List<double> replacementsWhileDragging(double from, double to) {
    final places = <double>[];
    fakeAsync((async) {
      late HspManualFeed feed;
      var dragging = false;
      feed = HspManualFeed(
        send: (points, {required flush}) {
          if (flush && dragging) places.add(feed.position);
        },
        stroke: stroke(from),
        lead: const Duration(milliseconds: 250),
        updateInterval: const Duration(milliseconds: 150),
      );
      feed.start(0);
      async.elapse(const Duration(milliseconds: 1130));
      dragging = true;
      for (var i = 1; i <= 100; i++) {
        feed.update(stroke(from + (to - from) * i / 100));
        async.elapse(const Duration(milliseconds: 20));
      }
      async.elapse(const Duration(seconds: 1));
      feed.dispose();
    });
    return places;
  }

  test('a dragged slider changes the strokes where they turn around', () {
    final places = replacementsWhileDragging(200, 300);
    expect(places.length, greaterThan(3));
    for (final place in places) {
      // Sent a little ahead, for the time the command is under way.
      expect(place < 15 || place > 85, isTrue, reason: '$places');
    }
  });

  test('a stroke too slow to wait for is changed on the way', () {
    final places = replacementsWhileDragging(30, 60);
    expect(places, isNotEmpty);
    expect(places.length, lessThan(6));
  });
}
