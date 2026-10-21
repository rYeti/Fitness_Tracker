import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The nutrient keys the caller's trainer has pinned for them to track,
/// read-only — the trainee side of the Trainer Console's "Tracked nutrients"
/// picker. See docs/trainer-console-micronutrients.md.
class NutrientPinsApi {
  final ApiClient _client;

  NutrientPinsApi({ApiClient? client})
    : _client = client ?? sl<ApiClient>(instanceName: backendApiClient);

  // Per account, like ProfileSetupPrefs: two people on one phone must not
  // see each other's pins. Only what the screen shows until the server
  // answers — never read back as the truth.
  static String _cacheKey(String userId) => 'nutrient_pins_$userId';

  /// The pins this account last saw, or null if it never has.
  static Future<List<String>?> cachedPins(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_cacheKey(userId));
  }

  static Future<void> _remember(String userId, List<String> keys) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_cacheKey(userId), keys);
  }

  /// Defaults (fibre/sugar/sodium) for a caller with no active trainer, or
  /// whose trainer never chose — the server applies that default, not this
  /// client. Remembered under [userId] for the next launch.
  Future<List<String>> fetchMyPins({String? userId}) async {
    final response = await _client.get('api/TrainerClient/my-nutrient-pins');
    final keys = (response.data as List).cast<String>();
    if (userId != null) await _remember(userId, keys);
    return keys;
  }

  /// Replaces the caller's own pinned-nutrients selection. Only valid for a
  /// user with no active trainer who holds the RevenueCat premium
  /// entitlement — the server refuses with 403 otherwise (a linked client's
  /// pins are their trainer's to set).
  Future<void> setMyPins(List<String> keys, {String? userId}) async {
    await _client.put('api/TrainerClient/my-nutrient-pins', data: keys);
    if (userId != null) await _remember(userId, keys);
  }
}
