import 'package:drift/drift.dart';

import 'sync_tables.dart';

class FoodItem extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get calories => integer()();
  IntColumn get protein => integer()();
  IntColumn get carbs => integer()();
  IntColumn get fat => integer()();
  IntColumn get gramm => integer().withDefault(const Constant(100))();
  BoolColumn get hiddenFromRecent =>
      boolean().withDefault(const Constant(false))();

  /// JSON-encoded [ExtendedNutrients]. Null for custom foods and any entry
  /// added before this column was introduced.
  TextColumn get extendedNutrientsJson => text().nullable()();

  /// Maps to [SyncStatus] by index.
  IntColumn get syncStatus => integer().withDefault(const Constant(0))();

  /// Bumped by the database on every local change — see [SyncStatus] and
  /// `lib/core/sync/sync_triggers.dart`.
  IntColumn get localRev => integer().withDefault(const Constant(0))();

  /// The row's global id, minted on insert ([newSyncId]) or taken from the
  /// server on pull. Whether the server has it yet is [syncStatus]'s to say.
  TextColumn get serverId => text().nullable().clientDefault(newSyncId)();

  /// OpenFoodFacts product code (barcode) — stored when a food is added from
  /// the online database so serving sizes can be re-fetched on edit.
  TextColumn get openFoodFactsId => text().nullable()();
}

class UserSettings extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get dailyCalorieGoal =>
      integer().withDefault(const Constant(2000))();
  /// `system`, `light` or `dark` (`ThemeMode.name`). A client default, not a
  /// SQL one: an install made before it keeps `DEFAULT 'light'` in its DDL,
  /// which a row inserted after an account switch would otherwise take.
  TextColumn get themeMode => text().clientDefault(() => 'system')();
  // Profile fields
  TextColumn get name => text().withDefault(const Constant(''))();
  IntColumn get age => integer().withDefault(const Constant(30))();
  IntColumn get heightCm => integer().withDefault(const Constant(170))();
  TextColumn get sex => text().withDefault(const Constant('male'))();
  IntColumn get activityLevel => integer().withDefault(const Constant(1))();
  IntColumn get goalType => integer().withDefault(const Constant(1))();
  // Weight tracking fields. Null until the user says: a default here was
  // shown as their weight (docs/weight-goal-defaults.md).
  RealColumn get startingWeight => real().nullable()();
  RealColumn get goalWeight => real().nullable()();

  /// The nutrition targets the user's trainer set, exactly as the server's
  /// `trainerTargets` sent them (`NutritionTargets.encode`), or null for none.
  /// While set they replace [dailyCalorieGoal], which stays the user's own
  /// goal underneath.
  ///
  /// Server-owned: not one of the pushed columns in `sync_triggers.dart`, so
  /// writing it never marks the row dirty and the push never sends it, and the
  /// pull writes it even over a row with an unsent edit
  /// (`BodySync._pullUserSettings`). One JSON column rather than eight: it is
  /// only ever replaced whole. Added in schema 48; see
  /// docs/trainer-nutrition-targets.md.
  TextColumn get trainerTargetsJson => text().nullable()();

  /// The user's own nutrition goals as the server's `goals` sent them
  /// (`NutritionTargets.encode`), or null while this device has never had any:
  /// then the push sends no `goals` and the server keeps what it holds. The
  /// training-day calories in it are always [dailyCalorieGoal]'s, never its
  /// own (`NutritionTargets.ownGoals`). User-owned and pushed, unlike
  /// [trainerTargetsJson]. Added in schema 52; see docs/own-nutrition-goals.md.
  TextColumn get ownGoalsJson => text().nullable()();

  /// Maps to [SyncStatus] by index. Defaults to [SyncStatus.pending]: a row
  /// this device made holds values the server has not seen.
  ///
  /// The settings went without one until schema 46, on the grounds that the
  /// endpoint is an upsert. That left the pull unable to tell an edit not yet
  /// sent from a clean copy, so it only ever filled in a device with no row,
  /// and the push, unable to tell either, sent the row whole from every new
  /// process — which on a fresh install sent the defaults the pull had just
  /// left in place of the account's own theme. See
  /// `docs/test-phone-findings-2026-10.md` §8.1.
  IntColumn get syncStatus => integer().withDefault(const Constant(0))();

  /// Bumped by the database on every local change — see [SyncStatus] and
  /// `lib/core/sync/sync_triggers.dart`.
  IntColumn get localRev => integer().withDefault(const Constant(0))();
}

