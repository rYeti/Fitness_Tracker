import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import 'package:ForgeForm/core/network/shared_http_adapter.dart';
import 'package:ForgeForm/core/utils/boot_timeline.dart';

// ── Configuration ────────────────────────────────────────────────────────────
// Replace with your RevenueCat public SDK keys from app.revenuecat.com
// (one per store — Android keys start with "goog_", iOS keys with "appl_").
const revenueCatApiKey = 'goog_bngAaflqXhTyOmLFSRWpMQnOQnW';
const revenueCatApiKeyIOS = '';

// The entitlement identifier set up in your RevenueCat dashboard.
const premiumEntitlementId = 'ForgeForm Pro';
const _premiumEntitlementId = premiumEntitlementId;

// SharedPreferences keys used to cache access state across cold starts.
const _prefIsPremium = 'access_is_premium';
const _prefIsTrainerClient = 'access_is_trainer_client';
const _prefIsTrainer = 'access_is_trainer';
const _prefTrainerId = 'access_trainer_id';
const _prefTrainerName = 'access_trainer_name';
const _prefRelationshipId = 'access_relationship_id';
const _prefProFromLicence = 'access_pro_from_licence';
const _prefProFromStore = 'access_pro_from_store';
// Who the cached flags above describe. They are account state, not device
// state: without this key a trainee's cached "not a trainer" was restored for
// the next account to sign in on the same device — see [AccessProvider.initialize].
const _prefCachedUserId = 'access_cached_user_id';
// ─────────────────────────────────────────────────────────────────────────────

/// Aggregates premium status from RevenueCat purchases and the server-side
/// trainer–client relationship. Any widget can read [hasPremiumAccess] to gate
/// features — no knowledge of the source is needed.
class AccessProvider extends ChangeNotifier {
  AccessProvider();

  /// Builds a provider in a known state, so role-gated UI can be tested
  /// without RevenueCat or a live `api/TrainerClient/status`.
  ///
  /// [roleKnown] stands in for a cached role. Pass `roleKnown: false` *and*
  /// `roleResolved: false` for the first-sign-in state, where nobody has
  /// answered the role question yet — [roleResolved] implies [roleKnown].
  @visibleForTesting
  AccessProvider.withState({
    bool isPremium = false,
    bool isTrainerClient = false,
    bool isTrainer = false,
    bool proFromLicence = false,
    bool proFromStore = false,
    DateTime? proEndsAt,
    bool initialized = true,
    bool roleResolved = true,
    bool roleKnown = true,
    String? trainerId,
    String? trainerName,
    String? relationshipId,
    bool healthConsentRequired = false,
    bool emailUnconfirmed = false,
  }) : _isPremium = isPremium,
       _isTrainerClient = isTrainerClient,
       _isTrainer = isTrainer,
       _proFromLicence = proFromLicence,
       _proFromStore = proFromStore,
       _proEndsAt = proEndsAt,
       _initialized = initialized,
       _roleResolved = roleResolved,
       _roleFromCache = roleKnown,
       _trainerId = trainerId,
       _trainerName = trainerName,
       _relationshipId = relationshipId,
       _healthConsentRequired = healthConsentRequired,
       _emailUnconfirmed = emailUnconfirmed;

  bool _isPremium = false;
  bool _isTrainerClient = false;
  bool _isTrainer = false;
  bool _proFromLicence = false;
  bool _proFromStore = false;
  DateTime? _proEndsAt;
  bool _initialized = false;
  bool _roleResolved = false;
  /// Whether the flags restored in [initialize] included a role for *this*
  /// account. Backs [roleKnown]; see it for why an absent cache is not a
  /// "no".
  bool _roleFromCache = false;
  String? _trainerId;
  String? _trainerName;
  String? _relationshipId;
  bool _healthConsentRequired = false;
  bool _emailUnconfirmed = false;

  bool get isPremium => _isPremium;
  bool get isTrainerClient => _isTrainerClient;
  bool get isTrainer => _isTrainer;

  /// This user's trainer, when they have one.
  ///
  /// Chat needs it: from a trainee's seat the trainer is the "other party" that
  /// identifies the thread, both on the hub and on the REST routes. The status
  /// endpoint has always returned it — it just wasn't being read.
  String? get trainerId => _trainerId;
  String? get trainerName => _trainerName;

