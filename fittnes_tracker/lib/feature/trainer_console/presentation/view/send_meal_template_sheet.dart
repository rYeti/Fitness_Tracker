import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/meal_category_label.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/nutrition_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/status_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Lists the trainer's own meal templates — the ones they made in the trainee
/// app — and sends the client a copy of any of them. The copy is the client's
/// from then on, marked "From your trainer" in their app.
///
/// Stays open after a send, so a trainer can send a day's worth in one go;
/// each row says when it went. See docs/trainer-nutrition-targets.md.
class SendMealTemplateSheet extends StatefulWidget {
  final String clientId;
  final String clientName;

  const SendMealTemplateSheet({
    super.key,
    required this.clientId,
    required this.clientName,
  });

  static Future<void> show(
    BuildContext context, {
    required String clientId,
    required String clientName,
  }) {
    final provider = context.read<NutritionProvider>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder:
          (_) => ChangeNotifierProvider.value(
            value: provider,
            child: SendMealTemplateSheet(
              clientId: clientId,
              clientName: clientName,
            ),
          ),
    );
  }

  @override
  State<SendMealTemplateSheet> createState() => _SendMealTemplateSheetState();
}

class _SendMealTemplateSheetState extends State<SendMealTemplateSheet> {
  List<TrainerMealTemplate>? _templates;
  bool _loadFailed = false;

  /// Sent in this sheet, so the row can say so.
  final Set<String> _sent = {};

  /// Why the last send failed, and for which template.
  ({String templateId, ConsoleError error})? _sendError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _templates = null;
      _loadFailed = false;
    });
    try {
      final templates =
          await context.read<NutritionProvider>().ownMealTemplates();
      if (mounted) setState(() => _templates = templates);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _send(TrainerMealTemplate template) async {
    final nutrition = context.read<NutritionProvider>();
    setState(() => _sendError = null);
    final outcome = await nutrition.sendMealTemplate(
      widget.clientId,
      template.id,
    );
    if (!mounted) return;
    switch (outcome) {
      case TemplateSent():
        setState(() => _sent.add(template.id));
      case TemplateSendFailed(:final error):
        setState(() => _sendError = (templateId: template.id, error: error));
      // A second tap while the first send is in flight: its answer is the
      // one that says whether this went.
      case TemplateSendAlreadySending():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final nutrition = context.watch<NutritionProvider>();
    final templates = _templates;

    final Widget content;
    if (_loadFailed) {
      content = ErrorStateView(
        message: ConsoleError.loadMealTemplates.localizedMessage(l10n),
        onRetry: _load,
      );
    } else if (templates == null) {
      // The skeleton is a list, which needs a height inside a scroll view:
      // three rows of the shape the list will take.
      content = SizedBox(
        height: 3 * (64 + 12),
        child: LoadingSkeleton(
          rows: 3,
          semanticsLabel: l10n.sendMealTemplateLoading,
        ),
      );
    } else if (templates.isEmpty) {
      content = EmptyStateView(
        icon: Icons.restaurant_menu_outlined,
        title: l10n.sendMealTemplateEmptyTitle,
        message: l10n.sendMealTemplateEmptyBody,
      );
    } else {
      content = Column(
        children: [
          for (final template in templates)
            _TemplateRow(
              template: template,
              sending: nutrition.isSendingTemplate(template.id),
              sent: _sent.contains(template.id),
              error:
                  _sendError?.templateId == template.id
                      ? _sendError!.error.localizedMessage(l10n)
                      : null,
              onSend: () => _send(template),
            ),
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.sendMealTemplateTitle(widget.clientName),
              style: TextStyle(
                fontFamily: 'Montserrat',
                fontWeight: FontWeight.w700,
                fontSize: 18,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.sendMealTemplateBody,
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 13,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            content,
          ],
        ),
      ),
    );
  }
}

class _TemplateRow extends StatelessWidget {
  final TrainerMealTemplate template;
  final bool sending;
  final bool sent;
  final String? error;
  final VoidCallback onSend;

  const _TemplateRow({
    required this.template,
    required this.sending,
    required this.sent,
    required this.error,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final format = DisplayFormat.of(context);
    final meta = [
      mealCategoryLabel(l10n, template.category),
      l10n.itemsCount(template.itemCount),
      format.macroLine(
        calories: template.calories,
        protein: template.protein,
        carbs: template.carbs,
        fat: template.fat,
      ),
    ].join(' · ');

    final Widget action;
    if (sent) {
      action = StatusBadge(
        tone: StatusTone.ok,
        label: l10n.sendMealTemplateSent,
      );
    } else {
      action = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: OutlinedButton(
          onPressed: sending ? null : onSend,
          child:
              sending
                  ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : Text(l10n.sendMealTemplateSend),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      template.name,
                      style: const TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              action,
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 4),
            Text(
              error!,
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 12,
                color: StatusBadge.foregroundOf(
                  StatusTone.bad,
                  Theme.of(context).brightness,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
