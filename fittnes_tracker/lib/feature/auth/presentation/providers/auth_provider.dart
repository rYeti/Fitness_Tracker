import 'dart:async';
import 'dart:convert';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/network/server_config.dart';
import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/core/network/token_refresh_service.dart';
import 'package:ForgeForm/core/utils/app_logger.dart';
import 'package:ForgeForm/core/utils/boot_timeline.dart';
import 'package:ForgeForm/feature/auth/data/models/account_type.dart';
import 'package:ForgeForm/feature/auth/data/models/auth_failure.dart';
import 'package:ForgeForm/feature/auth/data/models/auth_response_model.dart';
import 'package:ForgeForm/feature/auth/data/repositories/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/services/push_service.dart';

class AuthState {
  final bool isLoading;
  final AuthResponseModel? user;

  /// The failure case, not a sentence — the screen localizes it. See
  /// [AuthFailure].
  final AuthFailure? error;

  const AuthState({
    this.isLoading = false,
    this.user = null,
    this.error = null,
  });

  bool get isAuthenticated => user != null;
}

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthRepository _authRepository;

  AuthNotifier(this._authRepository) : super(const AuthState());

  /// The access token's renewal started by [restoreSession], if it started
  /// one; done when the stored token is the best there is. Never fails.
  Future<void> get sessionRenewal => _sessionRenewal ?? Future.value();
  Future<void>? _sessionRenewal;

  /// Restores the stored session without waiting on the network.
  ///
  /// An expired access token used to be renewed here, before the first frame:
  /// after a few hours away that is every start, and it waited on an API that
  /// Cloud Run had scaled to zero. The session is now shown at once and renewed
  /// in [sessionRenewal]. docs/startup-performance.md.
  Future<void> restoreSession() async {
    final userJson = await SecureTokenStorage.getUser();
    if (userJson == null) return;
    try {
      final user = AuthResponseModel.fromJson(
        Map<String, dynamic>.from(jsonDecode(userJson) as Map),
      );
      if (user.expiration.isAfter(DateTime.now())) {
        state = AuthState(user: user);
        return;
      }

      // Access token looks expired (by the device's own clock, which may be
      // wrong). With a refresh token the session stands while it renews.
      final refreshToken = await SecureTokenStorage.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        await SecureTokenStorage.clear();
        return;
      }
      state = AuthState(user: user);
      _sessionRenewal = _renew();
    } catch (_) {
      await SecureTokenStorage.clear();
    }
  }

  /// Through [TokenRefreshService], never `_authRepository.refresh`: the first
  /// screen's requests 401 on the old token and renew there too, and two
  /// renewals spending one refresh token trip reuse detection, which revokes
  /// the whole chain. A refused refresh token ends the session through
  /// `onAuthExpired` (back to sign-in); a failed attempt keeps the stale
  /// session, as before, so a start without Wi-Fi isn't a sign-out.
  ///
  /// Never throws: the refresh catches only Dio's errors, and a keystore read
  /// or a malformed answer failing here would fail [sessionRenewal], which
  /// the start's status check waits on (and nothing awaits that check).
  Future<void> _renew() async {
    try {
      final outcome = await TokenRefreshService.instance.refreshIfNeeded(
        _authRepository.baseUrl,
      );
      BootTimeline.mark('session renewed (${outcome.name})');
      if (outcome != RefreshOutcome.refreshed) return;
      final userJson = await SecureTokenStorage.getUser();
      if (userJson == null) return;
      state = AuthState(
        user: AuthResponseModel.fromJson(
          Map<String, dynamic>.from(jsonDecode(userJson) as Map),
        ),
      );
    } catch (e) {
      // The stale session stands, as for a failed attempt.
      AppLogger.w('Session renewal failed: $e');
    }
  }

  Future<void> login(String username, String password) async {
    state = const AuthState(isLoading: true);
    try {
      final user = await _authRepository.login(username, password);
      await SecureTokenStorage.saveSession(
        token: user.token,
        refreshToken: user.refreshToken,
        userJson: jsonEncode(user.toJson()),
      );
      state = AuthState(user: user);
    } catch (e) {
      state = AuthState(error: classifyAuthError(e, registering: false));
    }
  }

  Future<void> register(
    String username,
    String email,
    String password,
    String firstName,
    String lastName,
    DateTime dateOfBirth,
    AccountType accountType,
  ) async {
    state = const AuthState(isLoading: true);

    try {
      final user = await _authRepository.register(
        username,
        email,
        password,
        firstName,
        lastName,
        dateOfBirth,
        accountType,
      );
      await SecureTokenStorage.saveSession(
        token: user.token,
        refreshToken: user.refreshToken,
        userJson: jsonEncode(user.toJson()),
      );
      state = AuthState(user: user);
    } catch (e) {
      state = AuthState(error: classifyAuthError(e, registering: true));
    }
  }

  Future<void> updateProfile({
    required String firstName,
    required String lastName,
    required String email,
    required DateTime dateOfBirth,
  }) async {
    final token = state.user?.token;
    if (token == null) return;
    state = AuthState(isLoading: true, user: state.user);
    try {
      final updated = await _authRepository.updateProfile(
        token: token,
        firstName: firstName,
        lastName: lastName,
        email: email,
        dateOfBirth: dateOfBirth,
      );
      await SecureTokenStorage.saveSession(
        token: updated.token,
        refreshToken: updated.refreshToken,
        userJson: jsonEncode(updated.toJson()),
      );
      state = AuthState(user: updated);
    } catch (e) {
      state = AuthState(
        user: state.user,
        error: classifyAuthError(e, registering: false),
      );
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final token = state.user?.token;
    if (token == null) return;
    state = AuthState(isLoading: true, user: state.user);
    try {
      // The API ends every session on a password change and answers with a new
      // pair for this one; without storing it, this device would be signed out the
      // next time its access token ran out.
      final updated = await _authRepository.changePassword(
        token: token,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      await SecureTokenStorage.saveSession(
        token: updated.token,
        refreshToken: updated.refreshToken,
        userJson: jsonEncode(updated.toJson()),
      );
      state = AuthState(user: updated);
    } catch (e) {
      state = AuthState(
        user: state.user,
        error: classifyAuthError(e, registering: false),
      );
    }
  }

  /// Records the consent the health-consent gate collected. False when it could
  /// not be saved, so the gate stays up and says so.
  Future<bool> recordHealthConsent() async {
    final token = state.user?.token;
    if (token == null) return false;
    try {
      await _authRepository.recordHealthConsent(token: token);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Mails a new address-confirmation link (issue #200).
  Future<EmailConfirmationResend> resendEmailConfirmation() async {
    final token = state.user?.token;
    if (token == null) return EmailConfirmationResend.notSent;
    try {
      final status = await _authRepository.resendEmailConfirmation(
        token: token,
      );
      return classifyEmailConfirmationResend(statusCode: status);
    } catch (e) {
      return classifyEmailConfirmationResend(error: e);
    }
  }

  Future<bool> forgotPassword(String email) async {
    try {
      await _authRepository.forgotPassword(email);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Starts an email change: null once the API has mailed the new address its
  /// link, or why it didn't. Nothing changes on this device until that link is
  /// used, and using it signs every device out.
  Future<EmailChangeFailure?> requestEmailChange({
    required String currentPassword,
    required String newEmail,
  }) async {
    final token = state.user?.token;
    if (token == null) return EmailChangeFailure.unknown;
    try {
      await _authRepository.requestEmailChange(
        token: token,
        currentPassword: currentPassword,
        newEmail: newEmail,
      );
      return null;
    } catch (e) {
      return classifyEmailChangeError(e);
    }
  }

  /// Returns null on success, or the failure case on error — the screen
  /// localizes it, same as [AuthState.error].
  Future<ResetPasswordFailure?> resetPassword(
    String token,
    String newPassword,
  ) async {
    try {
      await _authRepository.resetPassword(token, newPassword);
      return null;
    } catch (e) {
      // A 400 is the server rejecting the token itself: already used, expired,
      // or never valid. Anything else is a problem with the request, not the
      // link, and saying "your link expired" would send the user to ask for a
      // new one that fails the same way.
      final status = e is DioException ? e.response?.statusCode : null;
      return status == 400
          ? ResetPasswordFailure.linkNoLongerValid
          : ResetPasswordFailure.unknown;
    }
  }

  Future<void> logout() async {
    // Awaited, and awaited *first*. The request needs the Authorization header
    // that SecureTokenStorage.clear() is about to remove, and a token left
    // registered would keep delivering this user's messages to this phone after
    // somebody else signs in on it.
    if (sl.isRegistered<PushService>()) {
      await sl<PushService>().unregisterForCurrentUser();
    }

    final refreshToken = await SecureTokenStorage.getRefreshToken();
    if (refreshToken != null && refreshToken.isNotEmpty) {
      unawaited(_authRepository.logout(refreshToken));
    }
    await SecureTokenStorage.clear();
    state = const AuthState();
  }
}

/// Holds the active API server URL. Seeded at startup from SharedPreferences
/// (see main.dart). Update this provider to instantly switch the URL at runtime.
final serverUrlProvider = StateProvider<String>((ref) => serverUrlDefault);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final url = ref.watch(serverUrlProvider);
  return AuthRepository(ApiClient(baseUrl: url));
});

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return AuthNotifier(repository);
});
