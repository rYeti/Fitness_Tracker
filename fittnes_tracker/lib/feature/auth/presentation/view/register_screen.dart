import 'dart:async';

import 'package:ForgeForm/core/widgets/legal_links.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';
import 'package:ForgeForm/core/widgets/consent_checkbox.dart';
import 'package:ForgeForm/core/widgets/form_pane.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/services/push_service.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/feature/auth/presentation/sign_out.dart';
import 'package:ForgeForm/feature/auth/data/models/account_type.dart';
import 'package:ForgeForm/feature/auth/data/models/auth_failure.dart';
import 'package:ForgeForm/feature/auth/data/models/minimum_age.dart';
import 'package:ForgeForm/feature/auth/presentation/providers/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ForgeForm/feature/onboarding/onboarding_screen.dart'
    show onboardingFieldDecoration;
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:ForgeForm/core/app_router.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  final String? initName;
  const RegisterScreen({super.key, this.initName});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  DateTime? _selectedDate;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  /// Chosen once, here. A trainer account is provisioned with a trainer licence
  /// at registration and an existing account can't be converted, so this is the
  /// only point at which the console is reachable at all.
  AccountType _accountType = AccountType.trainee;

  /// Explicit consent to processing health data (Art. 9(2)(a) GDPR). Never
  /// pre-ticked, and the API refuses an account without it.
  bool _healthConsent = false;
  bool _consentMissing = false;

  /// Whether leaving now would throw away something the user entered.
  bool get _hasInput =>
      _selectedDate != null ||
      _healthConsent ||
      [
        _usernameController,
        _emailController,
        _passwordController,
        _confirmPasswordController,
        _firstNameController,
        _lastNameController,
      ].any((c) => c.text.isNotEmpty);

  /// Back used to close the form at once, and everything typed went with it.
  Future<void> _confirmLeave(bool didPop, Object? _) async {
    if (didPop) return;
    final l10n = AppLocalizations.of(context)!;
    final leave = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(l10n.registerDiscardTitle),
            content: Text(l10n.registerDiscardBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.registerKeepEditing),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l10n.registerDiscardLeave),
              ),
            ],
          ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  void initState() {
    super.initState();
    if (widget.initName != null && widget.initName!.isNotEmpty) {
      final parts = widget.initName!.trim().split(' ');
      _firstNameController.text = parts.first;
      if (parts.length > 1) {
        _lastNameController.text = parts.sublist(1).join(' ');
      }
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(BuildContext context) async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(2000),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (date != null) setState(() => _selectedDate = date);
  }

  void _submit(AppLocalizations l10n) {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_passwordController.text != _confirmPasswordController.text) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.passwordsDoNotMatch)));
      return;
    }
    if (_selectedDate == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.pleaseSelectDateOfBirth)));
      return;
    }
    if (!_healthConsent) {
      setState(() => _consentMissing = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.healthConsentNeededToRegister)),
      );
      return;
    }
    if (!meetsMinimumAge(_selectedDate!, DateTime.now())) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.minimumAgeRequired)));
      return;
    }
    ref
        .read(authProvider.notifier)
        .register(
          _usernameController.text.trim(),
          _emailController.text.trim(),
          _passwordController.text,
          _firstNameController.text.trim(),
          _lastNameController.text.trim(),
          _selectedDate!,
          _accountType,
        );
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
        // `/`, which is PostAuthHome once signed in — see login_screen.
        AppRouter.showRoot();
      }
    });

    final form = Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: FormPane(
            child: Form(
              key: _formKey,
              // Rebuilt on each keystroke so Back knows whether to ask.
              onChanged: () => setState(() {}),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 48),

                  // Header
                  Column(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(
                          Icons.person_add_outlined,
                          size: 40,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n.createYourAccount,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 36),

                  // One name per row: side by side, each label had half the
                  // width and read "First Na…" at 200 % text.
                  TextFormField(
                    controller: _firstNameController,
                    decoration: onboardingFieldDecoration(
                      context,
                      l10n.firstName,
                    ),
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    maxLength: 100,
                    validator:
                        (value) =>
                            (value == null || value.trim().isEmpty)
                                ? l10n.fieldRequired
                                : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _lastNameController,
                    decoration: onboardingFieldDecoration(
                      context,
                      l10n.lastName,
                    ),
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    maxLength: 100,
                    validator:
                        (value) =>
                            (value == null || value.trim().isEmpty)
                                ? l10n.fieldRequired
                                : null,
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _usernameController,
                    decoration: onboardingFieldDecoration(
                      context,
                      l10n.username,
                    ),
                    textInputAction: TextInputAction.next,
                    maxLength: 100,
                    validator:
                        (value) =>
                            (value == null || value.trim().isEmpty)
                                ? l10n.fieldRequired
                                : null,
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _emailController,
                    decoration: onboardingFieldDecoration(context, l10n.email),
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.emailAddress,
                    maxLength: 254,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return l10n.fieldRequired;
                      }
                      if (!RegExp(
                        r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                      ).hasMatch(value.trim())) {
                        return l10n.invalidEmailFormat;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _passwordController,
                    decoration: onboardingFieldDecoration(
                      context,
                      l10n.password,
                    ).copyWith(
                      suffixIcon: IconButton(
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
                    textInputAction: TextInputAction.next,
                    validator:
                        (value) =>
                            (value == null || value.length < 8)
                                ? l10n.passwordTooShort
                                : null,
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _confirmPasswordController,
                    decoration: onboardingFieldDecoration(
                      context,
                      l10n.confirmPassword,
                    ).copyWith(
                      suffixIcon: IconButton(
                        tooltip: _obscureConfirm
                            ? l10n.showPassword
                            : l10n.hidePassword,
                        icon: Icon(
                          _obscureConfirm
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        onPressed:
                            () => setState(
                              () => _obscureConfirm = !_obscureConfirm,
                            ),
                      ),
                    ),
                    obscureText: _obscureConfirm,
                    validator:
                        (value) =>
                            (value == null || value.isEmpty)
                                ? l10n.fieldRequired
                                : null,
                    textInputAction: TextInputAction.done,
                  ),
                  const SizedBox(height: 16),

                  // Date of birth picker
                  GestureDetector(
                    onTap: () => _pickDate(context),
                    child: AbsorbPointer(
                      child: TextField(
                        decoration: onboardingFieldDecoration(
                          context,
                          l10n.dateOfBirth,
                        ).copyWith(
                          hintText: l10n.selectDateOfBirth,
                          suffixIcon: Icon(
                            Icons.calendar_today_outlined,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        controller: TextEditingController(
                          text:
                              _selectedDate != null
                                  ? DisplayFormat.of(context).dayMonthYear(_selectedDate!)
                                  : '',
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Account type. A trainer account is the only route to the
                  // Trainer Console, and the choice is permanent — hence the note
                  // rather than a silent segmented control.
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10n.accountType,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Side by side, each label gets half the width less its
                  // icon (18 + 8) and padding (2 × 12): at 200 % text "For
                  // clients" wrapped there, so the segments stack instead.
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final room = constraints.maxWidth / 2 - 52;
                      final stack = [
                        l10n.accountTypeTrainee,
                        l10n.accountTypeTrainer,
                      ].any((label) {
                        final painter = TextPainter(
                          text: TextSpan(
                            text: label,
                            style: theme.textTheme.labelLarge,
                          ),
                          textScaler: MediaQuery.textScalerOf(context),
                          textDirection: Directionality.of(context),
                          maxLines: 1,
                        )..layout();
                        final width = painter.width;
                        painter.dispose();
                        return width > room;
                      });
                      return SegmentedButton<AccountType>(
                        direction: stack ? Axis.vertical : Axis.horizontal,
                        segments: [
                          ButtonSegment(
                            value: AccountType.trainee,
                            icon: const Icon(Icons.person_outline),
                            label: Text(l10n.accountTypeTrainee),
                            tooltip: l10n.accountTypeTrainee,
                          ),
                          ButtonSegment(
                            value: AccountType.trainer,
                            icon: const Icon(Icons.groups_outlined),
                            label: Text(l10n.accountTypeTrainer),
                            tooltip: l10n.accountTypeTrainer,
                          ),
                        ],
                        selected: {_accountType},
                        onSelectionChanged:
                            (selection) =>
                                setState(() => _accountType = selection.first),
                        style: SegmentedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.accountTypeLockedNote,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),

                  const SizedBox(height: 24),

                  ConsentCheckbox(
                    value: _healthConsent,
                    onChanged:
                        (v) => setState(() {
                          _healthConsent = v;
                          if (v) _consentMissing = false;
                        }),
                    label: l10n.healthConsentCheckbox,
                    errorText:
                        _consentMissing
                            ? l10n.healthConsentNeededToRegister
                            : null,
                  ),
                  const LegalLinksRow(),

                  const SizedBox(height: 16),

                  FilledButton(
                    onPressed: authState.isLoading ? null : () => _submit(l10n),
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
                              l10n.register,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                  ),

                  const SizedBox(height: 24),

                  // A Wrap, not a Row: at 200 % text the question and the
                  // button don't fit one line.
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        l10n.alreadyHaveAccount,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        child: Text(
                          l10n.login,
                          style: TextStyle(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !_hasInput,
      onPopInvokedWithResult: _confirmLeave,
      child: form,
    );
  }
}