  /// The id of this user's Active relationship as a client: what "Leave trainer"
  /// deletes (`DELETE api/TrainerClient/{id}`).
  String? get relationshipId => _relationshipId;

  /// True when the server says this account has not yet given explicit consent to
  /// the processing of its health data (Art. 9(2)(a) GDPR). Deliberately not cached:
  /// a start without a network skips the question rather than asking from stale
  /// state, and the next start that reaches the server asks. Defaults to false, so
  /// nothing is asked until the server says so.
  bool get healthConsentRequired => _healthConsentRequired;

  /// The consent was recorded; stop asking.
  void healthConsentGiven() {
    _healthConsentRequired = false;
    notifyListeners();
  }

  /// True while the server says this account's email address has not been
  /// confirmed (`emailUnconfirmed` on the status answer, issue #200). Nothing is
  /// refused meanwhile; [EmailConfirmationNotice] asks and offers a resend. Like
  /// [healthConsentRequired], never cached and false until the server says so,
  /// so an older API, or a start without a network, shows nothing.
  bool get emailUnconfirmed => _emailUnconfirmed;

  /// The server answered that the address is already confirmed; stop asking.
  void emailConfirmed() {
    _emailUnconfirmed = false;
    notifyListeners();
  }

  /// Whether the server says this user's Pro comes from a licence — their
  /// trainer's paid, current one, or their own.
  ///
  /// Computed server-side and never inferred here. See [hasPremiumAccess].
  bool get proFromLicence => _proFromLicence;

  /// Whether the server says this user holds the store's Pro entitlement, as
  /// RevenueCat's webhook last reported it.
  ///
  /// [isPremium] asks RevenueCat from the device, which the web build can't
  /// (the SDK's script is blocked there). Without this a user who bought Pro on
  /// their phone had none in the browser.
  bool get proFromStore => _proFromStore;

  /// Whether Pro can be bought on this platform. The store SDK only runs in
  /// the Android and iOS apps; everywhere else the paywall has nothing to sell.
  static bool get canPurchaseHere =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// When licence-derived Pro runs out, set only while the licence granting it
  /// is inside its post-lapse grace window. The trainee gets warned before a
  /// feature locks rather than discovering it the hard way.
  DateTime? get proEndsAt => _proEndsAt;

  /// True when Pro is about to lapse because someone else stopped paying.
  bool get proIsLapsing => _proFromLicence && _proEndsAt != null;

  /// Whether the server has been asked about this user's role since launch.
  ///
  /// Distinct from [initialized], which flips as soon as the *cached* flags are
  /// restored — on a first sign-in there is no cache, so [isTrainer] is false
  /// until the network check lands. Anything that would treat a trainer as a
  /// trainee must wait for this, or it will briefly do the wrong thing.
  ///
  /// Set even when the check fails: offline, the cached answer is the best
  /// available and callers shouldn't hang forever waiting for better.
  bool get roleResolved => _roleResolved;

  /// Whether the role question has been *answered* for this account at all —
  /// by this session's check ([roleResolved]) or by a cached answer from an
  /// earlier session for the same user.
  ///
  /// The weaker signal, and the right one for anything that would otherwise
  /// read an unanswered role as "not a trainer". [isTrainer] is a `bool`, so
  /// "no" and "nobody has asked yet" look identical to it; on a first sign-in
  /// only the second is true, and treating it as the first is what sent a
  /// newly registered trainer to the trainee dashboard.
  ///
  /// Deliberately weaker than [roleResolved]: a cached answer for the same
  /// account is a real answer, so a returning trainee isn't made to wait on
  /// the network before their own app renders.
  bool get roleKnown => _roleResolved || _roleFromCache;

  /// True if the user has access to premium features from ANY source: their own
  /// purchase (seen by this device or by the server), or a licence that grants it.
  ///
  /// Deliberately *not* `|| _isTrainerClient`. Being someone's client used to
  /// grant Pro outright, which made premium free to anyone willing to register a
  /// second account and invite themselves — invite codes cost nothing to mint.
  /// Pro now derives only from [proFromLicence], which the server computes from
  /// a paid, current licence. Do not reintroduce a relationship-based grant.
  bool get hasPremiumAccess => _isPremium || _proFromStore || _proFromLicence;

