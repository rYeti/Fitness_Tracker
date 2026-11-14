import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Provider;
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/network/server_config.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/feature/auth/data/models/auth_failure.dart';
import 'package:ForgeForm/feature/auth/presentation/providers/auth_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/licence_banner.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// "Confirm your email address", with a resend action, while the server says
/// the account's address is unconfirmed (issue #200,
/// docs/email-confirmation-and-app-links.md §1).
///
/// The rule is gentle: nothing is refused meanwhile, so this only asks. It
/// reads [AccessProvider.emailUnconfirmed], which comes from the status answer
/// the app fetches on every start, never from the login response (a restored
/// session skips that). The address is usually confirmed in a browser, so
/// while it shows, coming back to the app reads the status answer again and
/// the banner goes once the server says so. Dismissible for this visit; it
/// comes back on the next start until the address is confirmed. Draws
/// nothing, and takes no space, otherwise.
class EmailConfirmationNotice extends StatefulWidget {
  /// Injectable for tests; the real one calls the API.
  final Future<EmailConfirmationResend> Function()? resend;

  /// Injectable for tests; the real one reads the status answer again.
  final Future<void> Function()? recheck;

  /// Space around the banner when it shows, so a caller's layout doesn't keep
  /// a gap for a banner that isn't there.
  final EdgeInsets padding;

  const EmailConfirmationNotice({
    super.key,
    this.resend,
    this.recheck,
    this.padding = const EdgeInsets.only(bottom: 8),
  });

  @override
  State<EmailConfirmationNotice> createState() =>
      _EmailConfirmationNoticeState();
}

class _EmailConfirmationNoticeState extends State<EmailConfirmationNotice>
    with WidgetsBindingObserver {
  bool _dismissed = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Only while unconfirmed: a confirmed account costs no request.
    if (state != AppLifecycleState.resumed) return;
    final access = context.read<AccessProvider>();
    if (!access.emailUnconfirmed) return;
    unawaited((widget.recheck ?? () => _recheck(access))());
  }

  static Future<void> _recheck(AccessProvider access) async {
    final token = await SecureTokenStorage.getToken();
    if (token == null) return;
    await access.recheckStatus(
      serverBaseUrl: serverUrlDefault,
      bearerToken: token,
    );
  }

  Future<void> _resend() async {
    // Guarded before the first await: a double tap must send one mail.
    if (_sending) return;
    _sending = true;
    final access = context.read<AccessProvider>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = AppLocalizations.of(context)!;
    try {
      final outcome =
          await (widget.resend ??
              ProviderScope.containerOf(
                context,
                listen: false,
              ).read(authProvider.notifier).resendEmailConfirmation)();
      if (outcome == EmailConfirmationResend.alreadyConfirmed) {
        access.emailConfirmed();
      }
      final message = outcome.localizedMessage(l10n);
      if (message != null) {
        messenger?.showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      _sending = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = context.watch<AccessProvider>();
    if (_dismissed || !access.emailUnconfirmed) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: widget.padding,
      child: Row(
        children: [
          Expanded(
            child: ConsoleBanner(
              icon: Icons.mark_email_unread_outlined,
              tone: StatusTone.warn,
              message: l10n.emailConfirmationBanner,
              actionLabel: l10n.emailConfirmationResend,
              onAction: _resend,
              stackAction: true,
            ),
          ),
          IconButton(
            tooltip: l10n.dismiss,
            onPressed: () => setState(() => _dismissed = true),
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
    );
  }
}
