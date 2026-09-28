import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/auth/data/Models/auth_failure.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_licence.dart';
import 'package:ForgeForm/l10n/app_localizations_de.dart';
import 'package:ForgeForm/l10n/app_localizations_en.dart';

/// Every refusal a user reads comes from the .arb files, not from the API.
///
/// The API has no localization and never receives an Accept-Language header, so
/// its `message` is English-only. It names the case with a machine-readable
/// `error` code and the client supplies the wording. These tests pin that,
/// because the code previously preferred the server's sentence — which made
/// every translated string unreachable and handed German users English.
void main() {
  final en = AppLocalizationsEn();
  final de = AppLocalizationsDe();

  DioException refusal(int status, Map<String, dynamic> body) => DioException(
    requestOptions: RequestOptions(path: '/'),
    response: Response(
      requestOptions: RequestOptions(path: '/'),
      statusCode: status,
      data: body,
    ),
    type: DioExceptionType.badResponse,
  );

  group('retryAfterOf', () {
    DioException limited({Map<String, dynamic>? headers, Object? body, int status = 429}) =>
        DioException(
          requestOptions: RequestOptions(path: '/'),
          response: Response(
            requestOptions: RequestOptions(path: '/'),
            statusCode: status,
            data: body,
            headers: Headers.fromMap({
              for (final e in (headers ?? {}).entries) e.key: [e.value as String],
            }),
          ),
          type: DioExceptionType.badResponse,
        );

    test('reads the Retry-After header', () {
      expect(
        retryAfterOf(limited(headers: {'retry-after': '90'})),
        const Duration(seconds: 90),
      );
    });

    test('falls back to retryAfterSeconds in the body', () {
      expect(
        retryAfterOf(limited(body: {'error': 'rate_limited', 'retryAfterSeconds': 30})),
        const Duration(seconds: 30),
      );
    });

    test('prefers the header when both are there', () {
      expect(
        retryAfterOf(limited(
          headers: {'retry-after': '10'},
          body: {'retryAfterSeconds': 99},
        )),
        const Duration(seconds: 10),
      );
    });

    test('is null when the server said nothing usable, or it was not a 429', () {
      expect(retryAfterOf(limited()), isNull);
      expect(retryAfterOf(limited(headers: {'retry-after': 'Wed, 21 Oct 2026 07:28:00 GMT'})), isNull);
      expect(retryAfterOf(limited(headers: {'retry-after': '0'})), isNull);
      // A header on some other status is not a rate limit.
      expect(retryAfterOf(limited(status: 503, headers: {'retry-after': '30'})), isNull);
      expect(retryAfterOf(Exception('not dio')), isNull);
    });

    test('rounds up to whole minutes and never says 0', () {
      expect(retryAfterMinutes(const Duration(seconds: 1)), 1);
      expect(retryAfterMinutes(const Duration(seconds: 60)), 1);
      expect(retryAfterMinutes(const Duration(seconds: 61)), 2);
      expect(retryAfterMinutes(const Duration(minutes: 15)), 15);
    });

    test('the message names the wait when it is known, in both languages', () {
      const wait = Duration(minutes: 5);
      expect(
        AuthFailure.rateLimited.localizedMessage(en, retryAfter: wait),
        en.authFailureRateLimitedWait(5),
      );
      expect(
        AuthFailure.rateLimited.localizedMessage(en, retryAfter: wait),
        contains('5 minutes'),
      );
      expect(
        AuthFailure.rateLimited.localizedMessage(de, retryAfter: wait),
        contains('5 Minuten'),
      );
      expect(
        AuthFailure.rateLimited.localizedMessage(en, retryAfter: const Duration(seconds: 20)),
        contains('1 minute'),
      );
    });

    test('the message says "a moment" when the wait is not known', () {
      expect(AuthFailure.rateLimited.localizedMessage(en), en.authFailureRateLimited);
      expect(AuthFailure.rateLimited.localizedMessage(de), de.authFailureRateLimited);
    });
  });

  group('InviteException', () {
    test('ignores the server sentence in favour of the localized one', () {
      // The regression. A server message is always sent, so preferring it meant
      // the localized string never rendered.
      const failure = InviteException(
        InviteFailure.invalidCode,
        'Some English sentence from the API.',
      );

      expect(failure.message(en), en.inviteFailureInvalidCode);
      expect(failure.message(de), de.inviteFailureInvalidCode);
      expect(failure.message(de), isNot(contains('English')));
    });

    test('keeps the server sentence for diagnostics only', () {
      const failure = InviteException(InviteFailure.network, 'boom from API');
      expect(failure.toString(), 'boom from API');
    });

    test('describes a full plan with the numbers, in the reader language', () {
      // The one case the server was genuinely more specific about. The
      // specificity is data, not wording, so it survives translation.
      const failure = InviteException(
        InviteFailure.seatLimitReached,
        'Your plan covers 10 clients and all of them are in use.',
        10,
        10,
      );

      expect(failure.message(en), contains('10'));
      expect(failure.message(de), contains('10'));
      expect(failure.message(de), de.inviteFailureSeatLimitReachedDetailed(10, 10));
    });

    test('falls back to the plain wording when no numbers were sent', () {
      const failure = InviteException(InviteFailure.seatLimitReached);
      expect(failure.message(en), en.inviteFailureSeatLimitReached);
    });

    test('every failure has wording in both languages', () {
      for (final f in InviteFailure.values) {
        expect(f.localizedMessage(en), isNotEmpty, reason: '$f in en');
        expect(f.localizedMessage(de), isNotEmpty, reason: '$f in de');
      }
    });
  });

  group('classifyAuthError', () {
    test('names an unknown account type from its error code', () {
      final failure = classifyAuthError(
        refusal(400, {'error': 'unknown_account_type', 'message': 'Choose one of: Trainee, Trainer.'}),
        registering: true,
      );
      expect(failure, AuthFailure.unknownAccountType);
      expect(failure.localizedMessage(de), de.authFailureUnknownAccountType);
    });

    test('reads 401 as bad credentials even with a bare string body', () {
      // The login endpoint answers with a plain string, not a JSON error object.
      final e = DioException(
        requestOptions: RequestOptions(path: '/'),
        response: Response(
          requestOptions: RequestOptions(path: '/'),
          statusCode: 401,
          data: 'Invalid username or password.',
        ),
        type: DioExceptionType.badResponse,
      );
      expect(
        classifyAuthError(e, registering: false),
        AuthFailure.invalidCredentials,
      );
    });

    test('reads 400 while registering as a taken username or email', () {
      final e = DioException(
        requestOptions: RequestOptions(path: '/'),
        response: Response(
          requestOptions: RequestOptions(path: '/'),
          statusCode: 400,
          data: 'Registration failed. Please check the provided information.',
        ),
        type: DioExceptionType.badResponse,
      );
      expect(
        classifyAuthError(e, registering: true),
        AuthFailure.registrationFailed,
      );
    });

    test('does not read a 400 outside registration as a taken username', () {
      final e = refusal(400, {'error': 'something_else'});
      expect(classifyAuthError(e, registering: false), AuthFailure.unknown);
    });

    test('separates a connection failure from a rejection', () {
      final e = DioException(
        requestOptions: RequestOptions(path: '/'),
        type: DioExceptionType.connectionError,
      );
      expect(classifyAuthError(e, registering: false), AuthFailure.network);
    });

    test('reads 429 as rate limited, on login and on register alike', () {
      // It fell through to `unknown` — "Something went wrong" — for a user who
      // was in fact being told to wait.
      final e = refusal(429, {'error': 'rate_limited', 'retryAfterSeconds': 42});
      expect(classifyAuthError(e, registering: false), AuthFailure.rateLimited);
      expect(classifyAuthError(e, registering: true), AuthFailure.rateLimited);
    });

    test('reads 429 even with a bare or empty body, as a proxy might send', () {
      final bare = DioException(
        requestOptions: RequestOptions(path: '/'),
        response: Response(
          requestOptions: RequestOptions(path: '/'),
          statusCode: 429,
          data: 'Too Many Requests',
        ),
        type: DioExceptionType.badResponse,
      );
      expect(classifyAuthError(bare, registering: false), AuthFailure.rateLimited);
    });

    test('never leaks a raw exception string', () {
      // The old _friendlyError returned e.toString() as its fallback, so a Dio
      // stack trace could land in a snackbar.
      final failure = classifyAuthError(Exception('PII in here'), registering: false);
      expect(failure, AuthFailure.unknown);
      expect(failure.localizedMessage(en), en.authFailureUnknown);
      expect(failure.localizedMessage(en), isNot(contains('PII')));
    });

    test('every failure has wording in both languages', () {
      for (final f in AuthFailure.values) {
        expect(f.localizedMessage(en), isNotEmpty, reason: '$f in en');
        expect(f.localizedMessage(de), isNotEmpty, reason: '$f in de');
      }
      for (final f in ResetPasswordFailure.values) {
        expect(f.localizedMessage(en), isNotEmpty, reason: '$f in en');
        expect(f.localizedMessage(de), isNotEmpty, reason: '$f in de');
      }
    });
  });
}
