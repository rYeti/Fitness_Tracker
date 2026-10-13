import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:ForgeForm/feature/auth/presentation/providers/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pushes whatever is pending, swallowing failures — offline is the ordinary
/// case for every caller.
///
/// For a caller about to ask the server something that depends on this
/// device's latest writes: sign-out, before counting what would be lost, and
/// the weekly check-in, before the server computes the week from the logs. A
/// push already running is joined rather than doubled ([SyncService.syncAll]).
Future<void> pushPendingChanges() async {
  try {
    if (await SecureTokenStorage.getToken() == null) return;
    final prefs = await SharedPreferences.getInstance();
    final serverUrl = prefs.getString(serverUrlPrefsKey) ?? serverUrlDefault;
    final db = sl<AppDatabase>();
    await SyncService(
      db: db,
      apiClient: ApiClient(baseUrl: serverUrl),
      mealTemplateDao: MealTemplateDao(db),
    ).syncAll();
  } catch (_) {
    // No network, or the server is down.
  }
}
