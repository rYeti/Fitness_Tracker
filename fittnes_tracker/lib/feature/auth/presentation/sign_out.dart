import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:ForgeForm/core/sync/push_pending.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/sync/sync_lease.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/core/network/server_config.dart';
import 'package:ForgeForm/core/services/notification_service.dart';
import 'package:ForgeForm/feature/auth/data/models/auth_response_model.dart';
import 'package:ForgeForm/feature/auth/presentation/providers/auth_provider.dart';
import 'package:ForgeForm/feature/chat/data/attachment_store.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';
import 'package:ForgeForm/feature/check_in/presentation/check_in_provider.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Provider;
import 'package:provider/provider.dart' hide Consumer;
import 'package:shared_preferences/shared_preferences.dart';

/// Confirms and performs a sign-out, clearing this device's copy of the account.
///
/// Returns `true` if the user signed out, `false` if they cancelled. Navigation
/// is the caller's business — this only tears the session down.
///
/// ## Why the wipe happens here and not at the next login
///
/// The local database used to survive sign-out and be cleared on the *next*
/// login, but only when the username differed from `last_logged_in_user`. That
/// left one account's rows sitting on disk under the next account's bearer
/// token, and a sync firing in that window pushes the wrong person's workouts
/// into the wrong person's account. Clearing on the way out closes most of that
/// window. The login-time check stays as a backstop for the paths that never
/// reach this function — a refresh-token expiry, or a crash mid-sign-out.
///
/// ## Why it asks first
///
/// Clearing is unrecoverable for anything still pending. For a `pendingDelete`
/// row it is worse than losing an edit: the row is the *only* record that the
/// user deleted something, so discarding it silently resurrects whatever they
/// removed the next time the account is pulled down. We try to push first, and
/// if anything is still outstanding we say how much and let the user decide.
Future<bool> confirmAndSignOut(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context)!;
  final access = context.read<AccessProvider>();
  final goals = context.read<UserGoalsProvider>();
  final demos = context.read<ClientDemoProvider?>();
  final checkIn = context.read<CheckInProvider>();
  final db = sl<AppDatabase>();

  final confirmed = await showDialog<bool>(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: Text(l10n.signOut),
          content: Text(l10n.signOutConfirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                l10n.signOut,
                style: TextStyle(color: Theme.of(ctx).colorScheme.error),
              ),
            ),
          ],
        ),
  );
  if (confirmed != true || !context.mounted) return false;

  // Best effort: get pending work to the server while we still hold a token.
  // A failure here is not fatal — it just means the warning below has something
  // to report.
  if (await db.countUnsyncedChanges() > 0) {
    // The re-count afterwards tells the user whether it worked.
    await pushPendingChanges();
  }

  final remaining = await db.countUnsyncedChanges();
  if (remaining > 0) {
    if (!context.mounted) return false;
    final discard = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(l10n.signOutUnsyncedTitle),
            content: Text(l10n.signOutUnsyncedBody(remaining)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  l10n.signOutAnyway,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            ],
          ),
    );
    if (discard != true) return false;
  }

  await access.reset();
  // Also disarms the weekly check-in reminders: they belong to this account.
  await checkIn.reset();
  await disarmPlanEndReminder();
  await ref.read(authProvider.notifier).logout();
  await clearAccountFromDevice(db, goals: goals, demos: demos);
  return true;
}

/// Empties this device of the account that is leaving: its rows, its
/// per-account preferences, its decrypted chat media and its trainer's demo
/// videos. Sign-out and account deletion both end here — deletion used to
/// skip it, leaving a deleted account's health data and photos on the phone
/// for whoever signed in next (docs/security-client-data-hygiene.md).
Future<void> clearAccountFromDevice(
  AppDatabase db, {
  required UserGoalsProvider goals,
  ClientDemoProvider? demos,
  AttachmentStore? attachments,
}) async {
  // Not under a sync that is still running — here or in the background
  // isolate — which would go on writing the previous account's rows into a
  // database being emptied beneath it. If one holds on past the wait, the
  // user asked to leave and the data goes regardless.
  await SyncService.whenIdle();
  final cleared = await SyncLease.run(db, (_) async {
    await db.clearAllUserData();
    return true;
  });
  if (cleared == null) await db.clearAllUserData();
  await clearPerAccountPrefs();
  // The identity key deliberately survives sign-out (docs/chat-encryption.md
  // §8); a library of somebody's progress photos and form-check videos must
  // not — see docs/chat-attachments.md §C.4.
  await (attachments ?? AttachmentStore()).clearAll();
  // The previous trainer's demo list and videos: not the next account's to see.
  await demos?.clear(wipeFiles: true);
  await goals.reload();
}

/// The preference naming the account this device last held, by its server id.
///
/// The username (`last_logged_in_user`, still written for builds that read it)
/// is not an identity: a deleted account frees its username, and whoever
/// registers it next is a different person. See
/// docs/security-client-data-hygiene.md.
const lastUserIdPrefsKey = 'last_logged_in_user_id';

/// Whether [user] is a different account from the one this device last held,
/// so the login-time backstop must empty the database before going on.
///
/// Compared by server id. A device that has only ever recorded a username
/// (every build before this one) falls back to it, once: wiping on the missing
/// id instead would cost the pending edits of a user whose sign-in merely
/// expired.
bool isDifferentAccount(SharedPreferences prefs, AuthResponseModel user) {
  final lastId = prefs.getString(lastUserIdPrefsKey);
  if (lastId != null && lastId.isNotEmpty && user.id.isNotEmpty) {
    return lastId != user.id;
  }
  final lastName = prefs.getString('last_logged_in_user');
  return lastName != null && lastName != user.username;
}

/// Records [user] as the account this device holds, for [isDifferentAccount].
Future<void> rememberAccount(
  SharedPreferences prefs,
  AuthResponseModel user,
) async {
  await prefs.setString('last_logged_in_user', user.username);
  // Empty only for a session restored from a cache older than the id; the
  // next sign-in records it.
  if (user.id.isNotEmpty) {
    await prefs.setString(lastUserIdPrefsKey, user.id);
  }
}

/// Removes the SharedPreferences entries that belong to one account rather than
/// to the device, so the next person to sign in does not inherit them.
///
/// The sync timestamps matter most: leaving them behind makes the next account's
/// first launch believe it is already up to date and skip the pull that would
/// fetch its data.
Future<void> clearPerAccountPrefs() async {
  final prefs = await SharedPreferences.getInstance();
  await Future.wait([
    prefs.remove('meal_templates'),
    prefs.remove(MealTemplateDao.deletedStorageKey),
    prefs.remove('last_sync_timestamp'),
    prefs.remove(lastPullPrefsKey),
    // A half-finished session belonging to the previous account, which the home
    // screen otherwise reads on launch and jumps straight to.
    prefs.remove('active_workout_scheduled_id'),
    prefs.remove('active_workout_scheduled_date'),
    prefs.remove('active_workout_exercise_index'),
    prefs.remove('active_workout_set_index'),
  ]);
}

/// The plan-is-ending reminder belongs to the account that is leaving, like the
/// check-in reminders. A reminder that can't be disarmed must not keep anyone signed in.
Future<void> disarmPlanEndReminder() async {
  try {
    await sl<NotificationService>().cancelPlanEndReminder();
  } catch (_) {
    // Nothing armed, or the plugin isn't available: there is nothing to disarm.
  }
}
