import 'package:ForgeForm/core/forge_motion.dart';
import 'package:ForgeForm/core/widgets/form_pane.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/enums.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/feature/auth/data/models/minimum_age.dart';
import 'package:ForgeForm/feature/onboarding/onboarding_screen.dart'
    show onboardingFieldDecoration;
import 'package:ForgeForm/feature/onboarding/profile_setup_prefs.dart';
import 'package:ForgeForm/feature/settings/settings_screen.dart'
    show ActivityLevelLocalizations, GoalTypeLocalizations, SexLocalizations;
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:drift/drift.dart' show Value;
import 'package:ForgeForm/core/settings/user_settings_limits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

/// Personal-fitness setup: profile, goals, and a daily calorie target.
///
/// Runs **after** authentication, and only for trainees. It used to run before
/// the login screen, which meant every trainer was asked for their own cutting
/// goal before they could reach the console — and the role is not knowable
/// pre-auth, since it comes from an endpoint that needs a token.
///
/// Because there is now a real account behind it, what this writes is the
/// user's actual data: the starting weight record is queued for sync rather
/// than being marked already-synced to keep it local, which is what the
/// pre-auth version had to do.
class ProfileSetupScreen extends StatefulWidget {
  /// Account this setup belongs to; completion is recorded per account.
  final String userId;

  /// Called when setup is finished or skipped. The gate that shows this
  /// screen swaps it for the app; a route pushed here would replace the
  /// router's own `/` page behind its back (`AppRouter.showRoot`).
  final VoidCallback onDone;

  /// From the account: sign-up already asked for both, so the name and age
  /// start filled in rather than being asked again.
  final String? firstName;
  final DateTime? dateOfBirth;

  const ProfileSetupScreen({
    super.key,
    required this.userId,
    required this.onDone,
    this.firstName,
    this.dateOfBirth,
  });

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _pageController = PageController();
  int _currentPage = 0;
  static const int _totalPages = 3;
  bool _isSaving = false;

  // Page 1 — Profile
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _heightController = TextEditingController();

  /// Null until the user picks one: it moves the calorie estimate by 166 kcal
  /// a day, so a pre-selected answer is a wrong target for whoever skips it.
  Sex? _sex;

  // Page 2 — Goals & Weight
  ActivityLevel _activity = ActivityLevel.moderatelyActive;
  GoalType _goalType = GoalType.maintenance;

  /// Whether the user picked the goal themselves; until they do it follows
  /// the two weights ([_followWeights]).
  bool _goalTypeChosen = false;
  final _currentWeightController = TextEditingController();
  final _goalWeightController = TextEditingController();

  // Page 3 — Summary
  int _calculatedCalories = 2000;
  late final TextEditingController _calorieController;

  @override
  void initState() {
    super.initState();
    _calorieController = TextEditingController(text: '2000');
    _nameController.text = widget.firstName?.trim() ?? '';
    final dob = widget.dateOfBirth;
    if (dob != null) {
      final age = ageOn(dob, DateTime.now());
      // An account with no real date of birth (an old row) offers nothing.
      if (age >= UserSettingsLimits.minAge &&
          age <= UserSettingsLimits.maxAge) {
        _ageController.text = '$age';
      }
    }
    _currentWeightController.addListener(_followWeights);
    _goalWeightController.addListener(_followWeights);
  }

  /// A goal weight below the current one is weight loss, above it muscle
  /// gain. Only until the user picks a goal: it used to stay on Maintenance
  /// whatever the weights said, and the estimate with it.
  void _followWeights() {
    if (_goalTypeChosen) return;
    final current = UserSettingsLimits.parseWeight(
      _currentWeightController.text,
    );
    final goal = UserSettingsLimits.parseWeight(_goalWeightController.text);
    final derived =
        current == null || goal == null || goal == current
            ? GoalType.maintenance
            : (goal < current ? GoalType.weightLoss : GoalType.muscleGain);
    if (derived != _goalType) setState(() => _goalType = derived);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    _ageController.dispose();
    _heightController.dispose();
    _currentWeightController.dispose();
    _goalWeightController.dispose();
    _calorieController.dispose();
    super.dispose();
  }

