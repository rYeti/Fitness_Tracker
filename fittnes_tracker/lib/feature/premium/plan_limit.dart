import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/premium/paywall_launcher.dart';

/// A free account keeps one plan of its own. A plan a trainer gave it isn't one
/// it chose to make, so [ownPlans] counts only `!assignedByTrainer`.
/// The one place the rule is written (docs/gym-tab-and-plan-limit-fixes.md).
bool freePlanLimitReached({required bool hasPremium, required int ownPlans}) =>
    !hasPremium && ownPlans >= 1;

/// Asked by every button that makes a plan, before it opens anything: true when
/// the user may make one, otherwise the paywall is shown and the answer is false.
/// Counts from the database, so it holds on a screen that has loaded no plans.
Future<bool> mayCreatePlan(BuildContext context) async {
  final hasPremium = context.read<AccessProvider>().hasPremiumAccess;
  final plans =
      hasPremium
          ? const <WorkoutPlanTableData>[]
          : await sl<AppDatabase>().workoutPlanDao.getAllPlans();
  final ownPlans = plans.where((p) => !p.assignedByTrainer).length;
  if (!freePlanLimitReached(hasPremium: hasPremium, ownPlans: ownPlans)) {
    return true;
  }
  if (context.mounted) await openPaywall(context);
  return false;
}
