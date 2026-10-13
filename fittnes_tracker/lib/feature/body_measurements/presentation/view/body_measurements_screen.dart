import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/core/measurements/body_measurement_limits.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/content_pane.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/feature/body_measurements/presentation/providers/body_measurement_provider.dart';
import 'package:ForgeForm/feature/body_measurements/presentation/widgets/add_edit_measurement_dialog.dart';
import 'package:ForgeForm/core/measurements/measure_label.dart';
import 'package:ForgeForm/feature/body_measurements/presentation/widgets/measurement_chart.dart';
import 'package:ForgeForm/feature/premium/premium_gate.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Reached from the weight screen. Newest first, a chart for one chosen
/// measure, and the latest value of each with its change since the first.
///
/// Adding is Premium and is the only thing that is: what the user already
/// recorded stays readable, editable, deletable and exportable, because the
/// data is theirs (see the comment above `PaywallScreen._features`). The server
/// never refuses a write for it either, so a lapsed subscription cannot wedge
/// the sync. `docs/trainer-body-measurements.md`.
class BodyMeasurementsScreen extends StatelessWidget {
  const BodyMeasurementsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (context) =>
              BodyMeasurementProvider(Provider.of<AppDatabase>(context, listen: false)),
      child: const _Screen(),
    );
  }
}

class _Screen extends StatelessWidget {
  const _Screen();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<BodyMeasurementProvider>();

    return Scaffold(
      appBar: ForgeAppBar(title: l10n.bodyMeasurements),
      body: ContentPane(child: _body(context, provider, l10n)),
      floatingActionButton: _AddGate(
        unlocked: FloatingActionButton(
          tooltip: l10n.addMeasurement,
          onPressed: () => _openDialog(context, provider),
          child: const Icon(Icons.add),
        ),
        locked: FloatingActionButton(
          tooltip: l10n.measurementsPremiumTooltip,
          onPressed: null,
          child: const Icon(Icons.lock_outline),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    BodyMeasurementProvider provider,
    AppLocalizations l10n,
  ) {
    // The four states, in the order they can occur. The error comes before
    // the empty check: a failed read must not say "you have never measured".
    if (provider.isLoading) {
      return LoadingSkeleton(rows: 4, semanticsLabel: l10n.consoleLoading);
    }
    if (provider.hasError) {
      return ErrorStateView(
        message: l10n.couldNotLoadBody,
        onRetry: provider.retry,
      );
    }
    if (provider.records.isEmpty) {
      final premium = context.watch<AccessProvider>().hasPremiumAccess;
      return EmptyStateView(
        icon: Icons.straighten,
        title: l10n.measurementsEmptyTitle,
        message:
            premium ? l10n.measurementsEmptyBody : l10n.measurementsEmptyLockedBody,
        action: _AddGate(
          showLockBadge: false,
          unlocked: FilledButton.icon(
            onPressed: () => _openDialog(context, provider),
            icon: const Icon(Icons.add),
            label: Text(l10n.addMeasurement),
          ),
          locked: FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.lock_outline),
            label: Text(l10n.addMeasurement),
          ),
        ),
      );
    }

    return ListView(
      // Room for the FAB under the last row.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        _LatestCard(provider: provider),
        const SizedBox(height: 16),
        _ChartCard(provider: provider),
        const SizedBox(height: 16),
        for (final record in provider.records) ...[
          _EntryRow(
            record: record,
            onEdit: () => _openDialog(context, provider, record: record),
            onDelete: () => _confirmDelete(context, provider, record),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  static void _openDialog(
    BuildContext context,
    BodyMeasurementProvider provider, {
    BodyMeasurementRecordData? record,
  }) {
    showDialog<void>(
      context: context,
      builder:
          (_) => AddEditMeasurementDialog(provider: provider, record: record),
    );
  }

  static void _confirmDelete(
    BuildContext context,
    BodyMeasurementProvider provider,
    BodyMeasurementRecordData record,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    showDialog<void>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            title: Text(
              l10n.deleteMeasurement,
              style: TextStyle(
                fontFamily: 'Montserrat',
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: colors.onSurface,
              ),
            ),
            content: Text(
              '${DisplayFormat.of(context).longDate(record.date)}\n'
              '${l10n.deleteMeasurementConfirm}',
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 14,
                color: colors.onSurfaceVariant,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                style: TextButton.styleFrom(
                  foregroundColor: colors.onSurfaceVariant,
                  minimumSize: const Size(44, 44),
                ),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () {
                  provider.delete(record.id);
                  Navigator.pop(ctx);
                },
                style: TextButton.styleFrom(
                  foregroundColor: ForgeColors.statusBadFor(
                    Theme.of(context).brightness,
                  ),
                  minimumSize: const Size(44, 44),
                ),
                child: Text(l10n.delete),
              ),
            ],
          ),
    );
  }
}

/// The add action behind [PremiumGate]: [unlocked] for a user with Premium,
/// [locked] — dimmed, and opening the paywall when tapped — for everyone else.
class _AddGate extends StatelessWidget {
  const _AddGate({
    required this.unlocked,
    required this.locked,
    this.showLockBadge = false,
  });