  void _recalculate() {
    final age = int.tryParse(_ageController.text.trim()) ?? 0;
    final height =
        double.tryParse(_heightController.text.trim().replaceAll(',', '.')) ??
        0;
    final weight =
        double.tryParse(
          _currentWeightController.text.trim().replaceAll(',', '.'),
        ) ??
        70;
    final sex = _sex;
    if (age > 0 && height > 0 && sex != null) {
      final kcal = context.read<UserGoalsProvider>().calculateCalorieTarget(
        sex: sex,
        age: age,
        heightCm: height,
        weightKg: weight,
        activity: _activity,
        goal: _goalType,
      );
      setState(() => _calculatedCalories = kcal);
      _calorieController.text = kcal.toString();
    }
  }

  void _nextPage() {
    final l10n = AppLocalizations.of(context)!;
    if (_currentPage == 0) {
      if (_nameController.text.trim().isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.pleaseEnterAName)));
        return;
      }
      // The API's ranges, refused here with the range in the message: a
      // value it refuses would hold every setting on the phone
      // (UserSettingsLimits).
      final problem =
          UserSettingsLimits.ageError(_ageController.text, l10n) ??
          UserSettingsLimits.heightError(_heightController.text, l10n);
      if (problem != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(problem)));
        return;
      }
      if (_sex == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.pleaseSelectSex)));
        return;
      }
    }
    if (_currentPage == 1) {
      final problem =
          UserSettingsLimits.weightError(_currentWeightController.text, l10n) ??
          (_goalWeightController.text.trim().isEmpty
              ? null
              : UserSettingsLimits.weightError(
                _goalWeightController.text,
                l10n,
              ));
      if (problem != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(problem)));
        return;
      }
      _recalculate();
    }
    _pageController.nextPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  void _prevPage() {
    _pageController.previousPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  /// Leaves setup without filling it in. Recorded as complete so the app
  /// doesn't nag on every launch — goals remain editable in Settings.
  Future<void> _skip() async {
    await ProfileSetupPrefs.markComplete(widget.userId);
    if (!mounted) return;
    widget.onDone();
  }

  Future<void> _finish() async {
    final l10n = AppLocalizations.of(context)!;
    final calorieProblem = UserSettingsLimits.calorieGoalError(
      _calorieController.text,
      l10n,
    );
    if (calorieProblem != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(calorieProblem)));
      return;
    }
    setState(() => _isSaving = true);
    try {
      final db = context.read<AppDatabase>();
      final provider = context.read<UserGoalsProvider>();

      // Parsed the way the checks above read them. These were `tryParse`
      // without a decimal comma, so a German "82,5" kg was saved as the
      // 70.0 fallback, and a height of "182,5" as 170.
      final age = UserSettingsLimits.parseWhole(_ageController.text) ?? 25;
      final height =
          UserSettingsLimits.parseWeight(_heightController.text)?.round() ??
          170;
      final currentWeight =
          UserSettingsLimits.parseWeight(_currentWeightController.text) ?? 70.0;
      final goalWeight =
          UserSettingsLimits.parseWeight(_goalWeightController.text) ??
          currentWeight;
      final finalCalories =
          UserSettingsLimits.parseWhole(_calorieController.text) ??
          _calculatedCalories;

      await db.userSettingsDao.updateProfile(
        name: _nameController.text.trim(),
        age: age,
        heightCm: height,
        sex: _sex!.name,
        activityLevel: ActivityLevel.values.indexOf(_activity),
        goalType: GoalType.values.indexOf(_goalType),
        startingWeight: currentWeight,
        goalWeight: goalWeight,
      );

      await provider.saveCalorieGoal(finalCalories);

      // Queued for sync, not marked already-synced. The pre-auth version had
      // to keep this local because there was no account to attach it to; there
      // is one now, so the trainee's starting weight belongs on the server
      // like any other weigh-in.
      await db.weightRecordDao.addWeightRecord(
        WeightRecordCompanion.insert(
          date: DateTime.now(),
          weight: currentWeight,
          syncStatus: Value(SyncStatus.pending.index),
        ),
      );

      await ProfileSetupPrefs.markComplete(widget.userId);
      await provider.reload();

      if (!mounted) return;
      widget.onDone();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.failedToSaveProfile(e)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    final pages = Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _isSaving ? null : _skip,
                child: Text(l10n.profileSetupSkip),
              ),
            ),
            _ProfileSetupProgressBar(current: _currentPage, total: _totalPages),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _currentPage = i),
                children: [
                  _ProfilePage(
                    nameController: _nameController,
                    ageController: _ageController,
                    heightController: _heightController,
                    sex: _sex,
                    onSexChanged: (v) => setState(() => _sex = v),
                  ),
                  _GoalsPage(
                    activity: _activity,
                    onActivityChanged:
                        (v) => setState(
                          () => _activity = v ?? ActivityLevel.moderatelyActive,
                        ),
                    goalType: _goalType,
                    onGoalTypeChanged:
                        (v) => setState(() {
                          _goalType = v ?? _goalType;
                          _goalTypeChosen = true;
                        }),
                    currentWeightController: _currentWeightController,
                    goalWeightController: _goalWeightController,
                  ),
                  _SummaryPage(
                    calculatedCalories: _calculatedCalories,
                    calorieController: _calorieController,
                  ),
                ],
              ),
            ),
            _ProfileSetupNavButtons(
              currentPage: _currentPage,
              totalPages: _totalPages,
              isSaving: _isSaving,
              onNext: _nextPage,
              onBack: _prevPage,
              onFinish: _finish,
            ),
          ],
        ),
      ),
    );
    // Back steps back a page. It used to leave the setup, which dropped
    // everything typed so far and showed the screen under it (the login
    // screen, still signed in) instead of the previous page.
    return PopScope(
      canPop: _currentPage == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _prevPage();
      },
      child: pages,
    );
  }
}