  bool get initialized => _initialized;

  /// Called once after the user successfully logs in (or session is restored).
  /// [userId] is the server UUID used as RevenueCat's appUserID so purchase
  /// history follows the account rather than the device.
  Future<void> initialize({
    required String userId,
    required String serverBaseUrl,
    required FutureOr<String> bearerToken,
  }) async {
    final session = ++_session;
    // Restore cached values immediately so UI is correct while we re-check —
    // but only the ones cached for *this* account. The cache is a snapshot of
    // one user's access, and the device may have been someone else's last:
    // restoring their flags means answering "is this a trainer?" and "is this
    // Pro?" with a stranger's answer until the network lands.
    final prefs = await SharedPreferences.getInstance();
    final cachedUserId = prefs.getString(_prefCachedUserId);
    final cacheIsOurs = cachedUserId == userId;
    _isPremium = (cacheIsOurs ? prefs.getBool(_prefIsPremium) : null) ?? false;
    _isTrainerClient =
        (cacheIsOurs ? prefs.getBool(_prefIsTrainerClient) : null) ?? false;
    _isTrainer = (cacheIsOurs ? prefs.getBool(_prefIsTrainer) : null) ?? false;
    // A role was cached for this user, so [isTrainer] above is an answer rather
    // than a default. Absent (first sign-in, or another account's cache), the
    // role stays unknown until _checkTrainerClient lands — see [roleKnown].
    _roleFromCache = cacheIsOurs && prefs.containsKey(_prefIsTrainer);
    // Cached alongside the role flags for the same reason: on a cold start the
    // trainee's chat entry point should be right before the network answers.
    _trainerId = cacheIsOurs ? prefs.getString(_prefTrainerId) : null;
    _trainerName = cacheIsOurs ? prefs.getString(_prefTrainerName) : null;
    _relationshipId = cacheIsOurs ? prefs.getString(_prefRelationshipId) : null;
    _healthConsentRequired = false;
    _emailUnconfirmed = false;
    _proFromLicence =
        (cacheIsOurs ? prefs.getBool(_prefProFromLicence) : null) ?? false;
    _proFromStore =
        (cacheIsOurs ? prefs.getBool(_prefProFromStore) : null) ?? false;
    _initialized = true;
    notifyListeners();

    // Re-check both sources in parallel. The token may still be renewing (a
    // restored session no longer waits for that before the first frame), so
    // the status check waits for it; RevenueCat doesn't need it.
    await Future.wait([
      _checkRevenueCat(userId),
      Future(() async {
        final token = await bearerToken;
        if (session != _session) return;
        await _checkTrainerClient(serverBaseUrl, token, session: session);
      }),
    ]);
    // Signed out, or another account signed in, while this was out: these
    // answers aren't the current account's to keep.
    if (session != _session) return;

    // Persist so the next cold start has correct values before the network
    // check. Stamped with the account they describe, so the next sign-in can
    // tell whose answers these are.
    await Future.wait([
      prefs.setString(_prefCachedUserId, userId),
      _persistFlags(prefs),
    ]);
    notifyListeners();
  }

  /// Written together: each write is its own platform-channel round trip.
  Future<void> _persistFlags(SharedPreferences prefs) => Future.wait([
    prefs.setBool(_prefIsPremium, _isPremium),
    prefs.setBool(_prefIsTrainerClient, _isTrainerClient),
    prefs.setBool(_prefIsTrainer, _isTrainer),
    _persistTrainer(prefs),
    prefs.setBool(_prefProFromLicence, _proFromLicence),
    prefs.setBool(_prefProFromStore, _proFromStore),
  ]);

  /// Re-checks access (e.g. after a purchase or trainer assignment).
  Future<void> refresh({
    required String serverBaseUrl,
    required String bearerToken,
  }) async {
    await Future.wait([
      _checkRevenueCat(null), // userId already set in RevenueCat SDK
      _checkTrainerClient(serverBaseUrl, bearerToken),
    ]);
    await _persistFlags(await SharedPreferences.getInstance());
    notifyListeners();
  }

