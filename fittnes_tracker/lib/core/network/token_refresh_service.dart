import 'dart:async';
import 'dart:convert';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/feature/auth/data/repositories/auth_repository.dart';
import 'package:dio/dio.dart';

/// Coordinates silent access-token renewal across every [ApiClient] instance.
///
/// Kept as a plain singleton rather than wired through Riverpod/GetIt —
/// [ApiClient] is constructed ad hoc throughout the app with no access to
/// either object graph, so this avoids introducing a new circular
/// dependency just to reach auth state.
/// How an attempt to renew the access token ended.
///
/// A `bool` could not say the one thing callers need: whether trying again
/// later can ever work. [failed] can (a timeout, a dropped connection, a 5xx
/// during a deploy); [sessionEnded] cannot — the refresh token is missing,
/// expired or revoked, the stored session has been cleared, and the user has
/// been sent to sign in. See docs/auth-session-expiry.md.
enum RefreshOutcome { refreshed, failed, sessionEnded }

class TokenRefreshService {
  TokenRefreshService._();

  static final TokenRefreshService instance = TokenRefreshService._();

  Future<RefreshOutcome>? _refreshing;

  final StreamController<void> _authExpiredController =
      StreamController<void>.broadcast();

  /// Fires when a refresh definitively fails (refresh token missing, expired,
  /// or revoked) — listeners should treat this as "the user is logged out"
  /// and reset auth state / navigate to the login screen.
  Stream<void> get onAuthExpired => _authExpiredController.stream;

  /// Attempts to renew the access token using the stored refresh token.
  /// Concurrent callers share the same in-flight attempt instead of each
  /// triggering their own refresh call (which would otherwise race and
  /// invalidate each other's rotated token).
  Future<RefreshOutcome> refreshIfNeeded(String baseUrl) {
    return _refreshing ??= _doRefresh(
      baseUrl,
    ).whenComplete(() => _refreshing = null);
  }

  /// Done once no renewal is in flight, however the last one ended. For a
  /// reader of the stored token that has no refresh interceptor of its own
  /// (the phone's hub connection): a restored session renews behind the first
  /// frame, and the token stored until it lands has expired.
  Future<void> get settled =>
      _refreshing?.then<void>((_) {}, onError: (_) {}) ?? Future.value();

  Future<RefreshOutcome> _doRefresh(String baseUrl) async {
    final refreshToken = await SecureTokenStorage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      // Nothing to renew with, so this session can never renew. If an access
      // token is still stored the app believes it is signed in and would get a
      // 401 on every request for good: end the session properly. If none is
      // stored it was already ended and announced — don't announce it again.
      if (await SecureTokenStorage.getToken() != null) {
        await SecureTokenStorage.clear();
        _authExpiredController.add(null);
      }
      return RefreshOutcome.sessionEnded;
    }

    try {
      final repo = AuthRepository(ApiClient(baseUrl: baseUrl));
      final user = await repo.refresh(refreshToken);
      // A restored session renews behind the first frame, so the user can sign
      // out (or another account sign in) while this is out: the answer belongs
      // to a session that is no longer stored, and saving it would bring that
      // session back. docs/startup-performance.md.
      if (!await _stillStored(refreshToken)) return RefreshOutcome.failed;
      await SecureTokenStorage.saveSession(
        token: user.token,
        refreshToken: user.refreshToken,
        userJson: jsonEncode(user.toJson()),
      );
      return RefreshOutcome.refreshed;
    } on DioException catch (e) {
      // The server only returns 401 when it has actually determined the
      // refresh token is invalid/expired/revoked (AuthController.Refresh) —
      // that's the one case where the session is really over. Anything else
      // (timeout, dropped connection, 5xx during a deploy) is transient: the
      // stored refresh token is still good, so don't wipe it or force a
      // logout — just fail this attempt and let the caller retry later.
      if (e.response?.statusCode == 401) {
        // Not this session's verdict any more: don't clear the next one's.
        if (!await _stillStored(refreshToken)) return RefreshOutcome.failed;
        await SecureTokenStorage.clear();
        _authExpiredController.add(null);
        return RefreshOutcome.sessionEnded;
      }
      return RefreshOutcome.failed;
    }
  }

  static Future<bool> _stillStored(String refreshToken) async =>
      await SecureTokenStorage.getRefreshToken() == refreshToken;
}