// ── Progress bar ──────────────────────────────────────────────────────────────

class _ProfileSetupProgressBar extends StatelessWidget {
  final int current;
  final int total;

  const _ProfileSetupProgressBar({required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        children: List.generate(total, (i) {
          return Expanded(
            child: AnimatedContainer(
              duration: ForgeMotion.of(context, ForgeMotion.emphasis),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              height: 4,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                color:
                    i <= current
                        ? cs.primary
                        : cs.onSurface.withValues(alpha: 0.12),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ── Nav buttons ───────────────────────────────────────────────────────────────

class _ProfileSetupNavButtons extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final bool isSaving;
  final VoidCallback onNext;
  final VoidCallback onBack;
  final VoidCallback onFinish;

  const _ProfileSetupNavButtons({
    required this.currentPage,
    required this.totalPages,
    required this.isSaving,
    required this.onNext,
    required this.onBack,
    required this.onFinish,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isFirst = currentPage == 0;
    final isLast = currentPage == totalPages - 1;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Row(
        children: [
          if (!isFirst)
            OutlinedButton(
              onPressed: onBack,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                l10n.back,
                style: const TextStyle(
                  fontFamily: 'Exo 2',
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            const SizedBox.shrink(),
          const Spacer(),
          FilledButton(
            onPressed: isSaving ? null : (isLast ? onFinish : onNext),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child:
                isSaving
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                    : Text(
                      isLast ? l10n.onboardingGetStarted : l10n.next,
                      style: const TextStyle(
                        fontFamily: 'Exo 2',
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
          ),
        ],
      ),
    );
  }
}

// ── Page 1: Profile ───────────────────────────────────────────────────────────

class _ProfilePage extends StatelessWidget {
  final TextEditingController nameController;
  final TextEditingController ageController;
  final TextEditingController heightController;
  final Sex? sex;
  final ValueChanged<Sex?> onSexChanged;

  const _ProfilePage({
    required this.nameController,
    required this.ageController,
    required this.heightController,
    required this.sex,
    required this.onSexChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: FormPane(
        horizontalPadding: 24,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _OnboardingPageHeader(
              title: l10n.onboardingProfileTitle,
              subtitle: l10n.onboardingProfileSubtitle,
            ),
            const SizedBox(height: 24),
            TextField(
              controller: nameController,
              textCapitalization: TextCapitalization.words,
              decoration: onboardingFieldDecoration(context, l10n.nameLabel),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: ageController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: onboardingFieldDecoration(context, l10n.age),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: heightController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: onboardingFieldDecoration(context, l10n.heightCm),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<Sex>(
              value: sex,
              isExpanded: true,
              decoration: onboardingFieldDecoration(context, l10n.sex),
              items:
                  Sex.values
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(s.localized(context)),
                        ),
                      )
                      .toList(),
              onChanged: onSexChanged,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Page 2: Goals & Weight ────────────────────────────────────────────────────

class _GoalsPage extends StatelessWidget {
  final ActivityLevel activity;
  final ValueChanged<ActivityLevel?> onActivityChanged;
  final GoalType goalType;
  final ValueChanged<GoalType?> onGoalTypeChanged;
  final TextEditingController currentWeightController;
  final TextEditingController goalWeightController;

  const _GoalsPage({
    required this.activity,
    required this.onActivityChanged,
    required this.goalType,
    required this.onGoalTypeChanged,
    required this.currentWeightController,
    required this.goalWeightController,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: FormPane(
        horizontalPadding: 24,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _OnboardingPageHeader(
              title: l10n.onboardingGoalsTitle,
              subtitle: l10n.onboardingGoalsSubtitle,
            ),
            const SizedBox(height: 24),
            DropdownButtonFormField<ActivityLevel>(
              value: activity,
              isExpanded: true,
              decoration: onboardingFieldDecoration(context, l10n.activity),
              items:
                  ActivityLevel.values
                      .map(
                        (a) => DropdownMenuItem(
                          value: a,
                          child: Text(a.localized(context)),
                        ),
                      )
                      .toList(),
              onChanged: onActivityChanged,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<GoalType>(
              value: goalType,
              isExpanded: true,
              decoration: onboardingFieldDecoration(context, l10n.goal),
              items:
                  GoalType.values
                      .map(
                        (g) => DropdownMenuItem(
                          value: g,
                          child: Text(g.localized(context)),
                        ),
                      )
                      .toList(),
              onChanged: onGoalTypeChanged,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: currentWeightController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: onboardingFieldDecoration(
                context,
                '${l10n.currentWeight} (${l10n.kg})',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: goalWeightController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: onboardingFieldDecoration(
                context,
                '${l10n.goalWeight} (${l10n.kg})',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Page 3: Summary ───────────────────────────────────────────────────────────

class _SummaryPage extends StatelessWidget {
  final int calculatedCalories;
  final TextEditingController calorieController;

  const _SummaryPage({
    required this.calculatedCalories,
    required this.calorieController,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: FormPane(
        horizontalPadding: 24,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _OnboardingPageHeader(title: l10n.onboardingSummaryTitle),
            const SizedBox(height: 28),
            // Calorie highlight card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.primary.withValues(alpha: 0.20)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.local_fire_department,
                        color: cs.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          l10n.onboardingSummaryCaloriesLabel,
                          style: TextStyle(
                            fontFamily: 'Exo 2',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '$calculatedCalories kcal',
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontWeight: FontWeight.w800,
                      fontSize: 32,
                      color: cs.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Editable field — same pattern as Settings screen
            TextField(
              controller: calorieController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: onboardingFieldDecoration(
                context,
                l10n.dailyCalorieGoal,
              ),
            ),
            // A trainer's targets replace this goal until they clear them;
            // it is still saved, as the user's own for that day.
            if (context.watch<UserGoalsProvider>().targetsSetByTrainer) ...[
              const SizedBox(height: 8),
              Text(
                l10n.ownGoalUnderTrainerTargets,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              l10n.onboardingSummaryCaloriesLabel,
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 12,
                color: cs.onSurface.withValues(alpha: 0.45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Shared page header ────────────────────────────────────────────────────────

class _OnboardingPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _OnboardingPageHeader({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontFamily: 'Montserrat',
            fontWeight: FontWeight.w800,
            fontSize: 26,
            color: cs.onSurface,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 14,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
