import 'package:drift/drift.dart';
import 'package:drift/web.dart';
import 'package:web/web.dart' as web;

const _name = 'fittracker_db';

/// Not encrypted: in a browser the key would live in the same origin as the
/// script that reads the data. docs/device-encryption-and-pinning.md §1.
///
/// IndexedDB, never `localStorage`: drift writes the whole file after every
/// write, and `localStorage`'s ~5 MB cap was full after the bundled foods, so
/// nothing after them was kept. docs/web-database-storage.md.
QueryExecutor connect({bool background = false}) {
  return LazyDatabase(() async {
    final inIndexedDb = await DriftWebStorage.supportsIndexedDb();
    return WebDatabase.withStorage(
      // ignore: experimental_member_use
      inIndexedDb ? DriftWebStorage.indexedDb(_name) : DriftWebStorage(_name),
      // Runs once the store is open, so after drift copied an older
      // localStorage database into IndexedDB; the copy left there would keep
      // localStorage full for the tokens and prefs that still live in it.
      setup: inIndexedDb
          ? (_) => web.window.localStorage
            ..removeItem('moor_db_str_$_name')
            ..removeItem('moor_db_version_$_name')
          : null,
    );
  });
}
