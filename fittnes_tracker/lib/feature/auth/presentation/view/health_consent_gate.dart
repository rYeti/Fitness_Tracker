import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Provider;
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/widgets/consent_checkbox.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/core/widgets/form_pane.dart';
import 'package:ForgeForm/feature/auth/presentation/providers/auth_provider.dart';
import 'package:ForgeForm/feature/auth/presentation/sign_out.dart';
import 'package:ForgeForm/feature/auth/presentation/view/login_screen.dart'
    as auth_login;
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Asks an account that never gave it for explicit consent to the processing of
/// its health data (Art. 9(2)(a) GDPR), once, before the app goes on.
///
/// New accounts give it at registration. This is for the ones made before that
/// existed. The question comes from the server (`healthConsentRequired` on the
/// status answer the app already fetches at every start), not from a flag kept on
/// the device, so reinstalling or a second phone can't skip it and answering it
/// once is enough everywhere.
///
/// Waits for [AccessProvider.roleResolved] like `ProfileSetupGate`, and shows
/// [child] until the server says to ask: an account that has consented never sees
/// a spinner or a swapped subtree, which is what `docs/mobile-data-usage.md` §10
/// requires of a gate.
class HealthConsentGate extends ConsumerWidget {
  final Widget child;

  /// Injectable for tests; the real ones call the API and the sign-out flow.
  final Future<bool> Function()? record;

  const HealthConsentGate({super.key, required this.child, this.record});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = context.watch<AccessProvider>();
    if (!access.roleResolved || !access.healthConsentRequired) return child;

    return HealthConsentScreen(
      onAgree: () async {
        final saved =
            await (record ??
                ref.read(authProvider.notifier).recordHealthConsent)();
        if (saved) access.healthConsentGiven();
        return saved;
      },
      onSignOut: () async {
        final signedOut = await confirmAndSignOut(context, ref);
        if (signedOut && context.mounted) {
          await Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute<void>(
              builder: (_) => const auth_login.LoginScreen(),
            ),
            (_) => false,
          );
        }
      },
    );
  }
}

class HealthConsentScreen extends StatefulWidget {
  /// Saves the consent; false if it could not be saved.
  final Future<bool> Function() onAgree;
  final Future<void> Function() onSignOut;

  const HealthConsentScreen({
    super.key,
    required this.onAgree,
    required this.onSignOut,
  });

  @override
  State<HealthConsentScreen> createState() => _HealthConsentScreenState();
}

class _HealthConsentScreenState extends State<HealthConsentScreen> {
  bool _checked = false;
  bool _saving = false;
  bool _failed = false;

  Future<void> _agree() async {
    // Guarded before the first await: a second tap must not post twice.
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    final saved = await widget.onAgree();
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failed = !saved;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: ForgeAppBar(
        title: l10n.healthConsentGateTitle,
        automaticallyImplyLeading: false,
      ),
      body: FormPane(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Text(
                l10n.healthConsentGateBody,
                style: TextStyle(
                  fontFamily: 'Exo 2',
                  fontSize: 14,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              ConsentCheckbox(
                value: _checked,
                onChanged: (v) => setState(() => _checked = v),
                label: l10n.healthConsentCheckbox,
              ),
              if (_failed) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.healthConsentSaveFailed,
                    style: TextStyle(
                      fontFamily: 'Exo 2',
                      fontSize: 13,
                      color: colors.error,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _checked && !_saving ? _agree : null,
                  child:
                      _saving
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                          : Text(l10n.healthConsentAgree),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _saving ? null : widget.onSignOut,
                child: Text(l10n.signOut),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
