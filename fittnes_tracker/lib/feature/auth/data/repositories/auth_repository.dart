import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/feature/auth/data/models/account_type.dart';
import 'package:ForgeForm/feature/auth/data/models/auth_response_model.dart';
import 'package:ForgeForm/feature/auth/data/consent_versions.dart';
import 'package:dio/dio.dart';

class AuthRepository {
  late final ApiClient _apiClient;

  AuthRepository(ApiClient apiClient) {
    _apiClient = apiClient;
  }

  String get baseUrl => _apiClient.baseUrl;

  Future<AuthResponseModel> login(String username, String password) async {
    final response = await _apiClient.post(
      'api/auth/login',
      data: {'username': username, 'password': password},
    );

    return AuthResponseModel.fromJson(response.data);
  }

  Future<AuthResponseModel> refresh(String refreshToken) async {
    final response = await _apiClient.post(
      'api/auth/refresh',
      data: {'refreshToken': refreshToken},
    );
    return AuthResponseModel.fromJson(response.data);
  }

  /// Best-effort — revokes the refresh token server-side. Swallows errors so
  /// a network failure never blocks the local logout flow.
  Future<void> logout(String refreshToken) async {
    try {
      await _apiClient.post(
        'api/auth/logout',
        data: {'refreshToken': refreshToken},
      );
    } catch (_) {}
  }

  Future<AuthResponseModel> updateProfile({
    required String token,
    required String firstName,
    required String lastName,
    required String email,
    required DateTime dateOfBirth,
  }) async {
    final response = await _apiClient.put(
      'api/auth/profile',
      data: {
        'firstName': firstName,
        'lastName': lastName,
        'email': email,
        'dateOfBirth': dateOfBirth.toIso8601String(),
      },
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return AuthResponseModel.fromJson(response.data);
  }

  /// Asks the API to mail [newEmail] a confirmation link. The address changes
  /// only once that link is used, which also signs out every session.
  Future<void> requestEmailChange({
    required String token,
    required String currentPassword,
    required String newEmail,
  }) async {
    await _apiClient.post(
      'api/auth/email-change',
      data: {'currentPassword': currentPassword, 'newEmail': newEmail},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
  }

  /// Changing the password signs out every session, this one included, so the answer
  /// is a fresh token pair that the caller must store.
  Future<AuthResponseModel> changePassword({
    required String token,
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await _apiClient.put(
      'api/auth/change-password',
      data: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return AuthResponseModel.fromJson(response.data);
  }

  /// Records explicit consent to the processing of health data, for an account made
  /// before registration asked for it.
  Future<void> recordHealthConsent({required String token}) async {
    await _apiClient.post(
      'api/auth/health-consent',
      data: {'version': healthConsentVersion},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
  }

  /// Asks the API to mail a new link that confirms this account's address.
  /// Returns the status: 202 sent, 204 already confirmed (429/503 throw).
  Future<int?> resendEmailConfirmation({required String token}) async {
    final response = await _apiClient.post(
      'api/auth/email-confirmation',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return response.statusCode;
  }

  Future<void> deleteAccount({required String token, required String password}) async {
    await _apiClient.delete(
      'api/auth/account',
      data: {'password': password},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
  }

  Future<void> forgotPassword(String email) async {
    await _apiClient.post(
      'api/auth/forgot-password',
      data: {'email': email},
    );
  }

  Future<void> resetPassword(String token, String newPassword) async {
    await _apiClient.post(
      'api/auth/reset-password',
      data: {'token': token, 'newPassword': newPassword},
    );
  }

  Future<AuthResponseModel> register(
    String username,
    String email,
    String password,
    String firstName,
    String lastName,
    DateTime dateOfBirth,
    AccountType accountType,
  ) async {
    final response = await _apiClient.post(
      'api/auth/register',
      data: {
        'username': username,
        'email': email,
        'password': password,
        'firstName': firstName,
        'lastName': lastName,
        'dateOfBirth': dateOfBirth.toIso8601String(),
        // Registering as a trainer is the only thing that provisions a trainer
        // licence, and so the only way to reach the Trainer Console.
        'accountType': accountType.wireName,
        // The register screen refuses to submit until the box is ticked; the API
        // refuses an account without this, whatever the screen did.
        'healthConsentVersion': healthConsentVersion,
      },
    );

    return AuthResponseModel.fromJson(response.data);
  }
}
