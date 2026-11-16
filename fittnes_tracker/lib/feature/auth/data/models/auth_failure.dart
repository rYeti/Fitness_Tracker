import 'package:dio/dio.dart';

import 'package:ForgeForm/core/network/api_error.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Why an authentication call failed.
///
/// The notifier reports the *case*, not the sentence: a [StateNotifier] has no
/// [BuildContext] and so no locale, and the API sends its `message` in English
/// only — it has no localization and never receives an `Accept-Language`. So
/// the server names which refusal happened via a machine-readable `error` code
/// and the screen turns that into text at build time, where the locale is
/// known. Mirrors `ConsoleError` in the trainer console.
enum AuthFailure {
  invalidCredentials,
  registrationFailed,
  unknownAccountType,
  healthConsentRequired,
  tooYoung,
  network,
  unknown,
}

extension AuthFailureMessage on AuthFailure {
  String localizedMessage(AppLocalizations l10n) => switch (this) {
    AuthFailure.invalidCredentials => l10n.authFailureInvalidCredentials,
    AuthFailure.registrationFailed => l10n.authFailureRegistrationFailed,
    AuthFailure.unknownAccountType => l10n.authFailureUnknownAccountType,
    AuthFailure.healthConsentRequired => l10n.authFailureHealthConsentRequired,
    AuthFailure.tooYoung => l10n.minimumAgeRequired,
    AuthFailure.network => l10n.authFailureNetwork,
    AuthFailure.unknown => l10n.authFailureUnknown,
  };
}

/// Classifies a thrown error into the case the UI should explain.
///
/// Reads the response body's `error` code where the API sends one, and falls
/// back to the status. This replaced substring-matching `'400'` and `'401'`
/// against `e.toString()`, whose final fallback returned the raw exception —
/// so a Dio stack trace could end up in a snackbar.
AuthFailure classifyAuthError(Object error, {required bool registering}) {
  if (error is! DioException) return AuthFailure.unknown;

  if (error.type == DioExceptionType.connectionError ||
      error.type == DioExceptionType.connectionTimeout ||
      error.type == DioExceptionType.sendTimeout ||
      error.type == DioExceptionType.receiveTimeout) {
    return AuthFailure.network;
  }

  final code = apiErrorCode(error);
  if (code == 'unknown_account_type') return AuthFailure.unknownAccountType;
  if (code == 'health_consent_required') {
    return AuthFailure.healthConsentRequired;
  }
  if (code == 'too_young') return AuthFailure.tooYoung;

  return switch (error.response?.statusCode) {
    401 => AuthFailure.invalidCredentials,
    // Register answers 400 for a taken username or email; login answers 401
    // for bad credentials, so a 400 there is something else entirely.
    400 when registering => AuthFailure.registrationFailed,
    null => AuthFailure.network,
    _ => AuthFailure.unknown,
  };
}

/// Why a password reset couldn't be completed. Separate from [AuthFailure]
/// because the reset screen has its own two outcomes and no session to speak of.
enum ResetPasswordFailure { linkNoLongerValid, unknown }

extension ResetPasswordFailureMessage on ResetPasswordFailure {
  String localizedMessage(AppLocalizations l10n) => switch (this) {
    ResetPasswordFailure.linkNoLongerValid =>
      l10n.resetFailureLinkNoLongerValid,
    ResetPasswordFailure.unknown => l10n.authFailureUnknown,
  };
}

/// Why an email change couldn't be started. The address is a credential, so the
/// API wants the password and mails the new address a link before anything
/// changes (docs/security-medium-findings.md, FF-SEC-005).
enum EmailChangeFailure { wrongPassword, emailTaken, notSent, network, unknown }

extension EmailChangeFailureMessage on EmailChangeFailure {
  String localizedMessage(AppLocalizations l10n) => switch (this) {
    EmailChangeFailure.wrongPassword => l10n.emailChangeWrongPassword,
    EmailChangeFailure.emailTaken => l10n.emailChangeTaken,
    EmailChangeFailure.notSent => l10n.emailChangeNotSent,
    EmailChangeFailure.network => l10n.authFailureNetwork,
    EmailChangeFailure.unknown => l10n.authFailureUnknown,
  };
}

/// What `POST api/auth/email-confirmation` did (issue #200).
enum EmailConfirmationResend { sent, alreadyConfirmed, tooMany, notSent, network }

extension EmailConfirmationResendMessage on EmailConfirmationResend {
  /// The snackbar for this outcome; null when there is nothing to say (the
  /// address turned out to be confirmed, and the banner just goes).
  String? localizedMessage(AppLocalizations l10n) => switch (this) {
    EmailConfirmationResend.sent => l10n.emailConfirmationSent,
    EmailConfirmationResend.alreadyConfirmed => null,
    EmailConfirmationResend.tooMany => l10n.emailConfirmationTooMany,
    EmailConfirmationResend.notSent => l10n.emailChangeNotSent,
    EmailConfirmationResend.network => l10n.authFailureNetwork,
  };
}

/// Reads a resend's answer: 202 sent, 204 already confirmed, 429 the day's
/// links are used, anything else not sent.
EmailConfirmationResend classifyEmailConfirmationResend({
  int? statusCode,
  Object? error,
}) {
  if (error is DioException && error.response == null) {
    return EmailConfirmationResend.network;
  }
  final status = statusCode ??
      (error is DioException ? error.response?.statusCode : null);
  return switch (status) {
    202 => EmailConfirmationResend.sent,
    204 => EmailConfirmationResend.alreadyConfirmed,
    429 => EmailConfirmationResend.tooMany,
    _ => EmailConfirmationResend.notSent,
  };
}

/// Reads the `error` code `POST api/auth/email-change` answers with.
EmailChangeFailure classifyEmailChangeError(Object error) {
  if (error is DioException && error.response == null) {
    return EmailChangeFailure.network;
  }
  return switch (apiErrorCode(error)) {
    'wrong_password' => EmailChangeFailure.wrongPassword,
    'email_taken' => EmailChangeFailure.emailTaken,
    'email_not_sent' => EmailChangeFailure.notSent,
    _ => EmailChangeFailure.unknown,
  };
}
