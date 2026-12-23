/// A drive letter or a UNC prefix, or backslashes with no slash to contradict
/// them.
final RegExp _windowsPath = RegExp(r'^(?:[A-Za-z]:[\\/]|\\\\|[^/]*\\[^/]*$)');

/// Splits what a player says it has open into folders and a file name.
///
/// The player usually runs on another machine, so the path follows that
/// machine's rules rather than this one's: a Windows path has to come apart
/// correctly on Linux too, and the other way round.
///
/// Only `http(s):` and `file:` URLs are percent-decoded. `smb://` and `sftp://`
/// locations are written with the file name as it is, where decoding would
/// break a name that contains a percent sign.
List<String> externalPathSegments(String resource) {
  final uri = Uri.tryParse(resource);
  if (uri != null && const {'http', 'https', 'file'}.contains(uri.scheme)) {
    return _nonEmpty(_decodedSegments(uri));
  }
  return _nonEmpty(
    resource.split(
      // A backslash is an ordinary character in a POSIX file name, so it only
      // separates folders in a path that is recognisably a Windows one.
      _windowsPath.hasMatch(resource) ? RegExp(r'[\\/]') : '/',
    ),
  );
}

/// The file name in [resource], or null when it holds none.
///
/// What to show the user: a stream's full address can carry a sign-in.
String? externalFileName(String resource) =>
    externalPathSegments(resource).lastOrNull;

List<String> _decodedSegments(Uri uri) {
  try {
    return uri.pathSegments;
  } catch (_) {
    // Escapes that are not valid UTF-8. Compared as they stand they match
    // nothing, which is the right answer for a name that cannot be read.
    return uri.path.split('/');
  }
}

List<String> _nonEmpty(List<String> segments) => [
  for (final segment in segments)
    if (segment.isNotEmpty) segment,
];
