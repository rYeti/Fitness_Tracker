import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/weight_tracking/presentation/widgets/weight_progress_card.dart';
import 'package:ForgeForm/core/settings/user_settings_limits.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

class DashboardWeightCard extends StatefulWidget {
  final UserGoalsProvider goalsProvider;
  final VoidCallback onNavigateToWeightTracking;

  const DashboardWeightCard({
    Key? key,
    required this.goalsProvider,
    required this.onNavigateToWeightTracking,
  }) : super(key: key);

  @override
  State<DashboardWeightCard> createState() => _DashboardWeightCardState();
}

class _DashboardWeightCardState extends State<DashboardWeightCard> {
  bool _isEditing = false;
  late TextEditingController _startingWeightController;
  late TextEditingController _goalWeightController;
  String? _completionEstimate;

  @override
  void initState() {
    super.initState();
    // Filled in build, in the reader's number format, once a locale is
    // available.
    _startingWeightController = TextEditingController();
    _goalWeightController = TextEditingController();
  }

  bool _estimateRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Not in initState: it reads AppLocalizations, an inherited widget,
    // which initState may not do.
    if (!_estimateRequested) {
      _estimateRequested = true;
      _loadCompletionEstimate();
    }
  }

  Future<void> _loadCompletionEstimate() async {
    final l10n = AppLocalizations.of(context)!;
    final estimate = await widget.goalsProvider.getCompletionEstimate(l10n);
    if (mounted) setState(() => _completionEstimate = estimate);
  }

  @override
  void dispose() {
    _startingWeightController.dispose();
    _goalWeightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final goalWeight = widget.goalsProvider.goalWeight;
    final startingWeight = widget.goalsProvider.startingWeight;
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    if (!_isEditing) {
      // DisplayFormat.field, not toString(): a German reader saw "80.0" in a
      // field whose keyboard types a comma. And not a rounding format: this
      // text is what gets saved, so it must be the stored value exactly.
      // An unset start is offered as the latest weigh-in; an unset goal is
      // left empty, never a made-up number.
      final format = DisplayFormat.of(context);
      final start = startingWeight ?? widget.goalsProvider.currentWeight;
      _startingWeightController.text = start == null ? '' : format.field(start);
      _goalWeightController.text =
          goalWeight == null ? '' : format.field(goalWeight);
    }

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(
          color: colorScheme.onSurface.withValues(alpha: 0.10),
          width: 0.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (!_isEditing)
            _buildInfoCard()
          else
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.weightProgress,
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontWeight: FontWeight.w700,
                      fontSize: 20,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    l10n.startingWeight,
                    style: TextStyle(
                      fontFamily: 'Exo 2',
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _startingWeightController,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: l10n.enterStartingWeightHint,
                      suffixText: l10n.kg,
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
                        borderSide: BorderSide(
                          color: colorScheme.primary,
                          width: 1,
                        ),
                      ),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.goalWeight,
                    style: TextStyle(
                      fontFamily: 'Exo 2',
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _goalWeightController,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: l10n.enterGoalWeightHint,
                      suffixText: l10n.kg,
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
                        borderSide: BorderSide(
                          color: colorScheme.primary,
                          width: 1,
                        ),
                      ),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () {
                          FocusScope.of(context).unfocus();
                          setState(() => _isEditing = false);
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: colorScheme.onSurface.withValues(
                            alpha: 0.55,
                          ),
                        ),
                        child: Text(l10n.cancel),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _saveWeightGoals,
                        style: FilledButton.styleFrom(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.0),
                          ),
                        ),
                        child: Text(l10n.save),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          Positioned(
            right: 8,
            top: 8,
            child: Row(
              children: [
                IconButton(
                  icon: Icon(
                    _isEditing ? Icons.close : Icons.edit,
                    color: colorScheme.primary,
                    size: 20,
                  ),
                  tooltip: _isEditing ? l10n.cancel : l10n.edit,
                  onPressed: () => setState(() => _isEditing = !_isEditing),
                ),
                if (!_isEditing)
                  IconButton(
                    icon: Icon(
                      Icons.arrow_forward,
                      color: colorScheme.primary,
                      size: 20,
                    ),
                    tooltip: l10n.weightProgress,
                    onPressed: widget.onNavigateToWeightTracking,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _saveWeightGoals() {
    final l10n = AppLocalizations.of(context)!;
    FocusScope.of(context).unfocus();
    // The API's range (UserSettingsLimits): 0 kg or 2000 kg would be
    // refused on every push and hold every setting on the phone.
    final problem =
        UserSettingsLimits.weightError(_startingWeightController.text, l10n) ??
        UserSettingsLimits.weightError(_goalWeightController.text, l10n);
    if (problem != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    final startingWeight = UserSettingsLimits.parseWeight(
      _startingWeightController.text,
    )!;
    final goalWeight = UserSettingsLimits.parseWeight(
      _goalWeightController.text,
    )!;
    widget.goalsProvider.setWeightGoals(startingWeight, goalWeight);
    setState(() => _isEditing = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.weightGoalsUpdated)));
    _loadCompletionEstimate();
  }

  Widget _buildInfoCard() {
    return WeightProgressCard(
      currentWeight: widget.goalsProvider.currentWeight,
      startingWeight: widget.goalsProvider.startingWeight,
      goalWeight: widget.goalsProvider.goalWeight,
      progress: widget.goalsProvider.getWeightProgress(),
      completionEstimate: _completionEstimate,
    );
  }
}
