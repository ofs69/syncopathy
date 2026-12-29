import 'dart:typed_data';

/// One library entry as an external player gets to see it.
///
/// A projection of [MediaFile] rather than the entity itself, so the HTTP layer
/// can be exercised without ObjectBox and cannot reach anything the API is not
/// meant to publish.
class LibraryEntry {
  /// Opaque, stable identifier used in every URL that names this entry.
  ///
  /// Stable across restarts so a player's own favourites keep resolving, and
  /// derived from indexed state rather than the path — a path must never appear
  /// in a route nor be accepted from the client.
  final String id;

  final String title;

  /// Absolute path of the file to stream.
  final String mediaPath;

  /// Media length in seconds, or null when the library has not measured it.
  final double? durationSeconds;

  final int? width;
  final int? height;

  /// When the entry entered the library, to sort by.
  final DateTime? addedOn;

  /// 1..5 stars, or null when the user has not rated.
  /// Syncopathy stores a like/dislike, which maps onto the ends of that scale.
  final double? rating;

  final bool isFavorite;

  /// Whether Syncopathy holds a funscript for this entry.
  ///
  /// Surfaced only as a display tag. The script itself is deliberately not
  /// part of the entry: Syncopathy owns funscript processing and device
  /// playback, and a player handed a script would drive the device too.
  final bool hasFunscript;

  /// How often the entry has been played.
  final int playCount;

  /// Searchable labels, each `Group:Value`.
  ///
  /// A player offers them as filters, so this is what makes a large library
  /// navigable in the headset — its browser can search titles on its own, but
  /// everything else it can filter by has to be published here.
  final List<String> tags;

  /// Changes whenever the entry's thumbnail would look different.
  ///
  /// For a player that keeps the pictures it has fetched: a new version in the
  /// address is what makes it fetch one again.
  final String thumbnailVersion;

  const LibraryEntry({
    required this.id,
    required this.title,
    required this.mediaPath,
    this.durationSeconds,
    this.width,
    this.height,
    this.addedOn,
    this.rating,
    this.isFavorite = false,
    this.hasFunscript = false,
    this.playCount = 0,
    this.tags = const [],
    this.thumbnailVersion = '',
  });
}

/// One funscript attached to an entry.
///
/// Published only when the player is the one driving the device; otherwise
/// Syncopathy keeps the script to itself.
class LibraryScript {
  /// Position in the entry's script list. Doubles as the identifier in the
  /// script URL, so nothing about the file's location travels to the client.
  final int index;

  /// Display name, usually the axis, to tell several scripts apart.
  final String name;

  const LibraryScript({required this.index, required this.name});
}

/// Encoded image bytes and the type to serve them as.
///
/// The type travels with the bytes because it is not fixed: a thumbnail passed
/// through unchanged is the JPEG the generator produced, while one that had
/// badges and a heatmap drawn onto it is re-encoded as PNG.
class LibraryThumbnail {
  final Uint8List bytes;

  /// A MIME type, `image/jpeg` or `image/png`.
  final String mimeType;

  const LibraryThumbnail(this.bytes, this.mimeType);
}

/// A named group of entries.
class LibrarySection {
  final String name;
  final List<LibraryEntry> entries;

  const LibrarySection({required this.name, required this.entries});
}

/// The library an external player gets to see.
///
/// An interface so the request handling can be tested against a fake, and so
/// the server never holds a database handle of its own.
abstract class PublishedLibrary {
  /// The library in groups, in display order.
  List<LibrarySection> sections();

  /// The entry [id] names, or null when it is unknown — a stale bookmark, or a
  /// guess. Callers must treat null as `404`, never as an invitation to fall
  /// back to a path.
  LibraryEntry? entryById(String id);

  /// Every entry the library holds, in no particular order.
  ///
  /// Sections may overlap — an entry in two categories appears in both — so
  /// this is deduplicated by identifier, not a concatenation of [sections].
  List<LibraryEntry> allEntries();

  /// Size of [entry]'s file in bytes as last indexed, or null when unknown.
  ///
  /// Never touches the file: a list of thousands would otherwise wait on every
  /// drive the library is spread over.
  int? indexedFileSize(LibraryEntry entry);

  /// A thumbnail for [entry], or null when none can be produced. Must not block
  /// on generating one for long.
  Future<LibraryThumbnail?> thumbnail(LibraryEntry entry);

  /// Scripts attached to [entry], main axis first.
  ///
  /// Callers must still decide whether to publish them: this reports what
  /// exists, not what the current device-owner mode permits handing out.
  List<LibraryScript> scripts(LibraryEntry entry);

  /// The raw bytes of one of [scripts], or null when it cannot be read.
  ///
  /// Served as stored rather than processed: a player that drives the device
  /// applies its own settings, so handing it a script Syncopathy had already reshaped
  /// would apply two sets of transforms to one signal.
  Future<Uint8List?> scriptBytes(LibraryEntry entry, int index);
}
