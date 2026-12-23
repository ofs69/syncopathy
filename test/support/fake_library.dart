import 'dart:typed_data';

import 'package:syncopathy/external_player/library/published_library.dart';

/// A library backed by whatever the test puts in it, so the request handling
/// can be driven without ObjectBox or a media scan.
class FakeLibrary implements PublishedLibrary {
  final Map<String, LibraryEntry> entries;
  final Map<String, Uint8List> thumbnails;
  final Map<String, List<Uint8List>> scriptFiles;
  final Map<String, int> fileSizes;

  /// How often the whole library was asked for.
  int listed = 0;

  FakeLibrary(
    this.entries, {
    Map<String, Uint8List>? thumbnails,
    Map<String, List<Uint8List>>? scriptFiles,
    Map<String, int>? fileSizes,
  }) : thumbnails = thumbnails ?? {},
       scriptFiles = scriptFiles ?? {},
       fileSizes = fileSizes ?? {};

  @override
  List<LibrarySection> sections() => [
    LibrarySection(name: 'Interactive', entries: entries.values.toList()),
  ];

  @override
  LibraryEntry? entryById(String id) => entries[id];

  @override
  List<LibraryEntry> allEntries() {
    listed++;
    return entries.values.toList();
  }

  @override
  int? indexedFileSize(LibraryEntry entry) => fileSizes[entry.id];

  @override
  Future<LibraryThumbnail?> thumbnail(LibraryEntry entry) async {
    final bytes = thumbnails[entry.id];
    return bytes == null ? null : LibraryThumbnail(bytes, 'image/jpeg');
  }

  @override
  List<LibraryScript> scripts(LibraryEntry entry) {
    final files = scriptFiles[entry.id] ?? const [];
    return [
      for (var i = 0; i < files.length; i++)
        LibraryScript(index: i, name: i == 0 ? 'Script' : 'axis$i'),
    ];
  }

  @override
  Future<Uint8List?> scriptBytes(LibraryEntry entry, int index) async {
    final files = scriptFiles[entry.id] ?? const [];
    return index >= 0 && index < files.length ? files[index] : null;
  }
}
