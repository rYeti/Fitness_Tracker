import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_licence.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/invite_client_sheet.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/licence_banner.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/seat_meter.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The trainer's plan: what it covers, how full it is, and how to change it.
class LicenceScreen extends StatefulWidget {
  final TrainerLicenceProvider? provider;

  const LicenceScreen({super.key, this.provider});

  @override
  State<LicenceScreen> createState() => _LicenceScreenState();
}

class _LicenceScreenState extends State<LicenceScreen> {
  late final TrainerLicenceProvider _provider;
  late final bool _ownsProvider;

  @override
  void initState() {
    super.initState();
    _ownsProvider = widget.provider == null;
    _provider = widget.provider ?? TrainerLicenceProvider();
    _provider.load();
    _provider.loadPrices();
  }

  @override
  void dispose() {
    if (_ownsProvider) _provider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ChangeNotifierProvider<TrainerLicenceProvider>.value(
      value: _provider,
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.yourPlan)),
        body: Consumer<TrainerLicenceProvider>(
          builder: (context, provider, _) {
            if (provider.isLoading) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: LoadingSkeleton(
                  rows: 3,
                  rowHeight: 96,
                  semanticsLabel: l10n.licenceLoadingLabel,
                ),
              );
            }

            if (provider.error != null) {
              return ErrorStateView(
                message: provider.error!.localizedMessage(l10n),
                onRetry: provider.load,
              );
            }

            // Only a trainer account can reach this screen, so a null licence
            // here means the server says this isn't one. There is deliberately
            // no action: reloading used to be what provisioned a licence, and a
            // button that silently made you a trainer is the bug being fixed.
            final licence = provider.licence;
            if (licence == null) {
              return EmptyStateView(
                icon: Icons.lock_outline_rounded,
                title: l10n.trainerAccessOnly,
                message: l10n.trainerAccessOnlyBody,
              );
            }

            return _LicenceBody(licence: licence, provider: provider);
          },
        ),
      ),
    );
  }
}

class _LicenceBody extends StatelessWidget {
  final TrainerLicence licence;
  final TrainerLicenceProvider provider;

  const _LicenceBody({required this.licence, required this.provider});

