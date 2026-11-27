import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/trainer_console_home.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/trainer_console_shell.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Role guard for the Trainer Console.
///
/// The console reads and writes other people's training data, so it is only
/// ever shown to a user the server confirms is a trainer
/// (`AccessProvider.isTrainer`, populated from `api/TrainerClient/status`).
///
/// This is a *UX* guard, not a security boundary — every Trainer Console
/// endpoint independently re-checks the caller against an Active
/// TrainerClient relationship (see the console services in FitTracker.Api). Rendering the
/// console for a non-trainer would produce empty screens and 401s, not a data
/// leak; the guard exists so they get an explanation instead.
class TrainerConsoleGate extends StatelessWidget {
  /// Shown when the signed-in user isn't a trainer. On web this is the
  /// trainee app, so a client visiting the same URL still lands somewhere
  /// useful; pushed as a route it's null and the user gets an explanation.
  final Widget? fallback;

  /// Passed to the console so web trainers can switch to the trainee app.
  final VoidCallback? onExitConsole;

  /// Injection seam for tests, matching the console's own screens.
  final TrainerConsoleRepository? repository;

  /// Injection seam for tests. Passed straight through to the console, which
  /// owns the licence provider for its seat affordances.
  final TrainerLicenceProvider? licenceProvider;

  /// Which section the console opens on.
  ///
  /// TrainerConsoleHome has always accepted this; the gate simply dropped it, so
  /// every entry point landed on the dashboard. A tapped chat notification needs
  /// Messages, which is what made the omission visible.
  final TrainerConsoleRoute initialRoute;

  /// Forwarded to [TrainerConsoleHome.initialClientId].
  final String? initialClientId;

  /// Forwarded to [TrainerConsoleHome.syncUrl] — see its doc comment. False
  /// by default: a gate reached by pushing a route (Settings, a notification
  /// tap) must never let switching sections rewrite the address bar out from
  /// under the page it was pushed on top of.
  final bool syncUrl;

  const TrainerConsoleGate({
    super.key,
    this.fallback,
    this.onExitConsole,
    this.initialRoute = TrainerConsoleRoute.dashboard,
    this.initialClientId,
    this.repository,
    this.licenceProvider,
    this.syncUrl = false,
  });

  @override
  Widget build(BuildContext context) {
    final access = context.watch<AccessProvider>();
    final l10n = AppLocalizations.of(context)!;

    // Wait until the role has actually been *answered* for this account, not
    // merely defaulted. initialize() restores the cached flags and notifies
    // before the network re-check, so `initialized` alone says nothing about
    // whether anyone has asked — and on a first sign-in (registration, or a new
    // account on a device someone else used) there is no cached answer, so
    // `isTrainer` reads false until `api/TrainerClient/status` lands. Taking the
    // non-trainer branch there sent a brand-new trainer to the trainee app.
    //
    // A cached answer for the same user counts, so a returning trainee never
    // waits on the network to see their own app. See AccessProvider.roleKnown.
    if (!access.initialized || !access.roleKnown) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (access.isTrainer) {
      return TrainerConsoleHome(
        onExitConsole: onExitConsole,
        repository: repository,
        licenceProvider: licenceProvider,
        initialRoute: initialRoute,
        initialClientId: initialClientId,
        syncUrl: syncUrl,
      );
    }
    if (fallback != null) return fallback!;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.trainerConsole)),
      body: SafeArea(
        child: EmptyStateView(
          icon: Icons.lock_outline_rounded,
          title: l10n.trainerAccessOnly,
          message: l10n.trainerAccessOnlyBody,
        ),
      ),
    );
  }
}
