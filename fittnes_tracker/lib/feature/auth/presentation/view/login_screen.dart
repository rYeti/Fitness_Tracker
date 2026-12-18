import 'dart:async';

import 'package:ForgeForm/core/widgets/legal_links.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';
import 'package:ForgeForm/core/widgets/form_pane.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/services/push_service.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/feature/auth/presentation/sign_out.dart';
import 'package:ForgeForm/feature/auth/data/models/auth_failure.dart';
import 'package:ForgeForm/feature/auth/presentation/providers/auth_provider.dart';
import 'package:ForgeForm/feature/onboarding/onboarding_screen.dart'
    show onboardingFieldDecoration;
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:ForgeForm/core/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) return;
    ref.read(authProvider.notifier).login(username, password);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authProvider);

    ref.listen<AuthState>(authProvider, (_, next) async {
      if (next.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(next.error!.localizedMessage(l10n))),
        );
      }
      if (next.isAuthenticated) {
        final serverUrl = ref.read(serverUrlProvider);
        final newUserId = next.user!.username;
        final db = context.read<AppDatabase>();

        // Backstop only. Signing out clears the database on the way out
        // (confirmAndSignOut), which is what keeps one account's rows from
        // sitting on disk under the next account's token. This still has to be
        // here for the paths that never reach it — a refresh token expiring
        // mid-session, or the app dying part-way through a sign-out.
        final prefs = await SharedPreferences.getInstance();
        final lastUserId = prefs.getString('last_logged_in_user');
        if (lastUserId != null && lastUserId != newUserId) {
          await db.clearAllUserData();
          await clearPerAccountPrefs();
          if (!context.mounted) return;
          await context.read<UserGoalsProvider>().reload();
        }
        await prefs.setString('last_logged_in_user', newUserId);

        // This device now belongs to this user. Not awaited: a slow or failed
        // registration must not hold up landing on the app.
        unawaited(sl<PushService>().registerForCurrentUser());

        if (!context.mounted) return;
        // Whoever signed in last had a different trainer, or none; the list is
        // cheap to read again and is never the next account's to inherit.
        // After push registration, so a screen that went away costs nothing.
        unawaited(context.read<ClientDemoProvider?>()?.clear());
        context.read<AccessProvider>().initialize(
          userId: next.user!.id,
          serverBaseUrl: serverUrl,
          bearerToken: next.user!.token,
        );
        // `/`, which is PostAuthHome once signed in: on web a trainer belongs
        // in the console, and that decision lives in one place. Back to `/`, so nothing
        // signed-out stays under it (Back from setup once landed on login).
        AppRouter.showRoot();
      }
    });

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: FormPane(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 64),

                // Brand header
                Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.asset(
                        'assets/icon/app_icon.png',
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 16),
                    // A brand word can't be reworded or broken, so at 200 %
                    // text, where it is wider than the form, it scales down
                    // just enough to fit rather than read "ForgeFor / m".
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'ForgeForm',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.loginToYourAccount,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 48),

                // Username
                TextField(
                  controller: _usernameController,
                  decoration: onboardingFieldDecoration(context, l10n.username),
                  textInputAction: TextInputAction.next,
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 16),

                // Password
                TextField(
                  controller: _passwordController,
                  decoration: onboardingFieldDecoration(
                    context,
                    l10n.password,
                  ).copyWith(
                    suffixIcon: IconButton(
                      // Tracks the state rather than naming the control: a
                      // toggle that always announces "Show password" says the
                      // opposite of what it does half the time.
                      tooltip: _obscurePassword
                          ? l10n.showPassword
                          : l10n.hidePassword,
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onPressed:
                          () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                    ),
                  ),
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                ),

                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed:
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ForgotPasswordScreen(),
                          ),
                        ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    child: Text(
                      l10n.forgotPassword,
                      style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Login button
                FilledButton(
                  onPressed: authState.isLoading ? null : _submit,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child:
                      authState.isLoading
                          ? SizedBox(
                            height: 20,
                            width: 20,
                            // The colour the button gives its own content (white on the
                            // fill, or the disabled grey while loading), not the scheme's
                            // onPrimary, which is black in the dark theme.
                            child: Builder(
                              builder:
                                  (context) => CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: IconTheme.of(context).color,
                                  ),
                            ),
                          )
                          : Text(
                            l10n.login,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                ),

                const SizedBox(height: 24),

                // Register link
                // A Wrap, not a Row: at 200 % text the question and the
                // button don't fit one line.
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      l10n.noAccountQuestion,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed:
                          () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const RegisterScreen(),
                            ),
                          ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      child: Text(
                        l10n.register,
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),
                const LegalLinksRow(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