  /// Reads the status answer again and nothing else: no store check, no
  /// cached flags written. For a screen that waits on a server-side change it
  /// can't be told about, such as the address confirmed in a browser (issue
  /// #200). A failure keeps what was known.
  Future<void> recheckStatus({
    required String serverBaseUrl,
    required String bearerToken,
  }) => _checkTrainerClient(serverBaseUrl, bearerToken);

  /// Bumped by [initialize] and [reset]. A restored session's status check
  /// waits for the token's renewal, which can outlast a sign-out and the next
  /// sign-in; its answer is then the previous account's.
  int _session = 0;

  /// Clears all access flags. Call on logout.
  Future<void> reset() async {
    _session++;
    _isPremium = false;
    _isTrainerClient = false;
    _isTrainer = false;
    _proFromLicence = false;
    _proFromStore = false;
    _proEndsAt = null;
    _initialized = false;
    _roleResolved = false;
    _roleFromCache = false;
    _trainerId = null;
    _trainerName = null;
    _relationshipId = null;
    _healthConsentRequired = false;
    _emailUnconfirmed = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefCachedUserId);
    await prefs.remove(_prefIsPremium);
    await prefs.remove(_prefIsTrainerClient);
    await prefs.remove(_prefIsTrainer);
    await prefs.remove(_prefTrainerId);
    await prefs.remove(_prefTrainerName);
    await prefs.remove(_prefRelationshipId);
    await prefs.remove(_prefProFromLicence);
    await prefs.remove(_prefProFromStore);
    // Not on the web: the plugin's script is blocked there (web/index.html), so its
    // calls never complete and sign-out would wait on them forever.
    if (!kIsWeb) {
      try {
        await Purchases.logOut();
      } catch (_) {}
    }
    notifyListeners();
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  /// Writes the trainer fields, removing rather than storing nulls so a user who
  /// left their trainer doesn't keep a stale coach on the next cold start.
  Future<void> _persistTrainer(SharedPreferences prefs) async {
    final id = _trainerId;
    final name = _trainerName;
    if (id == null) {
      await prefs.remove(_prefTrainerId);
    } else {
      await prefs.setString(_prefTrainerId, id);
    }
    if (name == null) {
      await prefs.remove(_prefTrainerName);
    } else {
      await prefs.setString(_prefTrainerName, name);
    }
    final relationshipId = _relationshipId;
    if (relationshipId == null) {
      await prefs.remove(_prefRelationshipId);
    } else {
      await prefs.setString(_prefRelationshipId, relationshipId);
    }
  }

  Future<void> _checkRevenueCat(String? userId) async {
    if (!canPurchaseHere) return;
    final apiKey = Platform.isIOS ? revenueCatApiKeyIOS : revenueCatApiKey;
    if (apiKey.isEmpty) return;
    try {
      if (!(await Purchases.isConfigured)) {
        final config = PurchasesConfiguration(apiKey);
        if (userId != null) config.appUserID = userId;
        await Purchases.configure(config);
      } else if (userId != null) {
        await Purchases.logIn(userId);
      }
      final info = await Purchases.getCustomerInfo();
      _isPremium = info.entitlements.active.containsKey(_premiumEntitlementId);
    } catch (_) {
      // Keep cached value on failure — network may be unavailable.
    }
  }

  /// Fetches the current RevenueCat offering, or `null` if none is configured
  /// (e.g. no products set up yet in the dashboard) or the SDK isn't
  /// configured for this platform. Used to validate before presenting a
  /// paywall so callers can show a friendly message instead of a broken UI.
  Future<Offering?> getCurrentOffering() async {
    if (!canPurchaseHere) return null;
    try {
      final offerings = await Purchases.getOfferings();
      return offerings.current;
    } catch (_) {
      return null;
    }
  }

  /// Restores previously purchased entitlements onto this account (e.g. the
  /// user reinstalled the app or is signing in on a new device). Returns the
  /// resulting premium status. Throws on failure so the caller can surface
  /// an error to the user.
  Future<bool> restorePurchases() async {
    if (kIsWeb) return _isPremium;
    final info = await Purchases.restorePurchases();
    _isPremium = info.entitlements.active.containsKey(_premiumEntitlementId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefIsPremium, _isPremium);
    notifyListeners();
    return _isPremium;
  }

