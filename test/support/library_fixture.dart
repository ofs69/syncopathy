import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/objectbox.g.dart';
import 'package:syncopathy/persistence/objectbox.dart';
import 'package:syncopathy/persistence/service/fast_hash_cache_service.dart';
import 'package:syncopathy/persistence/service/funscript_service.dart';
import 'package:syncopathy/persistence/service/library_cleanup_service.dart';

// Use real persistence without starting the app's long-lived media watcher.
class _TestLibrary extends Fake implements ObjectBox {
  @override
  final Store store;
  _TestLibrary(this.store);

  @override
  late final fastHashCacheService = FastHashCacheService(store);
  @override
  late final funscriptService = FunscriptService(store);
  @override
  late final libraryCleanupService = LibraryCleanupService(
    store,
    funscriptService,
  );
}

/// Use a new database for every test, including services that access oBox.
Future<Directory> openTestLibrary() async {
  final root = await Directory('build').createTemp('test-library-');
  addTearDown(() => root.delete(recursive: true));
  oBox = _TestLibrary(
    await openStore(directory: p.join(root.absolute.path, 'db')),
  );
  addTearDown(oBox.store.close);
  return root.absolute;
}
