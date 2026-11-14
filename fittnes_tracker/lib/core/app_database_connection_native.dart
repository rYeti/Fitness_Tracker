import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'database/encrypted_database.dart';
import 'network/server_config.dart';
import 'seed_exercises.dart';
import 'seed_verified_foods.dart';

/// The app's database, encrypted with SQLCipher where it can be. The app and
/// the WorkManager isolate ([background]) both come through here, so both use
/// the same key and the same file. docs/device-encryption-and-pinning.md §1.
QueryExecutor connect({bool background = false}) {
  return RetryingLazyDatabase(() async {
    return openAppDatabaseExecutor(
      directory: await getApplicationDocumentsDirectory(),
      keys: const SecureDatabaseKeyStore(),
      foreground: !background,
      onStartedFresh: _forgetWhatTheOldDatabaseHeld,
    );
  });
}

/// A new, empty database: the seeds must run again (their gates say "done"
/// for the file that was set aside), the next start pulls at once, and an
/// active workout that pointed at a row of the old file is forgotten.
Future<void> _forgetWhatTheOldDatabaseHeld() async {
  final prefs = await SharedPreferences.getInstance();
  await Future.wait([
    prefs.remove(exerciseSeedVersionPrefsKey),
    prefs.remove(verifiedFoodsSeedVersionPrefsKey),
    prefs.remove(lastPullPrefsKey),
    prefs.remove('active_workout_scheduled_id'),
    prefs.remove('active_workout_scheduled_date'),
    prefs.remove('active_workout_exercise_index'),
    prefs.remove('active_workout_set_index'),
  ]);
}
