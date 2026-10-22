import 'package:ForgeForm/l10n/app_localizations.dart';

/// The purchasable plans. Mirrors `LicenceTier` on the server.
///
/// [free] is an entry state, never a downgrade target — moving a full roster
/// onto it would hand the trainer those seats permanently, because going over
/// the limit blocks new invites rather than revoking existing clients.
enum LicenceTier { free, solo, pro, studio }

/// Mirrors `LicenceStatus`. Anything the server doesn't recognise arrives as
/// [pastDue] rather than being assumed healthy.
enum LicenceStatus { active, trialing, pastDue, canceled }

extension LicenceTierLabel on LicenceTier {
  /// Plan names are product nouns, so they read the same in every locale —
  /// but they still come from the catalogue so a translator can adapt one
  /// without a code change.
  String localizedLabel(AppLocalizations l10n) => switch (this) {
    LicenceTier.free => l10n.licenceTierFree,
    LicenceTier.solo => l10n.licenceTierSolo,
    LicenceTier.pro => l10n.licenceTierPro,
    LicenceTier.studio => l10n.licenceTierStudio,
  };

  /// The wire value the checkout endpoint expects.
  String get wireName => name;
}

extension LicenceStatusLabel on LicenceStatus {
  String localizedLabel(AppLocalizations l10n) => switch (this) {
    LicenceStatus.active => l10n.licenceStatusActive,
    LicenceStatus.trialing => l10n.licenceStatusTrialing,
    LicenceStatus.pastDue => l10n.licenceStatusPastDue,
    LicenceStatus.canceled => l10n.licenceStatusCanceled,
  };
}

/// What a paid tier costs, as its Stripe price says. Prices live only in
/// Stripe (`GET api/TrainerLicence/prices`), so a retune needs no release.
class PlanPrice {
  final LicenceTier tier;

  /// In the currency's minor unit (cents), as Stripe keeps it.
  final int unitAmount;
  final String currency;

  /// Stripe's billing interval: `day`, `week`, `month` or `year`.
  final String interval;
  final int intervalCount;

  const PlanPrice({
    required this.tier,
    required this.unitAmount,
    required this.currency,
    required this.interval,
    this.intervalCount = 1,
  });

  /// Null for a tier this build doesn't know.
  static PlanPrice? tryParse(Map<String, dynamic> json) {
    final tier = LicenceTier.values
        .where((t) => t.name == (json['tier'] as String?)?.toLowerCase())
        .firstOrNull;
    if (tier == null) return null;
    return PlanPrice(
      tier: tier,
      unitAmount: (json['unitAmount'] as num).toInt(),
      currency: json['currency'] as String,
      interval: json['interval'] as String,
      intervalCount: (json['intervalCount'] as num?)?.toInt() ?? 1,
    );
  }
}

/// A trainer's plan: how many clients it covers, and whether it grants Pro.
class TrainerLicence {
  final LicenceTier tier;
  final LicenceStatus status;

  /// Active clients plus outstanding invites. An unredeemed invite holds a seat
  /// because otherwise a trainer could mint codes indefinitely under the limit
  /// and blow past it the moment they were all redeemed.
  final int seatsUsed;
  final int seatLimit;

  /// Whether the console works at all: paid and current, trialing, or still
  /// inside the grace window after a lapse.
  final bool isEntitled;

  /// Whether this plan grants Pro to the trainer and their clients. Always
  /// false on the free tier, whatever its status.
  final bool grantsPro;

  /// Set only while lapsed but still in grace. The console shows a banner
  /// naming this date.
  final DateTime? graceEndsAt;

  final DateTime? currentPeriodEnd;
  final bool hasUsedTrial;

  /// Whether there's a Stripe customer behind this, and so whether "Manage
  /// billing" can open the portal.
  final bool hasBillingAccount;

  const TrainerLicence({
    required this.tier,
    required this.status,
    required this.seatsUsed,
    required this.seatLimit,
    required this.isEntitled,
    required this.grantsPro,
    this.graceEndsAt,
    this.currentPeriodEnd,
    this.hasUsedTrial = false,
    this.hasBillingAccount = false,
  });

  /// True when the roster already fills the plan and no new client can be
  /// invited. Reads `>=` rather than `==` because a trainer can legitimately
  /// sit *above* their limit: existing clients are never cut loose when a plan
  /// shrinks, so a downgrade leaves them over until relationships end.
  bool get isFull => seatsUsed >= seatLimit;

  bool get isOverLimit => seatsUsed > seatLimit;

  int get seatsRemaining => (seatLimit - seatsUsed).clamp(0, seatLimit);

  /// Lapsed and past grace: reads still work, writes don't.
  bool get isReadOnly => !isEntitled;

  /// Lapsed but still working, for now.
  bool get isInGrace => isEntitled && graceEndsAt != null;

