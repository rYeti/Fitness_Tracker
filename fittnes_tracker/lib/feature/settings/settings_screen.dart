import 'dart:convert';

import 'package:ForgeForm/core/network/api_error.dart';
import 'package:ForgeForm/core/widgets/legal_links.dart';
import 'package:ForgeForm/core/data_export/data_exporter.dart';
import 'package:ForgeForm/feature/auth/data/repositories/auth_repository.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Provider;
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/sync/sync_lease.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/settings/own_goals_sheet.dart';
import 'package:ForgeForm/feature/auth/presentation/sign_out.dart';
import 'package:ForgeForm/feature/chat/presentation/view/chat_storage_screen.dart';
import 'package:ForgeForm/feature/chat/presentation/view/coach_chat_entry.dart';
import 'package:ForgeForm/core/providers/enums.dart';
import 'package:ForgeForm/core/providers/theme_provider.dart';
import 'package:ForgeForm/core/settings/user_settings_limits.dart';
import 'package:ForgeForm/core/providers/locale_provider.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/core/network/server_config.dart';
import 'package:ForgeForm/feature/auth/presentation/providers/auth_provider.dart';
import 'package:ForgeForm/feature/auth/presentation/view/user_settings_screen.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/view/food_tracking_screen.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/view/exercises/exercise_management_screen.dart';
import 'package:ForgeForm/feature/weight_tracking/presentation/providers/weight_provider.dart';
import 'package:ForgeForm/feature/check_in/presentation/check_in_provider.dart';
import 'package:ForgeForm/core/services/notification_service.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:ForgeForm/core/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart' hide Consumer;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:ForgeForm/feature/premium/paywall_launcher.dart';
import 'package:ForgeForm/feature/premium/premium_gate.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/feature/trainer/presentation/view/join_trainer_screen.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_licence_repository.dart';
import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/licence_screen.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/core/widgets/content_pane.dart';
import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/trainer_targets_note.dart';

extension SexLocalizations on Sex {
  String localized(BuildContext ctx) {
    final loc = AppLocalizations.of(ctx)!;
    switch (this) {
      case Sex.male:
        return loc.male;
      case Sex.female:
        return loc.female;
      case Sex.other:
        return loc.other;
    }
  }
}

extension ActivityLevelLocalizations on ActivityLevel {
  String localized(BuildContext ctx) {
    final loc = AppLocalizations.of(ctx)!;
    switch (this) {
      case ActivityLevel.sedentary:
        return loc.sedentary;
      case ActivityLevel.lightlyActive:
        return loc.lightlyActive;
      case ActivityLevel.moderatelyActive:
        return loc.moderatelyActive;
      case ActivityLevel.veryActive:
        return loc.veryActive;
      case ActivityLevel.extremelyActive:
        return loc.extremelyActive;
    }
  }
}

extension GoalTypeLocalizations on GoalType {
  String localized(BuildContext ctx) {
    final loc = AppLocalizations.of(ctx)!;
    switch (this) {
      case GoalType.weightLoss:
        return loc.weightLoss;
      case GoalType.muscleGain:
        return loc.muscleGain;
      case GoalType.maintenance:
        return loc.maintenance;
    }
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  _SettingsScreenState createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _calorieGoalController = TextEditingController();
  bool _initialized = false;
  bool _isSaving = false;
  bool _isCalculating = false;
  bool _restTimerEnabled = true;
  // RPE logging is off by default and free for everyone (Hevy pattern:
  // hidden until the user opts in, never premium-gated).
  bool _rpeTrackingEnabled = false;
  final TextEditingController _ageController = TextEditingController();
  final TextEditingController _heightController = TextEditingController();
  Sex _sex = Sex.male;
  ActivityLevel _activity = ActivityLevel.sedentary;
  GoalType _goalType = GoalType.maintenance;

  @override
  void dispose() {
    _nameController.dispose();
    _calorieGoalController.dispose();
    _ageController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProfileFromDb());
    _loadRestTimerPreference();
  }

  bool _isSyncing = false;
  bool _isPulling = false;
  bool _isRestoringPurchases = false;
  bool _isExporting = false;

