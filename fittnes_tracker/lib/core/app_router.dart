import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:ForgeForm/feature/auth/data/reset_link.dart';
import 'package:ForgeForm/feature/auth/presentation/view/login_screen.dart';
import 'package:ForgeForm/main.dart' show PostAuthHome;
import 'package:ForgeForm/feature/dashboard/view/dashboard_screen.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/view/food_add_screen.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/view/meal_templates_screen.dart';
import 'package:ForgeForm/feature/onboarding/welcome_screen.dart';
import 'package:ForgeForm/feature/settings/settings_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/trainer_console_shell.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/trainer_console_gate.dart';
import 'package:ForgeForm/feature/body_measurements/presentation/view/body_measurements_screen.dart';
import 'package:ForgeForm/feature/progress_photos/presentation/view/progress_photos_screen.dart';
import 'package:ForgeForm/feature/weight_tracking/presentation/view/weight_goal_screen.dart';
import 'package:ForgeForm/feature/weight_tracking/presentation/view/weight_tracking_screen.dart';

/// The app's routes.
///
/// Why this exists: the Trainer Console ships as a web app — `CLAUDE.md` calls
/// the browser "the trainer's workstation" — but navigation was an in-memory
/// enum over a `LazyIndexedStack`. Switching Dashboard → Messages → Nutrition
/// never changed the address bar, **browser back left the app** rather than
/// going back a section, and no section was bookmarkable or refresh-safe. That
/// is the gap between a Flutter app that compiles for web and a web app.
///
/// What this deliberately does *not* change: the landing decision. `/` still
/// resolves to [PostAuthHome], which stays the single place deciding where an
/// authenticated user goes, still wrapped in `ProfileSetupGate` and
/// `TrainerConsoleGate`. `CLAUDE.md` records that this exact path already
/// produced one bug — "that bug dropped web trainers into the trainee app" —
/// and it did so precisely because the decision got duplicated. Routing is
/// layered *around* the gates, not through them.
///
/// The gates also stay UX guards rather than security boundaries: every
/// console endpoint independently re-checks the caller against an Active
/// relationship, and a deep link to `/console/...` hits the same gate as any
/// other entry.
class AppRouter {
  /// Replaces the old `navigatorKey`: auth-expiry redirects and OS deep links
  /// both need to drive navigation from outside the widget tree.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static int _rootBuilds = 0;

  /// After signing in or out: `/` built again for the new state, with every
  /// route that was over it gone.
  ///
  /// Both used to push the next screen with `pushReplacement` or
  /// `pushAndRemoveUntil`, which the router never hears of. Signing in left
  /// the welcome screen under the app, so every tab root showed a back arrow
  /// into it; signing out removed the router's own `/` page, which the next
  /// `context.push` built again: a second app under the first.
  ///
  /// [signIn]: on a phone, the sign-in screen goes over the welcome screen, as
  /// signing out has always shown it (on the web `/` is the sign-in screen).
  static void showRoot({bool signIn = false}) {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;
    navigator.popUntil((route) => route.isFirst);
    // A new `extra`: going to `/` from `/` is otherwise "no change", and its
    // builder has to run again to see who is signed in.
    GoRouter.of(navigator.context).go('/', extra: ++_rootBuilds);
    if (signIn && !kIsWeb) {
      navigator.push(MaterialPageRoute(builder: (_) => const LoginScreen()));
    }
  }

  /// [isSignedIn] is a callback, not a boolean.
  ///
  /// A captured `hasToken` is the state at app start, and the router outlives
  /// that: after a successful login it still read false, so the redirect below
  /// bounced every console navigation back to `/` and the address bar never
  /// moved. Auth is live state and the redirect has to ask for it each time.
  static GoRouter build({required bool Function() isSignedIn}) {
    return GoRouter(
      navigatorKey: navigatorKey,
      initialLocation: '/',

      // The signed-out check lives here and nowhere else.
      //
      // It was originally on the '/' builder only, which meant a signed-out
      // visitor deep-linking to /console/nutrition got PostAuthHome anyway:
      // ProfileSetupGate then waited forever for a user id that never
      // arrived, and the page sat on a spinner. That is the same mistake
      // CLAUDE.md records — the landing decision duplicated, and one copy
      // wrong — reproduced in a new place. A redirect is the one construct
      // that cannot be duplicated per route.
      redirect: (context, state) {
        // The reset link (`/reset#token=…`) is read before the router exists
        // (`_MyAppState`), and Flutter also hands an App Link's path to the
        // router; it has no screen of its own. Going to `/` also takes the
        // token out of a browser's address bar.
        if (state.uri.path == kResetLinkPath) return '/';
        if (isSignedIn()) return null;
        return state.uri.path == '/' ? null : '/';
      },

      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) {
            // Anything reaching a non-'/' route is authenticated: the
            // redirect above guarantees it.
            if (isSignedIn()) return const PostAuthHome();
            // Signed out, the welcome screen *is* the home — it carries both
            // Sign in and Create account. Web goes straight to login: that
            // surface is the Trainer Console, and a consumer pitch for calorie
            // tracking has no place in front of it.
            return kIsWeb ? const LoginScreen() : const WelcomeScreen();
          },
        ),

