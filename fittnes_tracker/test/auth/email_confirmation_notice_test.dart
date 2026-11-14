import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/auth/data/models/auth_failure.dart';
import 'package:ForgeForm/feature/auth/presentation/widgets/email_confirmation_notice.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Issue #200: while the server says the address is unconfirmed, the app asks,
/// offers a resend, and refuses nothing. docs/email-confirmation-and-app-links.md §1.
void main() {
  Future<void> pump(
    WidgetTester tester,
    AccessProvider access, {
    Future<EmailConfirmationResend> Function()? resend,
    Future<void> Function()? recheck,
    Locale locale = const Locale('en'),
    double width = 360,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AccessProvider>.value(
        value: access,
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  EmailConfirmationNotice(
                    resend:
                        resend ?? () async => EmailConfirmationResend.sent,
                    recheck: recheck ?? () async {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows and hides from the status answer', (tester) async {
    final access = AccessProvider.withState();
    await pump(tester, access);
    expect(find.text('Resend'), findsNothing);

    access.applyStatusPayload({'emailUnconfirmed': true});
    await tester.pump();
    expect(
      find.text('Confirm your email address with the link we sent you.'),
      findsOneWidget,
    );

    access.applyStatusPayload({'emailUnconfirmed': false});
    await tester.pump();
    expect(find.text('Resend'), findsNothing);
  });

  testWidgets('coming back to the app re-reads the status while unconfirmed', (
    tester,
  ) async {
    // Confirmed in the browser: the banner goes when the user switches back,
    // not at the next start.
    final access = AccessProvider.withState();
    access.applyStatusPayload({'emailUnconfirmed': true});
    var rechecks = 0;
    await pump(
      tester,
      access,
      recheck: () async {
        rechecks++;
        access.applyStatusPayload({'emailUnconfirmed': false});
      },
    );
    expect(find.text('Resend'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(rechecks, 1);
    expect(find.text('Resend'), findsNothing);

    // Confirmed now: further returns cost no request.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(rechecks, 1);
  });

  testWidgets('an older API that never sends the field shows nothing', (
    tester,
  ) async {
    final access = AccessProvider.withState();
    access.applyStatusPayload({'isTrainer': false});
    await pump(tester, access);
    expect(find.text('Resend'), findsNothing);
  });

  testWidgets('Resend sends once, however often it is tapped, and says so', (
    tester,
  ) async {
    final access = AccessProvider.withState(emailUnconfirmed: true);
    final answer = Completer<EmailConfirmationResend>();
    var calls = 0;
    await pump(
      tester,
      access,
      resend: () {
        calls++;
        return answer.future;
      },
    );

    await tester.tap(find.text('Resend'));
    await tester.tap(find.text('Resend'));
    answer.complete(EmailConfirmationResend.sent);
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(find.text('Link sent. Check your inbox.'), findsOneWidget);
    expect(find.text('Resend'), findsOneWidget); // still unconfirmed
  });

  testWidgets('an address that turned out confirmed takes the banner away', (
    tester,
  ) async {
    final access = AccessProvider.withState(emailUnconfirmed: true);
    await pump(
      tester,
      access,
      resend: () async => EmailConfirmationResend.alreadyConfirmed,
    );

    await tester.tap(find.text('Resend'));
    await tester.pumpAndSettle();

    expect(access.emailUnconfirmed, isFalse);
    expect(find.text('Resend'), findsNothing);
  });

  testWidgets('the day\'s budget is worded, not swallowed', (tester) async {
    final access = AccessProvider.withState(emailUnconfirmed: true);
    await pump(
      tester,
      access,
      resend: () async => EmailConfirmationResend.tooMany,
    );

    await tester.tap(find.text('Resend'));
    await tester.pumpAndSettle();

    expect(
      find.text('You\'ve asked for several links today. Try again tomorrow.'),
      findsOneWidget,
    );
  });

  testWidgets('it can be dismissed for this visit', (tester) async {
    final access = AccessProvider.withState(emailUnconfirmed: true);
    await pump(tester, access);

    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();

    expect(find.text('Resend'), findsNothing);
  });

  for (final locale in const [Locale('en'), Locale('de')]) {
    testWidgets('fits a 360 px phone in ${locale.languageCode}', (
      tester,
    ) async {
      final access = AccessProvider.withState(emailUnconfirmed: true);
      await pump(tester, access, locale: locale);

      expect(tester.takeException(), isNull); // no overflow
      final l10n = await AppLocalizations.delegate.load(locale);
      final action = find.text(l10n.emailConfirmationResend);
      expect(action, findsOneWidget);
      // The action label stays on one line (docs/text-wrap-check.md).
      final style = DefaultTextStyle.of(tester.element(action)).style;
      final lineHeight = (style.fontSize ?? 14) * (style.height ?? 1.5);
      expect(tester.getSize(action).height, lessThan(lineHeight * 1.6));
      expect(tester.getSize(find.byType(TextButton)).height, greaterThanOrEqualTo(44));
    });
  }

  group('classifyEmailConfirmationResend', () {
    DioException answered(int status) => DioException(
      requestOptions: RequestOptions(path: 'api/auth/email-confirmation'),
      response: Response(
        requestOptions: RequestOptions(path: 'api/auth/email-confirmation'),
        statusCode: status,
      ),
    );

    test('reads the API\'s answers', () {
      expect(
        classifyEmailConfirmationResend(statusCode: 202),
        EmailConfirmationResend.sent,
      );
      expect(
        classifyEmailConfirmationResend(statusCode: 204),
        EmailConfirmationResend.alreadyConfirmed,
      );
      expect(
        classifyEmailConfirmationResend(error: answered(429)),
        EmailConfirmationResend.tooMany,
      );
      expect(
        classifyEmailConfirmationResend(error: answered(503)),
        EmailConfirmationResend.notSent,
      );
      expect(
        classifyEmailConfirmationResend(
          error: DioException(requestOptions: RequestOptions(path: '')),
        ),
        EmailConfirmationResend.network,
      );
    });
  });
}
