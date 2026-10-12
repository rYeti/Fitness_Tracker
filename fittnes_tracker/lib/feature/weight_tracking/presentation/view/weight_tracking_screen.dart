import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/weight_tracking/presentation/providers/weight_provider.dart';
import 'package:ForgeForm/feature/weight_tracking/presentation/widgets/weight_chart.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/core/widgets/content_pane.dart';
import 'package:go_router/go_router.dart';

class WeightTrackingScreen extends StatelessWidget {
  const WeightTrackingScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: ForgeAppBar(
        title: l10n.weight,
        actions: [
          IconButton(
            icon: const Icon(Icons.straighten, color: Colors.white),
            tooltip: l10n.bodyMeasurements,
            onPressed: () => context.push('/body-measurements'),
          ),
          IconButton(
            icon: const Icon(Icons.photo_camera_outlined, color: Colors.white),
            tooltip: l10n.progressPhotos,
            onPressed: () => context.push('/progress-photos'),
          ),
          IconButton(
            icon: const Icon(Icons.flag, color: Colors.white),
            tooltip: l10n.weightGoals,
            onPressed: () => context.push('/weight-goals'),
          ),
          PopupMenuButton(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            itemBuilder:
                (ctx) => [
                  PopupMenuItem(value: 'goals', child: Text(l10n.setWeightGoal)),
                  PopupMenuItem(value: 'bmi', child: Text(l10n.calculateBMI)),
                ],
            onSelected: (value) {
              if (value == 'goals') {
                context.push('/weight-goals');
              } else if (value == 'bmi') {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(l10n.bmiComingSoon)));
              }
            },
          ),
        ],
      ),
      body: ContentPane(
        child: Consumer<WeightProvider>(
          builder: (context, weightProvider, _) {
            final colorScheme = Theme.of(context).colorScheme;
            // Four states, in the order they can occur. Loading uses a
            // skeleton shaped like the rows it replaces rather than a bare
            // spinner (CLAUDE.md), and the error branch comes *before* the
            // empty check — a failed load used to fall through to "no records
            // yet", which is a different and untrue statement.
            if (weightProvider.isLoading) {
              return LoadingSkeleton(
                rows: 4,
                semanticsLabel: l10n.consoleLoading,
              );
            }
            if (weightProvider.hasError) {
              return ErrorStateView(
                message: l10n.couldNotLoadBody,
                onRetry: weightProvider.retry,
              );
            }
            final weightRecords = weightProvider.weightRecords;
            if (weightRecords.isEmpty) {
              return _buildEmptyState(context, weightProvider);
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12.0),
                      border: Border.all(
                        color: colorScheme.onSurface.withValues(alpha: 0.10),
                        width: 0.5,
                      ),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.currentWeight,
                          style: TextStyle(
                            fontFamily: 'Exo 2',
                            fontSize: 12,
                            color: colorScheme.onSurface.withValues(
                              alpha: 0.55,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              weightProvider.latestWeightRecord == null
                                  ? '-- kg'
                                  : DisplayFormat.of(context).kg(
                                    weightProvider.latestWeightRecord!.weight,
                                  ),
                              style: TextStyle(
                                fontFamily: 'Montserrat',
                                fontWeight: FontWeight.w800,
                                fontSize: 28,
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12.0),
                      border: Border.all(
                        color: colorScheme.onSurface.withValues(alpha: 0.10),
                        width: 0.5,
                      ),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: SizedBox(
                      height: 180,
                      child: WeightChart(weightRecords: weightRecords),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Container(
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12.0),
                        border: Border.all(
                          color: colorScheme.onSurface.withValues(alpha: 0.10),
                          width: 0.5,
                        ),
                      ),
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: weightRecords.length,
                        separatorBuilder:
                            (_, __) => Divider(
                              height: 0.5,
                              thickness: 0.5,
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.10,
                              ),
                            ),
                        itemBuilder: (context, index) {
                          final record = weightRecords[index];
                          return ListTile(
                            dense: true,
                            // Room for the 44px edit and delete buttons: a
                            // dense tile's trailing slot is 48px plus its
                            // density, which is compact (-8) on web and
                            // desktop. docs/trainee-screens-audit-2026-10.md,
                            // "After the review".
                            visualDensity: VisualDensity.standard,
                            title: Text(
                              DisplayFormat.of(context).kg(record.weight),
                              style: TextStyle(
                                fontFamily: 'Montserrat',
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            subtitle: Text(
                              DisplayFormat.of(context).fullDate(record.date),
                              style: TextStyle(
                                fontFamily: 'Exo 2',
                                fontSize: 11,
                                color: colorScheme.onSurface.withValues(
                                  alpha: 0.55,
                                ),
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  // Named with the record's own date: a column
                                  // of bare "Edit" buttons gives a screen-reader
                                  // user no way to tell which weight they are
                                  // about to change.
                                  tooltip:
                                      '${l10n.editWeightRecord}, '
                                      '${DisplayFormat.of(context).kg(record.weight)}',
                                  icon: Icon(
                                    Icons.edit,
                                    size: 18,
                                    color: colorScheme.onSurface.withValues(
                                      alpha: 0.55,
                                    ),
                                  ),
                                  onPressed:
                                      () => _showAddEditWeightDialog(
                                        context,
                                        weightProvider,
                                        record: record,
                                      ),
                                ),
                                IconButton(
                                  tooltip:
                                      '${l10n.deleteWeightRecord}, '
                                      '${DisplayFormat.of(context).kg(record.weight)}',
                                  icon: Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: colorScheme.onSurface.withValues(
                                      alpha: 0.55,
                                    ),
                                  ),
                                  onPressed:
                                      () => _confirmDelete(
                                        context,
                                        weightProvider,
                                        record.id,
                                      ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.addWeight,
        onPressed:
            () => _showAddEditWeightDialog(
              context,
              Provider.of<WeightProvider>(context, listen: false),
            ),
        elevation: 2,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WeightProvider provider) {
    final l10n = AppLocalizations.of(context)!;
    return EmptyStateView(
      icon: Icons.monitor_weight_outlined,
      title: l10n.noWeightRecordsYet,
      message: l10n.addWeightRecord,
      action: FilledButton.icon(
        onPressed: () => _showAddEditWeightDialog(context, provider),
        icon: const Icon(Icons.add),
        label: Text(l10n.addWeight),
      ),
    );
  }

  void _showAddEditWeightDialog(
    BuildContext context,
    WeightProvider provider, {
    dynamic record,
  }) {
    showDialog(
      context: context,
      builder:
          (context) => AddEditWeightDialog(provider: provider, record: record),
    );
  }

  void _confirmDelete(BuildContext context, WeightProvider provider, int id) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.0),
            ),
            title: Text(
              l10n.deleteWeightRecord,
              style: TextStyle(
                fontFamily: 'Montserrat',
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: colorScheme.onSurface,
              ),
            ),
            content: Text(
              l10n.deleteWeightRecordConfirm,
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 14,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                style: TextButton.styleFrom(
                  foregroundColor: colorScheme.onSurface.withValues(
                    alpha: 0.55,
                  ),
                ),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () {
                  provider.deleteWeightRecord(id);
                  Navigator.pop(ctx);
                },
                style: TextButton.styleFrom(foregroundColor: ForgeColors.statusBadFor(Theme.of(context).brightness)),
                child: Text(l10n.delete),
              ),
            ],
          ),
    );
  }
}

class AddEditWeightDialog extends StatefulWidget {
  final WeightProvider provider;
  final dynamic record;
  const AddEditWeightDialog({Key? key, required this.provider, this.record})
    : super(key: key);

  @override
  _AddEditWeightDialogState createState() => _AddEditWeightDialogState();
}

class _AddEditWeightDialogState extends State<AddEditWeightDialog> {
  late TextEditingController _weightController;
  late DateTime _selectedDate;
  late TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _weightController = TextEditingController();
    if (widget.record != null) {
      _selectedDate = widget.record.date;
      _noteController = TextEditingController(text: widget.record.note ?? '');
    } else {
      _selectedDate = DateTime.now();
      _noteController = TextEditingController();
    }
  }

  bool _weightFilled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The stored weight in the reader's separator, exactly ("82,5", never
    // `toString()`'s "82.5"). The locale isn't readable from initState.
    if (!_weightFilled && widget.record != null) {
      _weightController.text = DisplayFormat.of(
        context,
      ).field(widget.record.weight);
    }
    _weightFilled = true;
  }

  @override
  void dispose() {
    _weightController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label) {
    final colorScheme = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: colorScheme.onSurface.withValues(alpha: 0.07),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.0),
        borderSide: BorderSide(
          color: colorScheme.onSurface.withValues(alpha: 0.10),
          width: 0.5,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.0),
        borderSide: BorderSide(
          color: colorScheme.onSurface.withValues(alpha: 0.10),
          width: 0.5,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.0),
        borderSide: BorderSide(color: colorScheme.primary, width: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final isEditing = widget.record != null;
    return AlertDialog(
      backgroundColor: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      title: Text(
        isEditing ? l10n.editWeightRecord : l10n.addWeightRecordTitle,
        style: TextStyle(
          fontFamily: 'Montserrat',
          fontWeight: FontWeight.w700,
          fontSize: 16,
          color: colorScheme.onSurface,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _weightController,
              decoration: _dec(l10n.weight),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              l10n.weightEntryDateLabel,
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            InkWell(
              onTap: () => _selectDate(context),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.onSurface.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(
                    color: colorScheme.onSurface.withValues(alpha: 0.10),
                    width: 0.5,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      DisplayFormat.of(context).longDate(_selectedDate),
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 13,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Icon(
                      Icons.calendar_today,
                      size: 16,
                      color: colorScheme.onSurface.withValues(alpha: 0.55),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _noteController,
              decoration: _dec(l10n.noteOptional),
              maxLines: 2,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: colorScheme.onSurfaceVariant,
          ),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => _saveWeight(isEditing, l10n),
          style: FilledButton.styleFrom(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8.0),
            ),
          ),
          child: Text(
            isEditing
                ? l10n.updateButton
                : l10n.save,
            style: const TextStyle(
              fontFamily: 'Exo 2',
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != _selectedDate)
      setState(() => _selectedDate = picked);
  }

  void _saveWeight(bool isEditing, AppLocalizations l10n) {
    final weight = double.tryParse(_weightController.text.replaceAll(',', '.'));
    if (weight == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.invalidWeight)));
      return;
    }
    if (isEditing) {
      widget.provider.updateWeightRecord(
        id: widget.record.id,
        date: _selectedDate,
        weight: weight,
        note: _noteController.text.isEmpty ? null : _noteController.text,
      );
    } else {
      widget.provider.addWeightRecord(
        date: _selectedDate,
        weight: weight,
        note: _noteController.text.isEmpty ? null : _noteController.text,
      );
    }
    Navigator.pop(context);
  }
}
