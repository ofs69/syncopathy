import 'package:flutter_test/flutter_test.dart';
import 'package:syncopathy/external_player/external_media_path.dart';

void main() {
  void check(String description, String path, List<String> expected) =>
      test(description, () => expect(externalPathSegments(path), expected));

  check('a POSIX path', '/data/videos/clip.mp4', [
    'data',
    'videos',
    'clip.mp4',
  ]);
  check('a Windows path', r'D:\videos\clip.mp4', ['D:', 'videos', 'clip.mp4']);
  check('a Windows path with slashes', 'D:/videos/clip.mp4', [
    'D:',
    'videos',
    'clip.mp4',
  ]);
  check('a UNC path', r'\\nas\videos\clip.mp4', ['nas', 'videos', 'clip.mp4']);
  check('a backslash in a POSIX name is part of it', r'/data/a\b.mp4', [
    'data',
    r'a\b.mp4',
  ]);
  check(
    'a web address is decoded, its query dropped', //
    'http://nas:9999/my%20videos/a%26b.mp4?key=secret',
    ['my videos', 'a&b.mp4'],
  );
  check('a file URL is decoded', 'file:///D:/my%20videos/clip.mp4', [
    'D:',
    'my videos',
    'clip.mp4',
  ]);
  check('escapes that are not UTF-8 are left alone', 'http://nas/%ff.mp4', [
    '%FF.mp4',
  ]);
  // VideoFrameVR names these with the bytes as they are.
  check('a share is not decoded', 'smb://nas/videos/50%20off? #1.mp4', [
    'smb:',
    'nas',
    'videos',
    '50%20off? #1.mp4',
  ]);

  test('the name shown to the user leaves out a sign-in', () {
    expect(
      externalFileName('http://user:pass@nas/clip.mp4?apikey=secret'),
      'clip.mp4',
    );
    expect(externalFileName(''), isNull);
  });
}