  factory TrainerLicence.fromJson(Map<String, dynamic> json) {
    return TrainerLicence(
      tier: _tierFrom(json['tier'] as String?),
      status: _statusFrom(json['status'] as String?),
      seatsUsed: json['seatsUsed'] as int? ?? 0,
      seatLimit: json['seatLimit'] as int? ?? 0,
      isEntitled: json['isEntitled'] as bool? ?? false,
      grantsPro: json['grantsPro'] as bool? ?? false,
      graceEndsAt: _dateFrom(json['graceEndsAt']),
      currentPeriodEnd: _dateFrom(json['currentPeriodEnd']),
      hasUsedTrial: json['hasUsedTrial'] as bool? ?? false,
      hasBillingAccount: json['hasBillingAccount'] as bool? ?? false,
    );
  }

  static LicenceTier _tierFrom(String? raw) => switch (raw?.toLowerCase()) {
    'solo' => LicenceTier.solo,
    'pro' => LicenceTier.pro,
    'studio' => LicenceTier.studio,
    _ => LicenceTier.free,
  };

  // An unrecognised status must not read as healthy — that would keep handing
  // out Pro on a state we've never seen.
  static LicenceStatus _statusFrom(String? raw) => switch (raw?.toLowerCase()) {
    'active' => LicenceStatus.active,
    'trialing' => LicenceStatus.trialing,
    'canceled' || 'cancelled' => LicenceStatus.canceled,
    _ => LicenceStatus.pastDue,
  };

  static DateTime? _dateFrom(Object? raw) =>
      raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
}

/// One outstanding invite in the trainer's pending list.
class PendingInvite {
  final String id;
  final String inviteCode;
  final DateTime createdAt;
  final DateTime expiresAt;

  const PendingInvite({
    required this.id,
    required this.inviteCode,
    required this.createdAt,
    required this.expiresAt,
  });

  factory PendingInvite.fromJson(Map<String, dynamic> json) {
    return PendingInvite(
      id: json['id'] as String? ?? '',
      inviteCode: json['inviteCode'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      expiresAt:
          DateTime.tryParse(json['expiresAt'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}

/// Why an invite couldn't be minted or redeemed. Each case gets its own message
/// — telling a trainee their code is invalid when their trainer has simply run
/// out of seats sends them looking for the wrong problem.
enum InviteFailure {
  seatLimitReached,
  licenceLapsed,
  notATrainer,
  invalidCode,
  expiredCode,
  selfInvite,
  trainerAtSeatLimit,
  trainerNotEntitled,
  consentRequired,
  network,
}

/// The wording for each refusal, in the reader's language.
///
/// Lives here rather than in the repository because a repository has no
/// [BuildContext] and so no locale — it reports *which* refusal happened and
/// the UI decides how to say it.
extension InviteFailureMessage on InviteFailure {
  String localizedMessage(AppLocalizations l10n) => switch (this) {
    InviteFailure.seatLimitReached => l10n.inviteFailureSeatLimitReached,
    InviteFailure.licenceLapsed => l10n.inviteFailureLicenceLapsed,
    InviteFailure.notATrainer => l10n.inviteFailureNotATrainer,
    InviteFailure.invalidCode => l10n.inviteFailureInvalidCode,
    InviteFailure.expiredCode => l10n.inviteFailureExpiredCode,
    InviteFailure.selfInvite => l10n.inviteFailureSelfInvite,
    InviteFailure.trainerAtSeatLimit => l10n.inviteFailureTrainerAtSeatLimit,
    InviteFailure.trainerNotEntitled => l10n.inviteFailureTrainerNotEntitled,
    InviteFailure.consentRequired => l10n.inviteFailureConsentRequired,
    InviteFailure.network => l10n.inviteFailureNetwork,
  };
}

class InviteException implements Exception {
  final InviteFailure failure;

  /// The server's own explanation, when it sent one.
  ///
  /// **Diagnostic only — never shown to a user.** It arrives in whatever
  /// language the API speaks (English), and the API has no localization: it
  /// reports *which* refusal happened via a machine-readable `error` code and
  /// the UI decides how to say it. This used to win over the local wording,
  /// which handed a German trainer an English sentence and left every
  /// `inviteFailure*` string unreachable.
  final String? serverMessage;

  /// Seats consumed and covered, when the refusal was [InviteFailure.seatLimitReached].
  ///
  /// The server's prose was genuinely more specific than the client's for this
  /// one case ("Your plan covers 10 clients and all of them are in use"), but
  /// that specificity is *data*, not wording — the API sends both numbers as
  /// their own fields. Carrying them lets the localized string be just as
  /// specific in any language.
  final int? seatsUsed;
  final int? seatLimit;

  const InviteException(
    this.failure, [
    this.serverMessage,
    this.seatsUsed,
    this.seatLimit,
  ]);

  /// What to show the user, in their language.
  String message(AppLocalizations l10n) {
    if (failure == InviteFailure.seatLimitReached &&
        seatsUsed != null &&
        seatLimit != null) {
      return l10n.inviteFailureSeatLimitReachedDetailed(seatsUsed!, seatLimit!);
    }
    return failure.localizedMessage(l10n);
  }

  @override
  String toString() => serverMessage ?? failure.name;
}
