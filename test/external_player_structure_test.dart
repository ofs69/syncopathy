import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Folders that each integrate one external player.
///
/// A new integration goes in this list, and the rules below then hold for it.
const _integrations = ['heresphere', 'videoframevr'];

/// Keeps the external-player code in the shape that lets a player be added
/// without touching the others: integrations depend on `external_player`, never
/// the reverse and never on each other.
void main() {
  /// Every import and export in [folder], as `file: target`.
  Iterable<(String, String)> directives(String folder) sync* {
    final pattern = RegExp(
      r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    for (final file in _dartFiles('lib/$folder')) {
      for (final match in pattern.allMatches(file.readAsStringSync())) {
        final target = match.group(1)!;
        // Resolve relative targets, so one cannot slip past as `../x/y.dart`.
        final resolved = target.contains(':')
            ? target.replaceFirst('package:syncopathy/', 'lib/')
            : p.posix.normalize(
                p.posix.join(p.posix.dirname(_posix(file.path)), target),
              );
        yield (_posix(file.path), resolved);
      }
    }
  }

  List<String> imports(String from, String of) => [
    for (final (file, target) in directives(from))
      if (target.startsWith('lib/$of/')) '$file imports $target',
  ];

  test('the shared code knows no particular player', () {
    expect(directives('external_player'), isNotEmpty);
    for (final player in _integrations) {
      expect(imports('external_player', player), isEmpty);
    }
  });

  test('integrations build on the shared code, not on each other', () {
    for (final player in _integrations) {
      expect(imports(player, 'external_player'), isNotEmpty, reason: player);
      for (final other in _integrations) {
        if (other != player) expect(imports(player, other), isEmpty);
      }
    }
  });

  test('only the coordinator moves the clock', () {
    final callers = [
      for (final file in _dartFiles('lib'))
        if (file.readAsStringSync().contains('.setClockOwner('))
          _posix(file.path),
    ];
    expect(callers, ['lib/external_player/external_player_coordinator.dart']);
  });
}

Iterable<File> _dartFiles(String folder) => Directory(folder)
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.endsWith('.dart'));

String _posix(String path) => p.posix.joinAll(p.split(path));
