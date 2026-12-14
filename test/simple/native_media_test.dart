import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/persistence/entities/media_file.dart';
import 'package:syncopathy/simple/simple_mode/simple_file_loader.dart';

void main() {
  test('external media has no library identity or rating', () {
    final media = buildSimpleModeMediaFile('clip.mp4', 'demo/clip.mp4');
    expect(media.fileHash, isEmpty);
    expect(media.rating, MediaRating.noRating);
    expect(media.id, 0);
  });
}
