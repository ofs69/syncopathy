import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/persistence/entities/fast_hash_cache.dart';
import 'package:syncopathy/persistence/fast_file_hash.dart';

import '../support/library_fixture.dart';

void main() {
  late File file;
  setUp(() async {
    final root = await openTestLibrary();
    file = File(p.join(root.path, 'sample.bin'));
  });

  test(
    'hashes the whole file through 8 KiB and only the ends above it',
    () async {
      for (final size in [0, 1, 8192, 8193, 16000]) {
        final bytes = List.generate(size, (i) => i % 251);
        await file.writeAsBytes(bytes);
        final sampled = size <= 8192
            ? bytes
            : [...bytes.take(4096), ...bytes.skip(size - 4096)];
        final expected = sha256.convert([
          ...sampled,
          ...size.toString().codeUnits,
        ]);
        expect(
          await fastFileHash(file),
          expected.toString(),
          reason: 'size $size',
        );
      }
    },
  );

  test(
    'cache hits require matching size and time and an existing file',
    () async {
      final cache = oBox.fastHashCacheService;
      Future<String?> read() => fastFileHash(file, cacheService: cache);
      await file.writeAsString('a');
      final original = await read();
      expect(original, isNotNull);
      final entry = cache.getByPath(file.path)!;
      expect(entry.hash, original);
      entry.hash = 'cached';
      cache.put(entry);
      expect(await read(), 'cached');
      entry.mtime -= 10000;
      cache.put(entry);
      expect(await read(), original);
      entry.mtime += 10000;
      entry.size++;
      cache.put(entry);
      expect(await read(), original);
      expect(oBox.store.box<FastHashCache>().count(), 1);
      await file.delete();
      expect(await read(), isNull);
    },
  );
}
