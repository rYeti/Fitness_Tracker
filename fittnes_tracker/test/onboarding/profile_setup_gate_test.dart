import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:ForgeForm/feature/onboarding/profile_setup_prefs.dart';
import 'package:ForgeForm/main.dart';

/// Profile setup is a personal-fitness questionnaire. Showing it to a trainer
/// is the bug this gate exists to prevent, so each branch is pinned here.
Future<void> _pump(
  WidgetTester tester, {
  required String? userId,
  required AccessProvider access,
  WidgetBuilder? onDone,
}) async {
  // ProfileSetupScreen reads the database and goals provider, and is
  // localised — the gate has to be able to actually build it.
  final db = AppDatabase();
  addTearDown(db.close);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AccessProvider>.value(value: access),
        Provider<AppDatabase>.value(value: db),
        ChangeNotifierProvider(create: (_) => UserGoalsProvider(db)),
      ],
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en')],
        home: ProfileSetupGate(
          userId: userId,
          onDone: onDone ?? (_) => const Scaffold(body: Text('destination')),
        ),
      ),
    ),
  );
}

/// A cold start as [AccessProvider.initialize] runs it: the role is known
/// from the cache at once, and confirmed by the server a moment later.
class _ColdStartAccess extends AccessProvider {
  _ColdStartAccess({required bool isTrainer})
    : super.withState(isTrainer: isTrainer, roleResolved: false);

  bool _resolved = false;

  @override
  bool get roleResolved => _resolved;

  /// What the end of [AccessProvider.initialize] does.
  void resolve() {
    _resolved = true;
    notifyListeners();
  }
}

/// Counts how often the gate's destination is mounted — the Trainer Console,
/// in the app, whose every mount opens a chat connection and reads the
/// roster, the KPIs, the licence and the conversations again.
class _Destination extends StatefulWidget {
  const _Destination(this.mounts);

  final List<int> mounts;

  @override
  State<_Destination> createState() => _DestinationState();
}

class _DestinationState extends State<_Destination> {
  @override
  void initState() {
    super.initState();
    widget.mounts.add(1);
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Text('destination'));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ProfileSetupPrefs', () {
    test('is per account, not per device', () async {
      await ProfileSetupPrefs.markComplete('alice');

      expect(await ProfileSetupPrefs.isComplete('alice'), isTrue);
      expect(await ProfileSetupPrefs.isComplete('bob'), isFalse);
    });

    test('honours the legacy device flag so existing users are not re-asked',
        () async {
      SharedPreferences.setMockInitialValues({'onboarding_complete': true});

      expect(await ProfileSetupPrefs.isComplete('alice'), isTrue);
    });

    test('adopts the legacy flag so the answer stops depending on it',
        () async {
      SharedPreferences.setMockInitialValues({'onboarding_complete': true});
      await ProfileSetupPrefs.isComplete('alice');

      // Legacy key gone; the per-account answer must survive.
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('onboarding_complete');
      expect(await ProfileSetupPrefs.isComplete('alice'), isTrue);
    });
  });

  group('ProfileSetupGate', () {
    testWidgets('a trainer is never shown the trainee questionnaire', (
      tester,
    ) async {
      await _pump(
        tester,
        userId: 'coach',
        access: AccessProvider.withState(isTrainer: true),
      );
      await tester.pumpAndSettle();

      expect(find.text('destination'), findsOneWidget);
    });

    testWidgets('waits rather than guessing while the role is unresolved', (
      tester,
    ) async {
      await _pump(
        tester,
        userId: 'coach',
        // The state a trainer is in on a first sign-in: no cached role yet.
        access: AccessProvider.withState(isTrainer: false, roleResolved: false),
      );
      await tester.pumpAndSettle();

      // Falls through to the app rather than showing setup on a guess.
      expect(find.text('destination'), findsOneWidget);
    });

    testWidgets('a new trainee is sent through setup', (tester) async {
      await _pump(
        tester,
        userId: 'alice',
        access: AccessProvider.withState(isTrainer: false),
      );
      await tester.pumpAndSettle();

      expect(find.text('destination'), findsNothing);
      expect(find.text('Set up later'), findsOneWidget);
    });

    testWidgets('a trainee who already finished goes straight through', (
      tester,
    ) async {
      await ProfileSetupPrefs.markComplete('alice');

      await _pump(
        tester,
        userId: 'alice',
        access: AccessProvider.withState(isTrainer: false),
      );
      await tester.pumpAndSettle();

      expect(find.text('destination'), findsOneWidget);
    });

    testWidgets('no signed-in user falls through', (tester) async {
      await _pump(
        tester,
        userId: null,
        access: AccessProvider.withState(isTrainer: false),
      );
      await tester.pumpAndSettle();

      expect(find.text('destination'), findsOneWidget);
    });

    // The console was mounted from the cached role, then torn down for a
    // spinner when the server confirmed it, and mounted again: a second chat
    // connection and a second round of every console read, on every start
    // (docs/mobile-data-usage.md §10).
    testWidgets(
      'a cached trainer\'s destination is mounted once, not again when the '
      'server confirms the role',
      (tester) async {
        final access = _ColdStartAccess(isTrainer: true);
        final mounts = <int>[];
        await _pump(
          tester,
          userId: 'coach',
          access: access,
          onDone: (_) => _Destination(mounts),
        );
        await tester.pumpAndSettle();
        expect(mounts, hasLength(1));

        access.resolve();
        await tester.pump();
        expect(find.text('destination'), findsOneWidget);
        await tester.pumpAndSettle();

        expect(mounts, hasLength(1));
        expect(find.text('destination'), findsOneWidget);
      },
    );

    testWidgets(
      'a returning trainee\'s app is not torn down while setup is checked',
      (tester) async {
        await ProfileSetupPrefs.markComplete('alice');
        final access = _ColdStartAccess(isTrainer: false);
        final mounts = <int>[];
        await _pump(
          tester,
          userId: 'alice',
          access: access,
          onDone: (_) => _Destination(mounts),
        );
        await tester.pumpAndSettle();

        access.resolve();
        await tester.pumpAndSettle();

        expect(mounts, hasLength(1));
        expect(find.text('destination'), findsOneWidget);
      },
    );

    // The one case the gate does replace what it showed: nobody had answered
    // the role, and the answer is a trainee who never finished setup.
    testWidgets(
      'a trainee confirmed only now, who never finished setup, is still '
      'sent through it',
      (tester) async {
        final access = _ColdStartAccess(isTrainer: false);
        await _pump(tester, userId: 'alice', access: access);
        await tester.pumpAndSettle();

        access.resolve();
        await tester.pumpAndSettle();

        expect(find.text('destination'), findsNothing);
        expect(find.text('Set up later'), findsOneWidget);
      },
    );

    testWidgets('"Set up later" records completion so it stops asking', (
      tester,
    ) async {
      await _pump(
        tester,
        userId: 'alice',
        access: AccessProvider.withState(isTrainer: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Set up later'));
      await tester.pumpAndSettle();

      expect(find.text('destination'), findsOneWidget);
      expect(await ProfileSetupPrefs.isComplete('alice'), isTrue);
    });
  });
}