  @override
  Widget build(BuildContext context) {
    final isDesktop = Breakpoints.isDesktop(context);
    final l10n = AppLocalizations.of(context)!;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 32 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (LicenceBanner.isWarranted(licence)) ...[
                LicenceBanner(
                  licence: licence,
                  onManage: () => _openBilling(context),
                ),
                const SizedBox(height: 24),
              ],
              _PlanCard(licence: licence, provider: provider),
              const SizedBox(height: 24),
              SectionTitle(title: l10n.clientsHeading),
              AppCard(
                padding: const EdgeInsets.all(24),
                radius: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SeatMeter(licence: licence),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: () => InviteClientSheet.show(context),
                        icon: const Icon(Icons.person_add_outlined, size: 18),
                        label: Text(l10n.inviteAClient),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SectionTitle(title: l10n.changePlan),
              for (final tier in const [
                LicenceTier.solo,
                LicenceTier.pro,
                LicenceTier.studio,
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _TierRow(
                    tier: tier,
                    price: provider.prices[tier],
                    current: licence.tier,
                    onSelect: () => _startCheckout(context, tier),
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                l10n.planLadderFootnote(
                  licence.tier == LicenceTier.free ? licence.seatLimit : 3,
                ),
                style: TextStyle(
                  fontFamily: 'Exo 2',
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startCheckout(BuildContext context, LicenceTier tier) async {
    final url = await provider.startCheckout(tier);
    if (url != null && context.mounted) await _open(url);
  }

  Future<void> _openBilling(BuildContext context) async {
    final url = await provider.openBillingPortal();
    if (url != null && context.mounted) await _open(url);
  }
}

/// Checkout and the billing portal are hosted by Stripe, so both are a
/// redirect out of the app rather than an in-app flow.
Future<void> _open(String url) async {
  await launchUrl(
    Uri.parse(url),
    // On web this replaces the tab, which is what Checkout expects; elsewhere
    // it hands off to the system browser so the payment sheet is trusted
    // chrome rather than an embedded webview.
    mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
    webOnlyWindowName: kIsWeb ? '_self' : null,
  );
}

class _PlanCard extends StatelessWidget {
  final TrainerLicence licence;
  final TrainerLicenceProvider provider;

  const _PlanCard({required this.licence, required this.provider});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    return AppCard(
      padding: const EdgeInsets.all(24),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.tierPlanTitle(licence.tier.localizedLabel(l10n)),
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                    color: colors.onSurface,
                  ),
                ),
              ),
              _StatusPill(licence: licence),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                licence.grantsPro ? Icons.check_circle_outline : Icons.remove_circle_outline,
                size: 18,
                color: licence.grantsPro
                    ? ForgeColors.statusOk
                    : colors.onSurface.withValues(alpha: 0.5),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  licence.grantsPro
                      ? l10n.proIncluded
                      : l10n.proNotIncluded,
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontSize: 13,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Demo videos come with exactly the plans that grant Pro: a paid
          // tier that is current. Said here, where a trainer weighing an
          // upgrade looks, so a feature that is invisible on Free is not also
          // unmentioned.
          Row(
            children: [
              Icon(
                licence.grantsPro ? Icons.check_circle_outline : Icons.remove_circle_outline,
                size: 18,
                color: licence.grantsPro
                    ? ForgeColors.statusOk
                    : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  licence.grantsPro ? l10n.demoVideosIncluded : l10n.demoVideosNotIncluded,
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontSize: 13,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
          if (licence.hasBillingAccount) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 44,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final url = await provider.openBillingPortal();
                  if (url != null) await _open(url);
                },
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: Text(l10n.manageBilling),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final TrainerLicence licence;

  const _StatusPill({required this.licence});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tone = switch (licence.status) {
      LicenceStatus.active => ForgeColors.statusOk,
      LicenceStatus.trialing => ForgeColors.forgeOrange,
      LicenceStatus.pastDue => ForgeColors.statusWarn,
      LicenceStatus.canceled => ForgeColors.statusBad,
    };
    final label = licence.status.localizedLabel(l10n);

    return Semantics(
      label: l10n.statusLabel(label),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: tone.withValues(alpha: 0.5)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: 'Exo 2',
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _TierRow extends StatelessWidget {
  final LicenceTier tier;
  final PlanPrice? price;
  final LicenceTier current;
  final VoidCallback onSelect;

  const _TierRow({
    required this.tier,
    required this.price,
    required this.current,
    required this.onSelect,
  });

  /// Seat counts mirror LicencePlanCatalog on the server. Prices deliberately
  /// aren't here — they live in Stripe, so the ladder can be retuned without a
  /// release, and arrive as [price].
  static const _seats = {
    LicenceTier.solo: 10,
    LicenceTier.pro: 30,
    LicenceTier.studio: 200,
  };

  @override
  Widget build(BuildContext context) {
    final isCurrent = tier == current;
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final priceLabel = _priceLabel(price, l10n, DisplayFormat.of(context));

    return AppCard(
      onTap: isCurrent ? null : onSelect,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tier.localizedLabel(l10n),
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.tierSeatsAndPro(_seats[tier] ?? 0),
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontSize: 12,
                    color: colors.onSurface.withValues(alpha: 0.7),
                  ),
                ),
                if (priceLabel != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    priceLabel,
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: colors.onSurface,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (isCurrent)
            Text(
              l10n.planCurrent,
              style: const TextStyle(
                fontFamily: 'Exo 2',
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: ForgeColors.statusOk,
              ),
            )
          else
            const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

/// "€19.00 / month", or null when there is no price or its period is one the
/// paywall's strings can't say — a price is never shown without its period.
String? _priceLabel(PlanPrice? price, AppLocalizations l10n, DisplayFormat format) {
  if (price == null) return null;
  final amount = format.money(price.unitAmount, price.currency);
  return switch ((price.interval, price.intervalCount)) {
    ('month', 1) => l10n.paywallPricePerMonth(amount),
    ('month', final count) => l10n.paywallPricePerMonths(amount, count),
    ('year', 1) => l10n.paywallPricePerYear(amount),
    ('week', 1) => l10n.paywallPricePerWeek(amount),
    _ => null,
  };
}