  /// Builds an export via [build] and lets the user pick where to save it.
  /// Free for all users — data ownership is never behind the paywall.
  Future<void> _runExport(
    Future<String> Function(DataExporter exporter) build,
    String fileName,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isExporting = true);
    try {
      final content = await build(DataExporter(sl<AppDatabase>()));
      final savedPath = await FilePicker.platform.saveFile(
        fileName: fileName,
        bytes: Uint8List.fromList(utf8.encode(content)),
      );
      // null means the user cancelled the save dialog — not an error.
      if (savedPath != null) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.exportSaved)));
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.exportFailed)));
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  String get _exportDateSuffix =>
      DateTime.now().toIso8601String().substring(0, 10);

  /// Asks for the password, deletes the account and returns to login. Shared by the
  /// delete tile and the health-consent withdrawal, which is the same thing (the app
  /// cannot work without that consent).
  Future<void> _deleteAccount(
    BuildContext context,
    ProviderContainer ref,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final passwordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            // Scrolls at large text sizes, so the field and the buttons never
            // overlap (#243). This is the GDPR deletion path.
            scrollable: true,
            title: Text(l10n.deleteAccount),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.deleteAccountWarning),
                const SizedBox(height: 16),
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: l10n.password,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: TextButton.styleFrom(foregroundColor: colorScheme.error),
                child: Text(l10n.deleteAccount),
              ),
            ],
          ),
    );
    if (confirmed == true && context.mounted) {
      final token = ref.read(authProvider).user?.token;
      if (token == null) return;
      final access = context.read<AccessProvider>();
      final checkIn = context.read<CheckInProvider>();
      try {
        final serverUrl = ref.read(serverUrlProvider);
        final repo = AuthRepository(ApiClient(baseUrl: serverUrl));
        await repo.deleteAccount(
          token: token,
          password: passwordController.text,
        );
        await access.reset();
        await checkIn.reset();
        try {
          await sl<NotificationService>().cancelPlanEndReminder();
        } catch (_) {
          // Nothing armed, or the plugin isn't available.
        }
        await ref.read(authProvider.notifier).logout();
        if (context.mounted) {
          final messenger = ScaffoldMessenger.of(context);
          AppRouter.showRoot(signIn: true);
          // Without it, testers could not tell whether the deletion worked (#253).
          messenger.showSnackBar(SnackBar(content: Text(l10n.accountDeleted)));
        }
      } catch (e) {
        // A 503 means the API kept the account because a subscription could not be
        // cancelled; the password was fine, so saying "check your password" would mislead.
        final subscriptionKept = apiErrorCode(e) == 'subscription_not_cancelled';
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                subscriptionKept
                    ? l10n.deleteAccountSubscriptionError
                    : l10n.deleteAccountError,
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _withdrawHealthConsent(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final proceed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(l10n.healthConsentWithdrawTitle),
            content: Text(l10n.healthConsentWithdrawBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: TextButton.styleFrom(foregroundColor: colorScheme.error),
                child: Text(l10n.healthConsentWithdrawContinue),
              ),
            ],
          ),
    );
    if (proceed == true && context.mounted) {
      await _deleteAccount(context, ProviderScope.containerOf(context));
    }
  }

  Future<void> _leaveTrainer(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final access = context.read<AccessProvider>();
    final relationshipId = access.relationshipId;
    if (relationshipId == null) return;
    final messenger = ScaffoldMessenger.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(l10n.leaveTrainerConfirmTitle),
            content: Text(
              l10n.leaveTrainerConfirmBody(access.trainerName ?? ''),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: TextButton.styleFrom(foregroundColor: colorScheme.error),
                child: Text(l10n.leaveTrainer),
              ),
            ],
          ),
    );
    if (confirmed != true) return;

    try {
      await TrainerLicenceRepository().leaveTrainer(relationshipId);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.leaveTrainerFailed)));
      return;
    }
    // The relationship is gone whatever happens next; the re-check only updates
    // what this screen shows, and the next start repeats it.
    try {
      final token = await SecureTokenStorage.getToken();
      if (token != null) {
        await access.refresh(
          serverBaseUrl: serverUrlDefault,
          bearerToken: token,
        );
      }
    } catch (_) {}
    messenger.showSnackBar(SnackBar(content: Text(l10n.leaveTrainerDone)));
  }

  Future<void> _runRestorePurchases() async {
    setState(() => _isRestoringPurchases = true);
    await restorePurchases(context);
    if (mounted) setState(() => _isRestoringPurchases = false);
  }

  Future<void> _runSync() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _isSyncing = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final serverUrl = prefs.getString(serverUrlPrefsKey) ?? serverUrlDefault;
      final db = sl<AppDatabase>();
      final syncService = SyncService(
        db: db,
        apiClient: ApiClient(baseUrl: serverUrl),
        mealTemplateDao: MealTemplateDao(db),
      );
      await syncService.syncAll();
      await prefs.setInt(
        'last_sync_timestamp',
        DateTime.now().millisecondsSinceEpoch,
      );
      // Both ways: someone pressing Sync is usually waiting for something a
      // trainer just changed (docs/trainer-nutrition-targets.md §12).
      await syncService.pullAll();
      await prefs.setInt(
        lastPullPrefsKey,
        DateTime.now().millisecondsSinceEpoch,
      );
      if (mounted) {
        await _showPulled();
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.syncComplete)));
      }
    } on SyncBusyException {
      // Nothing ran, so nothing is recorded and nothing is reported as done.
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.syncAlreadyRunning)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.syncFailed(e))));
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _runPull() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _isPulling = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final serverUrl = prefs.getString(serverUrlPrefsKey) ?? serverUrlDefault;
      final db = sl<AppDatabase>();
      final syncService = SyncService(
        db: db,
        apiClient: ApiClient(baseUrl: serverUrl),
        mealTemplateDao: MealTemplateDao(db),
      );
      await syncService.pullAll(everything: true);
      await prefs.setInt(
        lastPullPrefsKey,
        DateTime.now().millisecondsSinceEpoch,
      );
      if (mounted) {
        await _showPulled();
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.restoreComplete)));
      }
    } on SyncBusyException {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.syncAlreadyRunning)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.restoreFailed(e))));
      }
    } finally {
      if (mounted) setState(() => _isPulling = false);
    }
  }

  /// Shows what a pull wrote. The goals first, awaited: the food tab asks
  /// them whether today is a training day, and a trainer's rest-day target
  /// must already be in them.
  Future<void> _showPulled() async {
    final goals = Provider.of<UserGoalsProvider>(context, listen: false);
    Provider.of<WeightProvider>(context, listen: false).reload();
    Provider.of<ThemeProvider>(context, listen: false).reload();
    await goals.reload();
    globalFoodTrackingKey.currentState?.loadNutritionData();
  }

  Future<void> _loadRestTimerPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _restTimerEnabled = prefs.getBool('rest_timer_enabled') ?? true;
        _rpeTrackingEnabled = prefs.getBool('rpe_tracking_enabled') ?? false;
      });
    }
  }

  Future<void> _saveRestTimerPreference(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('rest_timer_enabled', value);
  }

  Future<void> _saveRpeTrackingPreference(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('rpe_tracking_enabled', value);
  }

  Future<void> _loadProfileFromDb() async {
    try {
      final provider = Provider.of<UserGoalsProvider>(context, listen: false);
      final settings = await provider.db.userSettingsDao.getSettings();
      if (settings != null) {
        setState(() {
          _nameController.text = settings.name;
          _ageController.text = settings.age.toString();
          _heightController.text = settings.heightCm.toString();
          final dbSex = settings.sex.toLowerCase();
          if (dbSex == 'male') {
            _sex = Sex.male;
          } else if (dbSex == 'female')
            _sex = Sex.female;
          else
            _sex = Sex.other;
          final activityIndex = settings.activityLevel;
          if (activityIndex >= 0 && activityIndex < ActivityLevel.values.length)
            _activity = ActivityLevel.values[activityIndex];
          final goalIndex = settings.goalType;
          if (goalIndex >= 0 && goalIndex < GoalType.values.length)
            _goalType = GoalType.values[goalIndex];
          if (provider.isLoaded) {
            _calorieGoalController.text = provider.calorieGoal.toString();
            _initialized = true;
          }
        });
      }
    } catch (_) {}
  }

  InputDecoration _fieldDecoration(String label) {
    final colorScheme = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: colorScheme.onSurface.withValues(alpha: 0.07),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.0),
        borderSide: BorderSide(
          color: colorScheme.onSurface.withValues(alpha: 0.10),
          width: 0.5,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.0),
        borderSide: BorderSide(
          color: colorScheme.onSurface.withValues(alpha: 0.10),
          width: 0.5,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.0),
        borderSide: BorderSide(color: colorScheme.primary, width: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final calorieGoalProvider = Provider.of<UserGoalsProvider>(context);
    final targetsLocked = calorieGoalProvider.targetsSetByTrainer;
    final themeProvider = Provider.of<ThemeProvider>(context);
    final localeProvider = Provider.of<LocaleProvider>(context);
    final hasPremium = context.watch<AccessProvider>().hasPremiumAccess;
    final isTrainer = context.watch<AccessProvider>().isTrainer;
    final isTrainerClient = context.watch<AccessProvider>().isTrainerClient;

    if (!calorieGoalProvider.isLoaded) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        appBar: ForgeAppBar(title: l10n.profile),
        body: Center(
          child: CircularProgressIndicator(color: colorScheme.primary),
        ),
      );
    }

    if (!_initialized) {
      _calorieGoalController.text = calorieGoalProvider.calorieGoal.toString();
      _initialized = true;
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: ForgeAppBar(title: l10n.profile),
      body: ContentPane(
        child: SingleChildScrollView(
          // Bottom padding is not symmetric with the top: the last field ends
          // at the bottom navigation bar, and 8px of clearance reads as the
          // field being clipped by it.
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Premium banner ────────────────────────────────────────
                if (!hasPremium) ...[
                  _GoPremiumBanner(),
                  const SizedBox(height: 16),
                ],

                // ── Account ───────────────────────────────────────────────
                _SectionLabel(l10n.accountSettings),
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: colorScheme.primaryContainer,
                      child: Icon(
                        Icons.person_outline,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    title: Text(l10n.accountSettings),
                    subtitle: Text('${l10n.profile} · ${l10n.security}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap:
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const UserSettingsScreen(),
                          ),
                        ),
                  ),
                ),

                // ── Your coach ────────────────────────────────────────────
                // Chat lives here rather than in the bottom bar: that bar is
                // `type: fixed` with five items already, and a sixth crowds it
                // badly on a phone.
                if (isTrainerClient) ...[
                  const SizedBox(height: 12),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colorScheme.primaryContainer,
                        child: Icon(
                          Icons.forum_outlined,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      title: Text(l10n.coachChat),
                      subtitle: Text(l10n.coachChatSubtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap:
                          () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const CoachChatEntry(),
                            ),
                          ),
                    ),
                  ),
                  // Withdrawing the consent to share (Art. 7(3) GDPR) must be as easy as
                  // giving it, and giving it was a tick.
                  if (context.watch<AccessProvider>().relationshipId !=
                      null) ...[
                    const SizedBox(height: 12),
                    Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: colorScheme.outlineVariant),
                      ),
                      child: ListTile(
                        leading: Icon(
                          Icons.person_remove_outlined,
                          color: colorScheme.error,
                        ),
                        title: Text(
                          l10n.leaveTrainer,
                          style: TextStyle(color: colorScheme.error),
                        ),
                        subtitle: Text(
                          l10n.leaveTrainerSubtitle(
                            context.watch<AccessProvider>().trainerName ?? '',
                          ),
                        ),
                        onTap: () => _leaveTrainer(context),
                      ),
                    ),
                  ],
                ],

                // ── Trainer Console ───────────────────────────────────────
                // Only trainers see this; the route's gate re-checks the role
                // anyway, so this is discovery rather than enforcement.
                if (isTrainer) ...[
                  const SizedBox(height: 12),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colorScheme.primaryContainer,
                        child: Icon(
                          Icons.groups_outlined,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      title: Text(l10n.trainerConsole),
                      subtitle: Text(l10n.trainerConsoleSubtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/trainer-console'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colorScheme.primaryContainer,
                        child: Icon(
                          Icons.workspace_premium_outlined,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      title: Text(l10n.yourPlan),
                      subtitle: Text(l10n.yourPlanSubtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap:
                          () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const LicenceScreen(),
                            ),
                          ),
                    ),
                  ),
                ],

                // ── Joining a trainer ─────────────────────────────────────
                // There is deliberately no "become a trainer" entry here. That
                // card used to open the plan screen, whose load provisioned a
                // Free licence — so an ordinary user tapping it once became a
                // permanent trainer. Trainer is now an account type chosen at
                // registration, and an existing account can't convert.
                if (!isTrainerClient) ...[
                  const SizedBox(height: 12),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colorScheme.primaryContainer,
                        child: Icon(
                          Icons.link,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      title: Text(l10n.joinATrainer),
                      subtitle: Text(l10n.joinATrainerSubtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap:
                          () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const JoinTrainerScreen(),
                            ),
                          ),
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // ── Training ──────────────────────────────────────────────
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: colorScheme.primaryContainer,
                      child: Icon(
                        Icons.fitness_center,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    title: Text(l10n.exercises),
                    subtitle: Text(l10n.exercisesSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap:
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ExerciseManagementScreen(),
                          ),
                        ),
                  ),
                ),

                const SizedBox(height: 24),

                // ── Fitness Profile ───────────────────────────────────────
                _SectionLabel(l10n.profile),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _nameController,
                  decoration: _fieldDecoration(l10n.nameLabel),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _ageController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: _fieldDecoration(l10n.age),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) => UserSettingsLimits.ageError(v, l10n),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _heightController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: _fieldDecoration(l10n.heightCm),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) => UserSettingsLimits.heightError(v, l10n),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<Sex>(
                  value: _sex,
                  decoration: _fieldDecoration(l10n.sex),
                  items:
                      Sex.values
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.localized(context)),
                            ),
                          )
                          .toList(),
                  onChanged: (v) => setState(() => _sex = v ?? Sex.male),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<ActivityLevel>(
                  value: _activity,
                  decoration: _fieldDecoration(l10n.activity),
                  items:
                      ActivityLevel.values
                          .map(
                            (a) => DropdownMenuItem(
                              value: a,
                              child: Text(a.localized(context)),
                            ),
                          )
                          .toList(),
                  onChanged:
                      (v) => setState(
                        () => _activity = v ?? ActivityLevel.sedentary,
                      ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<GoalType>(
                  value: _goalType,
                  decoration: _fieldDecoration(l10n.goal),
                  items:
                      GoalType.values
                          .map(
                            (g) => DropdownMenuItem(
                              value: g,
                              child: Text(g.localized(context)),
                            ),
                          )
                          .toList(),
                  onChanged:
                      (v) =>
                          setState(() => _goalType = v ?? GoalType.maintenance),
                ),
                const SizedBox(height: 10),
                // While the trainer sets the targets, the goal is shown and
                // not edited, and nothing below writes it: the user's own goal
                // is kept as it was, for when the trainer clears theirs.
                if (targetsLocked)
                  _TrainerTargetsField(
                    targets: calorieGoalProvider.trainerTargets!,
                    decoration: _fieldDecoration(l10n.dailyCalorieGoal),
                  )
                else
                  TextFormField(
                    controller: _calorieGoalController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: _fieldDecoration(l10n.dailyCalorieGoal),
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator:
                        (v) => UserSettingsLimits.calorieGoalError(v, l10n),
                  ),
                if (!targetsLocked)
                  _OwnGoalsTile(
                    goals: calorieGoalProvider.ownGoals,
                    onTap: () async {
                      await OwnGoalsSheet.show(context);
                      if (!mounted) return;
                      // The sheet saves the calorie goal too.
                      _calorieGoalController.text =
                          context.read<UserGoalsProvider>().calorieGoal.toString();
                    },
                  ),
                const SizedBox(height: 16),
                if (!targetsLocked) ...[
                  _saveButton(
                    label: l10n.calculateAndSave,
                    isLoading: _isCalculating,
                    onPressed: () async {
                      // The validators only show; this is what refuses. A value
                      // outside the API's range would be refused on every push
                      // and hold every setting on the phone (UserSettingsLimits).
                      final problem =
                          UserSettingsLimits.ageError(_ageController.text, l10n) ??
                          UserSettingsLimits.heightError(
                            _heightController.text,
                            l10n,
                          );
                      if (problem != null) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(problem)));
                        return;
                      }
                      final provider = Provider.of<UserGoalsProvider>(
                        context,
                        listen: false,
                      );
                      // The formula needs a real weight, never a stand-in.
                      final weightKg = provider.currentWeight;
                      if (weightKg == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.logWeightFirst)),
                        );
                        return;
                      }
                      final age = int.parse(_ageController.text.trim());
                      final height = int.parse(_heightController.text.trim());
                      setState(() => _isCalculating = true);
                      final kcal = provider.calculateCalorieTarget(
                        sex: _sex,
                        age: age,
                        heightCm: height.toDouble(),
                        weightKg: weightKg,
                        activity: _activity,
                        goal: _goalType,
                      );
                      try {
                        await provider.db.userSettingsDao.updateProfile(
                          name: _nameController.text.trim(),
                          age: age,
                          heightCm: height,
                          sex: _sex.name,
                          activityLevel: ActivityLevel.values.indexOf(_activity),
                          goalType: GoalType.values.indexOf(_goalType),
                        );
                        await provider.saveCalorieGoal(kcal);
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.failedToSaveProfile(e))),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => _isCalculating = false);
                      }
                      if (!mounted) return;
                      _calorieGoalController.text = kcal.toString();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.calculateAndSave)),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                _saveButton(
                  label: l10n.save,
                  isLoading: _isSaving,
                  onPressed: () async {
                    FocusScope.of(context).unfocus();
                    final text = _calorieGoalController.text.trim();
                    final problem = targetsLocked
                        ? null
                        : UserSettingsLimits.calorieGoalError(text, l10n);
                    if (problem != null) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(problem)));
                      return;
                    }
                    final newGoal = targetsLocked ? null : int.parse(text);
                    setState(() => _isSaving = true);
                    var success = false;
                    try {
                      final age = int.tryParse(_ageController.text.trim());
                      final height = int.tryParse(
                        _heightController.text.trim(),
                      );
                      // Only a profile the API would take goes along with
                      // the goal; an out-of-range one stays as it was.
                      if (age != null &&
                          height != null &&
                          UserSettingsLimits.ageError('$age', l10n) == null &&
                          UserSettingsLimits.heightError('$height', l10n) ==
                              null) {
                        await calorieGoalProvider.db.userSettingsDao
                            .updateProfile(
                              name: _nameController.text.trim(),
                              age: age,
                              heightCm: height,
                              sex: _sex.name,
                              activityLevel: ActivityLevel.values.indexOf(
                                _activity,
                              ),
                              goalType: GoalType.values.indexOf(_goalType),
                            );
                      }
                      if (newGoal != null) {
                        await calorieGoalProvider.saveCalorieGoal(newGoal);
                      }
                      success = true;
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(l10n.failedToUpdateCalorieGoal(e)),
                          ),
                        );
                      }
                    } finally {
                      if (mounted) setState(() => _isSaving = false);
                    }
                    if (success && mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            newGoal == null
                                ? l10n.profileSaved
                                : l10n.saveCalorieGoal,
                          ),
                        ),
                      );
                    }
                  },
                  secondary: true,
                ),

                const SizedBox(height: 24),

                // ── Appearance ────────────────────────────────────────────
                _SectionLabel(l10n.appearance),
                Card(
                  elevation: 0,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      // Three values, not a switch: "follow the system" is
                      // a choice of its own (docs/system-theme.md). Laid out
                      // like Language below, for the same reason.
                      ListTile(
                        leading: Icon(
                          Icons.contrast,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        title: Text(l10n.theme),
                        subtitle: DropdownButton<ThemeMode>(
                          isExpanded: true,
                          value: themeProvider.themeMode,
                          underline: const SizedBox(),
                          items: [
                            DropdownMenuItem(
                              value: ThemeMode.system,
                              child: Text(l10n.themeSystem),
                            ),
                            DropdownMenuItem(
                              value: ThemeMode.light,
                              child: Text(l10n.lightMode),
                            ),
                            DropdownMenuItem(
                              value: ThemeMode.dark,
                              child: Text(l10n.darkMode),
                            ),
                          ],
                          onChanged: (mode) {
                            if (mode != null) themeProvider.setThemeMode(mode);
                          },
                        ),
                      ),
                      Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: Icon(
                          Icons.language,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        title: Text(l10n.language),
                        // Under the title, not trailing: a trailing dropdown
                        // takes its widest item's width first, and at 130 %
                        // text that left "Language" too little to fit.
                        subtitle: DropdownButton<String?>(
                          isExpanded: true,
                          value: localeProvider.locale?.languageCode,
                          underline: const SizedBox(),
                          items: [
                            DropdownMenuItem(
                              value: null,
                              child: Text(l10n.languageSystem),
                            ),
                            DropdownMenuItem(
                              value: 'en',
                              child: Text(l10n.languageEnglish),
                            ),
                            DropdownMenuItem(
                              value: 'de',
                              child: Text(l10n.languageGerman),
                            ),
                          ],
                          onChanged:
                              (code) => localeProvider.setLocale(
                                code == null ? null : Locale(code),
                              ),
                        ),
                      ),
                      Divider(height: 1, indent: 16, endIndent: 16),
                      PremiumGate(
                        child: SwitchListTile(
                          secondary: Icon(
                            Icons.timer_outlined,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          title: Text(l10n.restTimerSetting),
                          subtitle: Text(l10n.restTimerSettingSubtitle),
                          value: _restTimerEnabled,
                          onChanged: (value) {
                            setState(() => _restTimerEnabled = value);
                            _saveRestTimerPreference(value);
                          },
                        ),
                      ),
                      Divider(height: 1, indent: 16, endIndent: 16),
                      SwitchListTile(
                        secondary: Icon(
                          Icons.speed,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        title: Text(l10n.rpeTrackingSetting),
                        subtitle: Text(l10n.rpeTrackingSettingSubtitle),
                        value: _rpeTrackingEnabled,
                        onChanged: (value) {
                          setState(() => _rpeTrackingEnabled = value);
                          _saveRpeTrackingPreference(value);
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // ── Sync ──────────────────────────────────────────────────
                _SectionLabel(l10n.syncSectionLabel),
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading:
                        _isSyncing
                            ? SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.primary,
                              ),
                            )
                            : Icon(
                              Icons.sync,
                              color: colorScheme.onSurfaceVariant,
                            ),
                    title: Text(l10n.syncNow),
                    subtitle: Text(l10n.syncNowSubtitle),
                    onTap: _isSyncing ? null : _runSync,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading:
                        _isPulling
                            ? SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.primary,
                              ),
                            )
                            : Icon(
                              Icons.cloud_download_outlined,
                              color: colorScheme.onSurfaceVariant,
                            ),
                    title: Text(l10n.restoreFromServer),
                    subtitle: Text(l10n.restoreFromServerSubtitle),
                    onTap: _isPulling ? null : _runPull,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading:
                        _isRestoringPurchases
                            ? SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.primary,
                              ),
                            )
                            : Icon(
                              Icons.shopping_bag_outlined,
                              color: colorScheme.onSurfaceVariant,
                            ),
                    title: Text(l10n.paywallRestorePurchases),
                    onTap: _isRestoringPurchases ? null : _runRestorePurchases,
                  ),
                ),

                const SizedBox(height: 16),

                // ── Data export (free for everyone) ───────────────────────
                _SectionLabel(l10n.exportSectionLabel),
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(
                          Icons.fitness_center,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        title: Text(l10n.exportWorkoutsCsv),
                        onTap:
                            _isExporting
                                ? null
                                : () => _runExport(
                                  (e) => e.exportWorkoutsCsv(),
                                  'forgeform_workouts_$_exportDateSuffix.csv',
                                ),
                      ),
                      ListTile(
                        leading: Icon(
                          Icons.monitor_weight_outlined,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        title: Text(l10n.exportWeightCsv),
                        onTap:
                            _isExporting
                                ? null
                                : () => _runExport(
                                  (e) => e.exportWeightCsv(),
                                  'forgeform_weight_$_exportDateSuffix.csv',
                                ),
                      ),
                      ListTile(
                        leading: Icon(
                          Icons.straighten,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        title: Text(l10n.exportMeasurementsCsv),
                        onTap:
                            _isExporting
                                ? null
                                : () => _runExport(
                                  (e) => e.exportMeasurementsCsv(),
                                  'forgeform_measurements_$_exportDateSuffix.csv',
                                ),
                      ),
                      ListTile(
                        leading: Icon(
                          Icons.restaurant_outlined,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        title: Text(l10n.exportNutritionCsv),
                        onTap:
                            _isExporting
                                ? null
                                : () => _runExport(
                                  (e) => e.exportNutritionCsv(),
                                  'forgeform_nutrition_$_exportDateSuffix.csv',
                                ),
                      ),
                      ListTile(
                        leading:
                            _isExporting
                                ? SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colorScheme.primary,
                                  ),
                                )
                                : Icon(
                                  Icons.data_object,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                        title: Text(l10n.exportFullJson),
                        subtitle: Text(l10n.exportFullJsonHint),
                        onTap:
                            _isExporting
                                ? null
                                : () => _runExport(
                                  (e) => e.exportFullJson(),
                                  'forgeform_backup_$_exportDateSuffix.json',
                                ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // ── Chat storage ──────────────────────────────────────────
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.storage_outlined,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    title: Text(l10n.chatStorageTitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap:
                        () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const ChatStorageScreen(),
                          ),
                        ),
                  ),
                ),

                const SizedBox(height: 16),

                // ── Account actions ───────────────────────────────────────
                Consumer(
                  builder: (context, ref, _) {
                    return Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: colorScheme.outlineVariant),
                      ),
                      child: ListTile(
                        leading: Icon(Icons.logout, color: colorScheme.error),
                        title: Text(
                          l10n.signOut,
                          style: TextStyle(color: colorScheme.error),
                        ),
                        onTap: () async {
                          final signedOut = await confirmAndSignOut(
                            context,
                            ref,
                          );
                          if (signedOut) AppRouter.showRoot(signIn: true);
                        },
                      ),
                    );
                  },
                ),

                const SizedBox(height: 8),

                // ── Withdraw health-data consent ──────────────────────────
                // The app cannot work without it, so withdrawing means deleting the
                // account; this says so and hands over to the same flow.
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading: const Icon(Icons.health_and_safety_outlined),
                    title: Text(l10n.healthConsentWithdrawTitle),
                    subtitle: Text(l10n.healthConsentWithdrawSubtitle),
                    onTap: () => _withdrawHealthConsent(context),
                  ),
                ),
                const SizedBox(height: 12),

                // ── Delete account ────────────────────────────────────────
                Consumer(
                  builder: (context, ref, _) {
                    return Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: colorScheme.outlineVariant),
                      ),
                      child: ListTile(
                        leading: Icon(
                          Icons.delete_forever,
                          color: colorScheme.error,
                        ),
                        title: Text(
                          l10n.deleteAccount,
                          style: TextStyle(color: colorScheme.error),
                        ),
                        onTap:
                            () => _deleteAccount(
                              context,
                              ProviderScope.containerOf(context),
                            ),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 16),

                Center(
                  // A TextButton, not a GestureDetector round the text: that
                  // was 81x19 and announced no button.
                  child: TextButton(
                    onPressed:
                        () => launchUrl(
                          Uri.parse('https://forgeform.de/'),
                        ),
                    child: Text(
                      'forgeform.de',
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.primary,
                        decoration: TextDecoration.underline,
                        decorationColor: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),

                const LegalLinksRow(),

                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _saveButton({
    required String label,
    required VoidCallback onPressed,
    required bool isLoading,
    bool secondary = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return FilledButton(
      onPressed: isLoading ? null : onPressed,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        backgroundColor:
            secondary ? colorScheme.onSurface.withValues(alpha: 0.07) : null,
        foregroundColor: secondary ? colorScheme.onSurface : null,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
      ),
      child:
          isLoading
              ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
              : Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Exo 2',
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
    );
  }
}

class _GoPremiumBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.inverseSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colorScheme.onInverseSurface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.bolt, color: colorScheme.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.goPremiumBannerTitle,
                  style: TextStyle(
                    color: colorScheme.onInverseSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  AppLocalizations.of(context)!.goPremiumBannerSubtitle,
                  style: TextStyle(
                    color: colorScheme.onInverseSurface.withValues(alpha: 0.70),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: () => openPaywall(context),
            // Black on Forge Orange: white on it is 2.83:1, and the card
            // behind is charcoal in both themes, so the darker
            // forgeOrangeOnLight would barely stand out from it.
            style: FilledButton.styleFrom(
              backgroundColor: ForgeColors.forgeOrange,
              foregroundColor: Colors.black,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            child: Text(AppLocalizations.of(context)!.goPremiumBannerButton),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

/// The user's own macro and rest-day goals under the calorie goal field, and
/// the way into [OwnGoalsSheet]. See docs/own-nutrition-goals.md.
class _OwnGoalsTile extends StatelessWidget {
  final NutritionTargets goals;
  final VoidCallback onTap;

  const _OwnGoalsTile({required this.goals, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final format = DisplayFormat.of(context);
    final rest = goals.restDay;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.ownGoalsEdit),
      subtitle: Text(
        rest == null
            ? format.dayTargets(goals.trainingDay)
            : '${l10n.trainingDay}: ${format.dayTargets(goals.trainingDay)}\n'
                '${l10n.restDay}: ${format.dayTargets(rest)}',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// The calorie goal field while the user's trainer sets their targets: the
/// targets as they stand, read-only, with who set them. Shaped like the field
/// it replaces so the form doesn't jump. See docs/trainer-nutrition-targets.md.
class _TrainerTargetsField extends StatelessWidget {
  final NutritionTargets targets;
  final InputDecoration decoration;

  const _TrainerTargetsField({required this.targets, required this.decoration});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final format = DisplayFormat.of(context);
    final rest = targets.restDay;
    return InputDecorator(
      decoration: decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rest == null)
            Text(format.dayTargets(targets.trainingDay))
          else ...[
            Text('${l10n.trainingDay}: ${format.dayTargets(targets.trainingDay)}'),
            const SizedBox(height: 4),
            Text('${l10n.restDay}: ${format.dayTargets(rest)}'),
          ],
          const SizedBox(height: 8),
          const TrainerTargetsNote(),
        ],
      ),
    );
  }
}