  /// Asks the server to re-read this user's store entitlement from RevenueCat, for
  /// where the store can't be asked from here. False means it couldn't be asked,
  /// which is not a "no": [refresh] swallows its failures, so this is the only
  /// thing that can tell the two apart.
  Future<bool> recheckStoreOnServer({
    required String serverBaseUrl,
    required String bearerToken,
  }) async {
    try {
      await _statusClient(serverBaseUrl).post(
        'api/revenuecat/refresh',
        options: Options(headers: {'Authorization': 'Bearer $bearerToken'}),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The signed-in user's own web purchase link: RevenueCat's hosted checkout,
  /// built by the server with this account's id. Null while the web sells
  /// nothing, and when the server couldn't be asked. docs/web-pro-billing.md.
  Future<Uri?> webPurchaseLink({
    required String serverBaseUrl,
    required String bearerToken,
  }) async {
    try {
      final response = await _statusClient(serverBaseUrl).get<dynamic>(
        'api/revenuecat/web-purchase-link',
        options: Options(headers: {'Authorization': 'Bearer $bearerToken'}),
      );
      final url = response.data is Map ? response.data['url'] : null;
      return url is String ? Uri.tryParse(url) : null;
    } catch (_) {
      return null;
    }
  }

  /// Applies one `api/TrainerClient/status` response.
  ///
  /// Split out from the request so the parsing can be tested without standing up
  /// an HTTP layer — this is the shape the rest of the app's role gating and the
  /// trainee's chat surface both depend on.
  @visibleForTesting
  void applyStatusPayload(Map<String, dynamic> payload) {
    _isTrainerClient = payload['isTrainerClient'] as bool? ?? false;
    _isTrainer = payload['isTrainer'] as bool? ?? false;
    _trainerId = payload['trainerId'] as String?;
    _trainerName = payload['trainerName'] as String?;
    _relationshipId = payload['relationshipId'] as String?;
    _healthConsentRequired = payload['healthConsentRequired'] as bool? ?? false;
    _emailUnconfirmed = payload['emailUnconfirmed'] as bool? ?? false;
    // Server-computed. The client must never derive premium from
    // `isTrainerClient` — see hasPremiumAccess.
    _proFromLicence = payload['proFromLicence'] as bool? ?? false;
    _proFromStore = payload['proFromStore'] as bool? ?? false;
    final proEnds = payload['proEndsAt'];
    _proEndsAt = proEnds is String ? DateTime.tryParse(proEnds)?.toLocal() : null;
    notifyListeners();
  }

  /// One [Dio] per base URL, kept for the process's lifetime.
  ///
  /// A fresh Dio means a fresh HttpClient, which means a fresh TCP connection and TLS
  /// handshake — paid on a call that gates the Trainer Console's first paint, and paid
  /// again on every refresh. Reusing it keeps the connection alive; the bearer token
  /// stays a per-request header because the caller supplies it, not this class.
  static final Map<String, Dio> _statusClients = {};

  static Dio _statusClient(String baseUrl) => _statusClients.putIfAbsent(
    baseUrl,
    () {
      final dio = Dio(
        BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      // The same pool as every ApiClient: this call runs alongside the rest
      // of a start's requests, and a pool of its own was one more handshake.
      final shared = sharedHttpAdapter;
      if (shared != null) dio.httpClientAdapter = shared;
      return dio;
    },
  );

  Future<void> _checkTrainerClient(
    String baseUrl,
    String token, {
    int? session,
  }) async {
    // Resolved either way, and set *before* the notify that announces it:
    // offline, the cached answer is all there is, and a gate waiting on this
    // used to wait on the next notify too, which came only after RevenueCat.
    // Neither for a session that has since ended ([_session]).
    try {
      final response = await _statusClient(baseUrl).get(
        'api/TrainerClient/status',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      if (session != null && session != _session) return;
      _roleResolved = true;
      BootTimeline.mark('status answered');
      applyStatusPayload(response.data as Map<String, dynamic>);
    } catch (_) {
      // Keep cached value on failure.
      if (session != null && session != _session) return;
      _roleResolved = true;
      notifyListeners();
    }
  }
}