class MealTable extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get date => dateTime()();
  TextColumn get category => text()();
  IntColumn get foodItemId => integer()();

  /// Maps to [SyncStatus] by index.
  IntColumn get syncStatus => integer().withDefault(const Constant(0))();

  /// Bumped by the database on every local change — see [SyncStatus] and
  /// `lib/core/sync/sync_triggers.dart`.
  IntColumn get localRev => integer().withDefault(const Constant(0))();

  /// The row's global id, minted on insert ([newSyncId]) or taken from the
  /// server on pull. Whether the server has it yet is [syncStatus]'s to say.
  TextColumn get serverId => text().nullable().clientDefault(newSyncId)();
}

class MealFoodTable extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get mealId => integer().references(MealTable, #id)();
  IntColumn get foodEntryId => integer().references(FoodItem, #id)();

  /// The entry's global id, minted on insert ([newSyncId]) or taken from the
  /// server on pull. A dirty meal's push upserts each of its foods under these
  /// ids (`POST api/Meal/{id}/foods/batch`), and a removed one is deleted by
  /// its id — which is what tells two portions of the same food apart.
  TextColumn get serverId => text().nullable().clientDefault(newSyncId)();

  /// Set on an entry whose id the schema-42 migration minted, rather than the
  /// device when the food was logged. Such an entry may already be on the
  /// server under an id this device never heard: an older build's foods batch
  /// could commit and lose its answer. Before the meal's foods are next sent,
  /// the entry takes the id of an unclaimed server entry of the same meal and
  /// food, if there is one, and the flag is cleared either way. See
  /// `_healBackfilledEntries` and `docs/sync-architecture.md` §21.
  BoolColumn get idBackfilled =>
      boolean().withDefault(const Constant(false))();
}

/// Curated verified foods (per-100g values) shown above crowdsourced search
/// results. Seeded from a bundled JSON asset; designed so a BLS 4.0 export
/// (blsdb.de) can be dropped in as the seed source without code changes.
/// Deliberately separate from [FoodItem]: never synced to the server, never
/// in the recent-foods list, and survives logout wipes.
class VerifiedFoodTable extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get nameDe => text().nullable()();
  IntColumn get calories => integer()();
  RealColumn get protein => real()();
  RealColumn get carbs => real()();
  RealColumn get fat => real()();

  /// Source key, e.g. the BLS SBLS code — kept for attribution/versioning.
  TextColumn get sourceCode => text().nullable()();

  /// JSON-encoded [ExtendedNutrients], joined in from the BLS 4.0 nutrient
  /// matrix at seed-generation time (`tool/generate_verified_foods.py`), not
  /// computed on-device. Null for a food the join found no BLS row for —
  /// there are none as of seed v3, but the column stays nullable so a future
  /// seed source need not guarantee full coverage.
  TextColumn get extendedNutrientsJson => text().nullable()();
}

// Persistent search cache table
class SearchCacheTable extends Table {
  TextColumn get query => text()();
  TextColumn get json => text()(); // raw json array of products
  IntColumn get ts => integer()(); // epoch millis
  @override
  Set<Column> get primaryKey => {query};
}

class UserTable extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get username => text().unique()();
  TextColumn get email => text().unique()();
  TextColumn get passwordHash => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get profileImageUrl => text().nullable()();
  TextColumn get firstName => text().withDefault(const Constant(''))();
  TextColumn get lastName => text().withDefault(const Constant(''))();

  /// Stored as milliseconds since epoch (nullable — not required at registration time).
  DateTimeColumn get dateOfBirth => dateTime().nullable()();
}
