import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/helper/buffer_list.dart';

void main() {
  test('growth preserves entries and clear keeps the allocation', () {
    final buffer = BufferList<int>(initialValue: 0, initialCapacity: 2);
    buffer.addAll([1, 2, 3]);
    expect(buffer, [1, 2, 3]);
    buffer.length = 20;
    expect(buffer.take(3), [1, 2, 3]);
    final capacity = buffer.capacity;
    expect(capacity, greaterThanOrEqualTo(20));
    buffer.clear();
    expect(buffer, isEmpty);
    expect(() => buffer[0], throwsRangeError);
    buffer.add(42);
    expect(buffer, [42]);
    expect(buffer.capacity, capacity);
  });

  test('bounds use logical length even with spare capacity', () {
    final buffer = BufferList<int>(initialValue: 0)..add(3);
    for (final i in [-1, 1]) {
      expect(() => buffer[i], throwsRangeError);
      expect(() => buffer[i] = 2, throwsRangeError);
    }
    expect(() => buffer.length = -1, throwsArgumentError);
    expect(buffer, [3]);
  });

  test('a zero-capacity buffer can grow on its first insertion', () {
    final buffer = BufferList<int>(initialValue: 7, initialCapacity: 0);
    buffer.add(5);
    expect(buffer, [5]);
  });
}
