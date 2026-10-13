import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/core/measurements/body_measurement_limits.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/body_measurements/data/body_measurement_repository.dart';
import 'package:ForgeForm/feature/body_measurements/presentation/providers/body_measurement_provider.dart';
import 'package:ForgeForm/core/measurements/measure_label.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Adds a day's measurements, or edits one.
///
/// One column of fields, so an error sits under the field it is about and no
/// label has a half-width box to wrap in at 360 dp. A field is checked when
/// the user leaves it, not while they type: "8" on the way to "84,5" is not an
/// error, and the form used to say so.
///
/// The ranges are the API's (`BodyMeasurementLimits`) and a value outside them
/// is refused here, out loud, rather than moved to the nearest end: a
/// measurement the user did not take must not be saved in their name.
class AddEditMeasurementDialog extends StatefulWidget {
  const AddEditMeasurementDialog({
    super.key,
    required this.provider,
    this.record,
  });

  final BodyMeasurementProvider provider;

  /// The entry being edited; null adds a new one.
  final BodyMeasurementRecordData? record;

  @override
  State<AddEditMeasurementDialog> createState() =>
      _AddEditMeasurementDialogState();
}

class _AddEditMeasurementDialogState extends State<AddEditMeasurementDialog> {
  final _controllers = {
    for (final m in BodyMeasure.values) m: TextEditingController(),
  };
  final _noteController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  /// Fields the user has left at least once; only these show an error before
  /// the first attempt to save.
  final _touched = <BodyMeasure>{};
  var _submitted = false;
  var _saving = false;
  late DateTime _date;
  var _filled = false;

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    final now = DateTime.now();
    _date = record?.date ?? DateTime(now.year, now.month, now.day);
    _noteController.text = record?.note ?? '';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The stored values in the reader's separator, exactly. The locale isn't
    // readable from initState.
    final record = widget.record;
    if (!_filled && record != null) {
      final fmt = DisplayFormat.of(context);
      for (final m in BodyMeasure.values) {
        final value = m.of(record);
        if (value != null) _controllers[m]!.text = fmt.field(value);
      }
    }
    _filled = true;
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _noteController.dispose();
    super.dispose();
  }

  /// Why [text] can't be stored as [measure], or null when it can (an empty
  /// field is fine: a day may record only a waist).
  String? _error(BodyMeasure measure, String? text, AppLocalizations l10n) {
    if ((text ?? '').trim().isEmpty) return null;
    final label = measureLabel(l10n, measure);
    final value = BodyMeasurementLimits.parse(text);
    if (value == null) {
      return l10n.measurementNotANumber(
        label,
        DisplayFormat.of(context).field(84.5),
      );
    }
    if (!BodyMeasurementLimits.isInRange(measure, value)) {
      return l10n.measurementOutOfRange(
        label,
        measure.min,
        measure.max,
        measure.percent ? '%' : 'cm',
      );
    }
    return null;
  }

  Map<BodyMeasure, double> get _values => {
    for (final m in BodyMeasure.values)
      if (BodyMeasurementLimits.parse(_controllers[m]!.text)
          case final value?)
        m: value,
  };

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _submitted = true);
    final valid = BodyMeasure.values.every(
      (m) => _error(m, _controllers[m]!.text, l10n) == null,
    );
    if (!valid || _values.isEmpty || _saving) return;
    // Guarded before the first await: a second tap must not save twice.
    _saving = true;
    final note = _noteController.text.trim();
    final entry = MeasurementEntry(
      date: _date,
      values: _values,
      note: note.isEmpty ? null : note,
    );
    final record = widget.record;
    try {
      if (record == null) {
        await widget.provider.add(entry);
      } else {
        await widget.provider.update(record.id, entry);
      }
    } catch (_) {
      _saving = false;
      rethrow;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final last = DateTime(today.year, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(last) ? last : _date,
      firstDate: DateTime(2020),
      lastDate: last,
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final isEditing = widget.record != null;

    return AlertDialog(
      backgroundColor: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        isEditing ? l10n.editMeasurement : l10n.addMeasurement,
        style: TextStyle(
          fontFamily: 'Montserrat',
          fontWeight: FontWeight.w700,
          fontSize: 16,
          color: colors.onSurface,
        ),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.weightEntryDateLabel,
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Semantics(
                  button: true,
                  label:
                      '${l10n.weightEntryDateLabel}, '
                      '${DisplayFormat.of(context).longDate(_date)}',
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: colors.onSurface.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: colors.onSurface.withValues(alpha: 0.10),
                          width: 0.5,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Flexible, so a large text size or a long month
                          // wraps instead of running off the box.
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                DisplayFormat.of(context).longDate(_date),
                                style: TextStyle(
                                  fontFamily: 'Exo 2',
                                  fontSize: 14,
                                  color: colors.onSurface,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.calendar_today,
                            size: 16,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                for (final m in BodyMeasure.values) ...[
                  Focus(
                    canRequestFocus: false,
                    onFocusChange: (focused) {
                      if (!focused) setState(() => _touched.add(m));
                    },
                    child: TextFormField(
                      key: ValueKey('measure-${m.name}'),
                      controller: _controllers[m],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: measureLabel(l10n, m),
                        suffixText: m.percent ? '%' : 'cm',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      autovalidateMode: AutovalidateMode.always,
                      validator:
                          (text) =>
                              _touched.contains(m) || _submitted
                                  ? _error(m, text, l10n)
                                  : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  key: const ValueKey('measure-note'),
                  controller: _noteController,
                  maxLength: BodyMeasurementLimits.maxNoteLength,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: l10n.noteOptional,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                if (_submitted && _values.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      l10n.measurementNeedsOne,
                      style: TextStyle(color: colors.error, fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: colors.onSurfaceVariant,
            minimumSize: const Size(44, 44),
          ),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _save,
          style: FilledButton.styleFrom(
            elevation: 0,
            minimumSize: const Size(44, 44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Text(
            isEditing ? l10n.updateButton : l10n.save,
            style: const TextStyle(
              fontFamily: 'Exo 2',
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
