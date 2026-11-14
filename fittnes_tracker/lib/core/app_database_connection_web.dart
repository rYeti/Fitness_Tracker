import 'package:drift/drift.dart';
import 'package:drift/web.dart';

/// Not encrypted: in a browser the key would live in the same origin as the
/// script that reads the data. docs/device-encryption-and-pinning.md §1.
QueryExecutor connect({bool background = false}) {
  return LazyDatabase(() async => WebDatabase('fittracker_db'));
}