        /// The five console sections, as real paths.
        ///
        /// They resolve through [PostAuthHome] rather than mounting the
        /// console directly, so a deep link runs the same profile-setup and
        /// trainer checks a cold start does. A non-trainer landing on
        /// `/console/nutrition` gets the trainee app, exactly as they would
        /// at `/`.
        GoRoute(
          path: '/console/:section',
          builder: (context, state) => PostAuthHome(
            initialConsoleRoute: _sectionFrom(state.pathParameters['section']),
            initialClientId: state.uri.queryParameters['client'],
          ),
        ),

        GoRoute(path: '/dashboard', builder: (_, __) => const DashboardScreen()),
        GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
        GoRoute(
          path: '/weight-tracking',
          builder: (_, __) => const WeightTrackingScreen(),
        ),
        GoRoute(
          path: '/body-measurements',
          builder: (_, __) => const BodyMeasurementsScreen(),
        ),
        GoRoute(
          path: '/progress-photos',
          builder: (_, __) => const ProgressPhotosScreen(),
        ),
        GoRoute(
          path: '/weight-goals',
          builder: (_, __) => const WeightGoalScreen(),
        ),
        GoRoute(
          path: '/meal-templates',
          builder: (_, __) => const MealTemplatesScreen(),
        ),
        GoRoute(
          path: '/add-food',
          builder: (context, state) {
            final args = state.extra as Map<String, dynamic>?;
            return FoodAddScreen(category: args?['category'] as String? ?? '');
          },
        ),

        // Reached from Settings on non-web platforms. The gate re-checks the
        // role itself, so a deep link cannot bypass the entry point. No
        // onExitConsole: this is a pushed route, so back already returns to
        // the trainee app.
        GoRoute(
          path: '/trainer-console',
          builder: (_, __) => const TrainerConsoleGate(),
        ),
      ],

      // An unknown path resolves to the landing decision rather than a 404.
      // The static host rewrites unknown paths to /index.html (CLAUDE.md,
      // "Web support"), so anything that reaches here is a stale bookmark,
      // and dropping such a visitor at the front door is the useful outcome.
      errorBuilder: (context, state) =>
          isSignedIn() ? const PostAuthHome() : const LoginScreen(),
    );
  }

  /// Path segment → section. Unknown segments fall back to the dashboard
  /// rather than throwing: the segment comes from a URL, which is user input.
  static TrainerConsoleRoute _sectionFrom(String? segment) {
    return switch (segment) {
      'messages' => TrainerConsoleRoute.messages,
      'builder' => TrainerConsoleRoute.builder,
      'programmes' => TrainerConsoleRoute.programmes,
      'nutrition' => TrainerConsoleRoute.nutrition,
      'session-review' => TrainerConsoleRoute.sessionReview,
      'check-ins' => TrainerConsoleRoute.checkIns,
      _ => TrainerConsoleRoute.dashboard,
    };
  }

  /// Section → path segment. The inverse of [_sectionFrom]; kept beside it so
  /// the two cannot drift.
  static String segmentFor(TrainerConsoleRoute route) {
    return switch (route) {
      TrainerConsoleRoute.dashboard => 'dashboard',
      TrainerConsoleRoute.messages => 'messages',
      TrainerConsoleRoute.builder => 'builder',
      TrainerConsoleRoute.programmes => 'programmes',
      TrainerConsoleRoute.nutrition => 'nutrition',
      TrainerConsoleRoute.sessionReview => 'session-review',
      TrainerConsoleRoute.checkIns => 'check-ins',
    };
  }
}
