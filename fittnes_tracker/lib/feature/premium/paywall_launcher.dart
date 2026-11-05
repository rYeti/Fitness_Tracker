import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/auth/presentation/providers/auth_provider.dart';
import 'package:ForgeForm/feature/premium/paywall_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Opens ForgeForm's custom-branded paywall for the premium entitlement.
/// Validates that a RevenueCat offering is actually configured first, so a
/// dashboard misconfiguration surfaces as a friendly message instead of a
/// blank/broken screen.
Future<void> openPaywall(BuildContext context) async {
  if (!AccessProvider.canPurchaseHere) return _showBuyInTheApp(context);
  final access = context.read<AccessProvider>();
  final offering = await access.getCurrentOffering();
  if (!context.mounted) return;
  if (offering == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.paywallNoPlans)),
    );
    return;
  }

  await Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const PaywallScreen()));
}

/// Where Pro is sold, for a platform that can't sell it (the web, desktop).
/// "No plans available" read as though Pro didn't exist.
Future<void> _showBuyInTheApp(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return showDialog<void>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: Text(l10n.paywallBuyInAppTitle),
          content: Text(l10n.paywallBuyInAppBody),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                restorePurchases(context);
              },
              child: Text(l10n.paywallRestorePurchases),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(MaterialLocalizations.of(context).okButtonLabel),
            ),
          ],
        ),
  );
}

/// Manually restores previously purchased entitlements onto this account
/// (e.g. reinstalled app, new device, or the store purchase didn't sync).
/// Shows a snackbar with the outcome. Where the store can't be asked, the server
/// asks RevenueCat instead, which heals a purchase whose webhook events were missed.
Future<void> restorePurchases(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final access = context.read<AccessProvider>();
  try {
    final bool isPremium;
    if (AccessProvider.canPurchaseHere) {
      isPremium = await access.restorePurchases();
    } else {
      final container = ProviderScope.containerOf(context);
      final serverBaseUrl = container.read(serverUrlProvider);
      final bearerToken = container.read(authProvider).user?.token ?? '';
      final asked = await access.recheckStoreOnServer(
        serverBaseUrl: serverBaseUrl,
        bearerToken: bearerToken,
      );
      if (!asked) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.restoreCouldNotCheck)),
        );
        return;
      }
      await access.refresh(
        serverBaseUrl: serverBaseUrl,
        bearerToken: bearerToken,
      );
      isPremium = access.hasPremiumAccess;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isPremium ? l10n.restoreComplete : l10n.noActivePurchasesFound),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.restoreFailed('$e'))));
  }
}