  final Widget unlocked;
  final Widget locked;
  final bool showLockBadge;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PremiumGate(
      showLockBadge: showLockBadge,
      placeholder: Semantics(
        button: true,
        label: l10n.measurementsPremiumTooltip,
        excludeSemantics: true,
        child: locked,
      ),
      child: unlocked,
    );
  }
}

class _LatestCard extends StatelessWidget {
  const _LatestCard({required this.provider});

  final BodyMeasurementProvider provider;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final fmt = DisplayFormat.of(context);
    final measures = [
      for (final m in BodyMeasure.values)
        if (provider.latest(m) != null) m,
    ];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: l10n.measurementsLatest,
            trailing: Text(
              l10n.measurementsChangeSinceFirst,
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 12,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          for (final m in measures)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      measureLabel(l10n, m),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 14,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  Text(
                    m.percent
                        ? fmt.percentValue(provider.latest(m)!)
                        : fmt.cm(provider.latest(m)!),
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: colors.onSurface,
                    ),
                  ),
                  SizedBox(
                    width: 88,
                    child: _Change(change: provider.change(m)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The change since the first reading: an arrow and a signed number, so the
/// direction never rests on colour. Whether down is good depends on the
/// measure (a waist, yes; an arm, rarely), so it has no good/bad tone.
class _Change extends StatelessWidget {
  const _Change({required this.change});

  final double? change;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final value = change;
    final style = TextStyle(
      fontFamily: 'Exo 2',
      fontSize: 13,
      color: colors.onSurfaceVariant,
    );
    if (value == null) {
      return Text('—', textAlign: TextAlign.end, style: style);
    }
    final fmt = DisplayFormat.of(context);
    final rounded = (value * 10).round();
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (rounded != 0)
          Icon(
            rounded > 0 ? Icons.arrow_upward : Icons.arrow_downward,
            size: 14,
            color: colors.onSurfaceVariant,
          ),
        const SizedBox(width: 4),
        Text(fmt.signed(value), style: style),
      ],
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.provider});

  final BodyMeasurementProvider provider;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in BodyMeasure.values)
                ChoiceChip(
                  label: Text(measureLabel(l10n, m)),
                  selected: provider.selected == m,
                  onSelected: (_) => provider.select(m),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: MeasurementChart(
              records: provider.records,
              measure: provider.selected,
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.record,
    required this.onEdit,
    required this.onDelete,
  });

  final BodyMeasurementRecordData record;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final fmt = DisplayFormat.of(context);
    final date = fmt.fullDate(record.date);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    date,
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      for (final m in BodyMeasure.values)
                        if (m.of(record) case final value?)
                          Text(
                            '${measureLabel(l10n, m)} '
                            '${m.percent ? fmt.percentValue(value) : fmt.cm(value)}',
                            style: TextStyle(
                              fontFamily: 'Exo 2',
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                    ],
                  ),
                  if ((record.note ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      record.note!,
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          // Named with the entry's date: a column of bare "Edit" buttons
          // gives a screen-reader user no way to tell which they are
          // about to change.
          IconButton(
            tooltip: '${l10n.editMeasurement}, $date',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: Icon(Icons.edit, size: 18, color: colors.onSurfaceVariant),
            onPressed: onEdit,
          ),
          IconButton(
            tooltip: '${l10n.deleteMeasurement}, $date',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: Icon(
              Icons.delete_outline,
              size: 18,
              color: colors.onSurfaceVariant,
            ),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
