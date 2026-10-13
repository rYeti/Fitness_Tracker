import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/exercise_demo_editor.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/exercise_demo_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/workout_builder_provider.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/client_data_change.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/console_live_updates.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/client_switcher.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/refresh_failed_notice.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/status_badge.dart';
import 'package:ForgeForm/core/forge_motion.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/client_avatar.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Create a plan for the active client, and build out its days — exercises,
/// sets and per-exercise coach notes included. See
/// `docs/trainer-workout-builder.md`.
class WorkoutBuilderScreen extends StatefulWidget {
  /// Injection seam for tests.
  final TrainerConsoleRepository? repository;

  const WorkoutBuilderScreen({super.key, this.repository});

  @override
  State<WorkoutBuilderScreen> createState() => _WorkoutBuilderScreenState();
}

class _WorkoutBuilderScreenState extends State<WorkoutBuilderScreen>
    with LiveRefreshPane<WorkoutBuilderScreen> {
  late final WorkoutBuilderProvider _provider;

  @override
  String? get liveClientId => _provider.loadedClientId;

  @override
  bool concernsLive(ConsoleRefresh refresh) =>
      refresh is ClientRefresh &&
      refresh.concerns(liveClientId, const {ClientDataArea.workouts});

  @override
  void refreshLive() {
    final clientId = liveClientId;
    if (clientId != null) _provider.refresh(clientId);
  }

  @override
  void initState() {
    super.initState();
    _provider = WorkoutBuilderProvider(repository: widget.repository);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncToActiveClient();
      // The trainer's demo videos are theirs, not the client's, so they load
      // once, not per client. Absent in a console built without the feature.
      final demos = context.read<ExerciseDemoProvider?>();
      if (demos != null && !demos.isLoaded) demos.load();
      // The plan decides whether the demo button is locked. The dashboard
      // loads it, but a console opened straight on the builder (a reload, a
      // deep link) never built the dashboard.
      final licence = context.read<TrainerLicenceProvider?>();
      if (licence != null && licence.licence == null && !licence.isLoading) {
        licence.load();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncToActiveClient();
  }

  void _syncToActiveClient() {
    if (!mounted) return;
    final clientId = context.read<ActiveClientProvider>().activeClient?.clientId;
    if (clientId == null || _provider.loadedClientId == clientId) return;
    _provider.load(clientId);
  }

  @override
  void dispose() {
    _provider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<WorkoutBuilderProvider>.value(
      value: _provider,
      child: Consumer2<ActiveClientProvider, WorkoutBuilderProvider>(
        builder: (context, activeClient, builder, _) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _syncToActiveClient(),
          );

          final isDesktop = Breakpoints.isDesktop(context);
          final client = activeClient.activeClient;

          return Scaffold(
            body: SafeArea(
              child: Padding(
                padding: EdgeInsets.all(isDesktop ? 32 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Header(
                      isDesktop: isDesktop,
                      builder: builder,
                      hasClient: client != null,
                      onRetry: refreshLive,
                    ),
                    const SizedBox(height: 24),
                    Expanded(
                      child: _Body(
                        activeClient: activeClient,
                        builder: builder,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final bool isDesktop;
  final WorkoutBuilderProvider builder;
  final bool hasClient;
  final VoidCallback onRetry;

  const _Header({
    required this.isDesktop,
    required this.builder,
    required this.hasClient,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.consoleNavBuilder,
          style: TextStyle(
            fontFamily: 'Montserrat',
            fontWeight: FontWeight.w800,
            fontSize: isDesktop ? 26 : 20,
            letterSpacing: -0.3,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          hasClient
              ? l10n.builderSubtitle
              : l10n.builderSubtitleNoClient,
          style: TextStyle(
            fontFamily: 'Exo 2',
            fontSize: 13,
            color: colors.onSurface.withValues(alpha: 0.65),
          ),
        ),
        RefreshFailedNotice(failed: builder.refreshFailed, onRetry: onRetry),
      ],
    );

    // Only offer "New" when there's an existing plan to leave — otherwise the
    // create flow is already on screen.
    final newButton = hasClient && !builder.isNew && builder.currentPlan != null
        ? FilledButton.icon(
            onPressed: builder.startNewPlan,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(l10n.newPlan),
          )
        : const SizedBox.shrink();

    if (isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: title),
          const SizedBox(width: 16),
          newButton,
          const SizedBox(width: 12),
          const ClientSwitcher(fullWidth: false),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        const SizedBox(height: 12),
        const ClientSwitcher(fullWidth: true),
        if (builder.currentPlan != null && !builder.isNew) ...[
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: newButton),
        ],
      ],
    );
  }
}

class _Body extends StatelessWidget {
  final ActiveClientProvider activeClient;
  final WorkoutBuilderProvider builder;

  const _Body({required this.activeClient, required this.builder});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (activeClient.isLoading && activeClient.clients.isEmpty) {
      return LoadingSkeleton(semanticsLabel: l10n.builderLoading);
    }
    if (activeClient.error != null) {
      return ErrorStateView(
        message: activeClient.error!.localizedMessage(l10n),
        onRetry: activeClient.loadClients,
      );
    }

    final client = activeClient.activeClient;
    if (client == null) {
      return EmptyStateView(
        icon: Icons.group_outlined,
        title: l10n.rosterEmptyTitle,
        message: l10n.builderNoClientsBody,
      );
    }
    if (builder.isLoading) {
      return LoadingSkeleton(semanticsLabel: l10n.builderLoading);
    }
    if (builder.error != null && !builder.isNew) {
      return ErrorStateView(
        message: builder.error!.localizedMessage(l10n),
        onRetry: () => builder.load(client.clientId),
      );
    }

    if (builder.isNew) {
      return _CreatePlanForm(
        builder: builder,
        clientId: client.clientId,
        clientName: client.clientName,
      );
    }
    return _PlanWithDaysView(
      builder: builder,
      clientId: client.clientId,
      clientName: client.clientName,
    );
  }
}

class _CreatePlanForm extends StatefulWidget {
  final WorkoutBuilderProvider builder;
  final String clientId;
  final String clientName;

  const _CreatePlanForm({
    required this.builder,
    required this.clientId,
    required this.clientName,
  });

  @override
  State<_CreatePlanForm> createState() => _CreatePlanFormState();
}

class _CreatePlanFormState extends State<_CreatePlanForm> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  String? _selectedTemplateId;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final created = await widget.builder.createPlan(
      clientId: widget.clientId,
      name: _nameController.text,
      description: _descriptionController.text.isEmpty
          ? null
          : _descriptionController.text,
    );
    if (!mounted) return;
    if (created) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.planAssignedTo(widget.clientName),
          ),
        ),
      );
    }
  }

  /// Picking a template pre-fills the name — the plan endpoint has no template
  /// field, so this is a shortcut for the trainer, not a server-side link.
  void _selectTemplate(WorkoutPlanTemplateSummary template) {
    setState(() {
      _selectedTemplateId = template.id;
      _nameController.text = template.name;
      if (_descriptionController.text.isEmpty) {
        _descriptionController.text = template.description;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final builder = widget.builder;

    return SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              radius: 16,
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle(title: l10n.newPlan),
                  TextFormField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: l10n.builderPlanName,
                      hintText: l10n.builderPlanNameHint,
                    ),
                    textInputAction: TextInputAction.next,
                    // Validate on blur as well as submit, per CLAUDE.md.
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? l10n.planNameRequired
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _descriptionController,
                    decoration: InputDecoration(
                      labelText: l10n.planDescriptionOptional,
                    ),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 16),
                  // On a phone, Cancel goes under the button rather than
                  // beside it: side by side, a 360 dp row left the button
                  // room for "Zuweisen an R…" and the client's name, the one
                  // thing it is there to confirm, was cut.
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final assign = FilledButton(
                        onPressed: builder.isSaving ? null : _submit,
                        child: builder.isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            // A client's name is any length, so this
                            // ellipsises rather than wrapping the button.
                            : Text(
                                l10n.assignTo(widget.clientName),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                      );
                      final cancel = builder.currentPlan == null
                          ? null
                          : TextButton(
                              onPressed: builder.isSaving
                                  ? null
                                  : builder.cancelNewPlan,
                              child: Text(l10n.cancel),
                            );
                      if (constraints.maxWidth < 400) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            assign,
                            if (cancel != null) ...[
                              const SizedBox(height: 8),
                              cancel,
                            ],
                          ],
                        );
                      }
                      return Row(
                        children: [
                          if (cancel != null) ...[
                            cancel,
                            const SizedBox(width: 8),
                          ],
                          Expanded(child: assign),
                        ],
                      );
                    },
                  ),
                  if (builder.error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      builder.error!.localizedMessage(l10n),
                      style: const TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 12,
                        color: ForgeColors.statusBad,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (builder.templates.isNotEmpty)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionTitle(title: l10n.startFromTemplate),
                    for (final template in builder.templates)
                      _TemplateRow(
                        template: template,
                        selected: template.id == _selectedTemplateId,
                        onTap: () => _selectTemplate(template),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TemplateRow extends StatelessWidget {
  final WorkoutPlanTemplateSummary template;
  final bool selected;
  final VoidCallback onTap;

  const _TemplateRow({
    required this.template,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? ForgeColors.forgeOrange.withValues(alpha: 0.1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: ForgeColors.forgeOrange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.fitness_center_rounded,
                  size: 18,
                  color: ForgeColors.forgeOrange,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      template.name,
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: colors.onSurface,
                      ),
                    ),
                    Text(
                      AppLocalizations.of(context)!.templateDaysAndDescription(
                        template.daysPerWeek,
                        template.description,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: ForgeColors.forgeOrange,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The plan summary plus its days — the create/edit editor the design's
/// SET/REPS table describes. See `docs/trainer-workout-builder.md` for what
/// isn't here yet (prescribed weight/RPE, and a UI for the cycle-schedule
/// endpoint) and why.
class _PlanWithDaysView extends StatelessWidget {
  final WorkoutBuilderProvider builder;
  final String clientId;
  final String clientName;

  const _PlanWithDaysView({
    required this.builder,
    required this.clientId,
    required this.clientName,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final plan = builder.currentPlan;

    if (plan == null) {
      return EmptyStateView(
        icon: Icons.assignment_outlined,
        title: l10n.noActivePlanTitle,
        message: l10n.noActivePlanBody(clientName),
        action: FilledButton.icon(
          onPressed: builder.startNewPlan,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(l10n.createAPlan),
        ),
      );
    }

    final isDesktop = Breakpoints.isDesktop(context);

    final activePill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: ForgeColors.statusOk.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        l10n.planActive,
        style: const TextStyle(
          fontFamily: 'Exo 2',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: ForgeColors.statusOk,
        ),
      ),
    );

    // Only the client's one active plan wears the pill; every other plan
    // offers to become it. That includes a plan flagged active alongside
    // another from before the server enforced one — see
    // [WorkoutBuilderProvider.activePlanId].
    final activateButton = Semantics(
      button: true,
      label: l10n.builderSetPlanActive,
      child: builder.isActivatingPlan
          ? const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : OutlinedButton(
              onPressed: () =>
                  _activatePlan(context, builder, clientId, plan.name),
              style: OutlinedButton.styleFrom(
                minimumSize: Size(0, isDesktop ? 32 : 44),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(
                  fontFamily: 'Exo 2',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(l10n.builderSetPlanActive),
            ),
    );
    final planStatus = plan.id == builder.activePlanId
        ? activePill
        : activateButton;

    final startedOn = l10n.planStartedOn(
      DateFormat(
        'd MMM yyyy',
        Localizations.localeOf(context).toString(),
      ).format(plan.startDate),
    );

    final deletePlanButton = Semantics(
      button: true,
      label: l10n.builderDeletePlan,
      child: builder.isDeletingPlan
          ? const Padding(
              padding: EdgeInsets.all(10),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              color: ForgeColors.statusBad,
              tooltip: l10n.builderDeletePlan,
              onPressed: () => _confirmAndDeletePlan(context, builder, clientId, plan.name),
            ),
    );

    // On mobile the exercise editor below is what the screen is for, and
    // every line spent here is a line it doesn't get — see
    // `docs/trainer-workout-builder.md`. The full card (name, date,
    // description) stays on desktop, where there's room for it.
    final planCard = isDesktop
        ? AppCard(
            radius: 16,
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _PlanNameButton(
                        builder: builder,
                        plan: plan,
                        style: TextStyle(
                          fontFamily: 'Montserrat',
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    planStatus,
                    deletePlanButton,
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  startedOn,
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontSize: 12,
                    color: colors.onSurface.withValues(alpha: 0.65),
                  ),
                ),
                if (plan.description != null &&
                    plan.description!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    plan.description!,
                    style: TextStyle(
                      fontFamily: 'Exo 2',
                      fontSize: 13,
                      height: 1.5,
                      color: colors.onSurface,
                    ),
                  ),
                ],
              ],
            ),
          )
        : AppCard(
            radius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _PlanNameButton(
                        builder: builder,
                        plan: plan,
                        maxLinesOne: true,
                        style: TextStyle(
                          fontFamily: 'Montserrat',
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    planStatus,
                    deletePlanButton,
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  startedOn,
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontSize: 11,
                    color: colors.onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          );

    Widget daysArea;
    if (builder.isLoadingDays && builder.planWorkouts.isEmpty) {
      daysArea = LoadingSkeleton(semanticsLabel: l10n.builderDays, rows: 3);
    } else if (builder.daysError != null) {
      daysArea = ErrorStateView(
        message: builder.daysError!.localizedMessage(l10n),
        onRetry: () => builder.loadDays(clientId),
      );
    } else {
      daysArea = _DaysEditor(
        builder: builder,
        clientId: clientId,
        clientName: clientName,
        isDesktop: isDesktop,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        planCard,
        if (builder.planError != null) ...[
          const SizedBox(height: 8),
          Text(
            builder.planError!.localizedMessage(l10n),
            style: const TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 12,
              color: ForgeColors.statusBad,
            ),
          ),
        ],
        SizedBox(height: isDesktop ? 24 : 16),
        Expanded(child: daysArea),
      ],
    );
  }
}

/// The plan card's title. A client with only one plan renders it as plain
/// text, exactly as before — switching plans doesn't exist for them, so
/// there's nothing to offer. A client with more than one turns it into a
/// picker: the same text plus an expand icon, opening a menu of every plan
/// with its start date, an "Aktiv" marker and a check on whichever is open.
class _PlanNameButton extends StatelessWidget {
  final WorkoutBuilderProvider builder;
  final WorkoutPlanSummary plan;
  final TextStyle style;
  final bool maxLinesOne;

  const _PlanNameButton({
    required this.builder,
    required this.plan,
    required this.style,
    this.maxLinesOne = false,
  });

  Future<void> _selectPlan(BuildContext context, String planId) async {
    if (planId == plan.id) return;
    if (!await _confirmDiscardIfDirty(context, builder)) return;
    if (!context.mounted) return;
    builder.selectPlan(planId);
  }

  @override
  Widget build(BuildContext context) {
    final name = Text(
      plan.name,
      maxLines: maxLinesOne ? 1 : null,
      overflow: maxLinesOne ? TextOverflow.ellipsis : null,
      style: style,
    );
    if (builder.plans.length < 2) return name;

    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    // The caller puts this in an `Expanded`, whose tight width would stretch
    // the button to the status pill. `showMenu` anchors to the button's box
    // and opens from whichever edge is nearer the screen's, so a stretched
    // button opened its menu under the pill, far from the name. `Align`
    // loosens the width back to the name plus its chevron.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        button: true,
        label: l10n.builderSwitchPlan,
        child: PopupMenuButton<String>(
          tooltip: l10n.builderSwitchPlan,
          position: PopupMenuPosition.under,
          onSelected: (planId) => _selectPlan(context, planId),
          itemBuilder: (context) => [
            for (final p in builder.plans)
              PopupMenuItem<String>(
                value: p.id,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            p.name,
                            style: const TextStyle(
                              fontFamily: 'Exo 2',
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            l10n.planStartedOn(
                              DateFormat(
                                'd MMM yyyy',
                                Localizations.localeOf(context).toString(),
                              ).format(p.startDate),
                            ),
                            style: TextStyle(
                              fontFamily: 'Exo 2',
                              fontSize: 11,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (p.id == builder.activePlanId)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          l10n.planActive,
                          style: const TextStyle(
                            fontFamily: 'Exo 2',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: ForgeColors.statusOk,
                          ),
                        ),
                      ),
                    if (p.id == plan.id)
                      const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: ForgeColors.forgeOrange,
                        ),
                      ),
                  ],
                ),
              ),
          ],
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: name),
              const SizedBox(width: 2),
              Icon(
                Icons.expand_more_rounded,
                size: 20,
                color: colors.onSurface.withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Confirms and deletes the current plan. The plan's days — and any logged
/// history under them — stay with the client; only the copy on the dialog
/// says so, since nothing server-side needs to change to keep that promise.
Future<void> _confirmAndDeletePlan(
  BuildContext context,
  WorkoutBuilderProvider builder,
  String clientId,
  String planName,
) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.builderDeletePlanConfirmTitle),
      content: Text(l10n.builderDeletePlanConfirmBody(planName)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: ForgeColors.statusBad),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.builderDeletePlan),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  final deleted = await builder.deletePlan(clientId);
  if (!context.mounted) return;
  if (deleted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.builderPlanDeletedConfirmation(planName))),
    );
  }
}

/// Makes [builder]'s open plan the client's active one and confirms with a
/// snackbar. No confirmation dialog — unlike delete, activating is
/// reversible with one more tap on whichever plan was active before.
Future<void> _activatePlan(
  BuildContext context,
  WorkoutBuilderProvider builder,
  String clientId,
  String planName,
) async {
  final l10n = AppLocalizations.of(context)!;
  final activated = await builder.activatePlan(clientId);
  if (!context.mounted) return;
  if (activated) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.builderPlanActivatedConfirmation(planName))),
    );
  }
}

/// Confirms discarding an unsaved draft before switching away from it.
/// Returns true if the caller should proceed.
Future<bool> _confirmDiscardIfDirty(
  BuildContext context,
  WorkoutBuilderProvider builder,
) async {
  if (!builder.isDraftDirty) return true;
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.builderDiscardChangesTitle),
      content: Text(l10n.builderDiscardChangesBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.builderKeepEditing),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.builderDiscard),
        ),
      ],
    ),
  );
  return result ?? false;
}

class _DaysEditor extends StatelessWidget {
  final WorkoutBuilderProvider builder;
  final String clientId;
  final String clientName;
  final bool isDesktop;

  const _DaysEditor({
    required this.builder,
    required this.clientId,
    required this.clientName,
    required this.isDesktop,
  });

  Future<void> _selectDay(BuildContext context, ClientWorkout? workout) async {
    if (!await _confirmDiscardIfDirty(context, builder)) return;
    builder.selectDay(workout);
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktop) {
      // Below the desktop breakpoint the days are a list, and a day is edited
      // on a screen of its own — the inline editor had about 30 dp left for
      // its exercises under the console's chrome. See
      // `docs/trainer-workout-builder.md` §10.
      void open(ClientWorkout? workout) => _openDayEditor(
        context,
        builder: builder,
        clientId: clientId,
        clientName: clientName,
        workout: workout,
      );
      if (builder.planWorkouts.isEmpty) {
        return _NoDaySelected(
          clientName: clientName,
          onAddFirstDay: () => open(null),
        );
      }
      return _MobileDayList(builder: builder, onOpen: open);
    }

    final dayList = _DayList(
      builder: builder,
      onSelect: (w) => _selectDay(context, w),
    );

    // No day open is not the same as no days: a delete, a refresh that
    // removed the open day, or a discarded new day all leave the plan's other
    // days in the list beside this, and "No days yet" would contradict it.
    final Widget editor;
    if (builder.draft == null && builder.planWorkouts.isNotEmpty) {
      editor = EmptyStateView(
        icon: Icons.event_note_rounded,
        title: AppLocalizations.of(context)!.builderChooseDayTitle,
        message: AppLocalizations.of(context)!.builderChooseDayBody,
        inCard: true,
      );
    } else if (builder.draft == null) {
      editor = _NoDaySelected(
        clientName: clientName,
        onAddFirstDay: () => _selectDay(context, null),
      );
    } else {
      editor = _DayEditorForm(
        // The revision too: a refresh that gives a clean day the server's
        // copy has to rebuild the fields built from the old one.
        key: ValueKey(
          '${builder.selectedWorkoutId ?? 'new-day'}'
          '@${builder.draftRevision}',
        ),
        builder: builder,
        clientId: clientId,
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 220, child: dayList),
        const SizedBox(width: 24),
        Expanded(child: editor),
      ],
    );
  }
}

/// The desktop column of day chips beside the inline editor.
class _DayList extends StatelessWidget {
  final WorkoutBuilderProvider builder;
  final ValueChanged<ClientWorkout?> onSelect;

  const _DayList({required this.builder, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final days = builder.planWorkouts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title: l10n.builderDays),
        // 8 between chips, as the difficulty chips below have: with none, two
        // day chips touched and read as one control.
        Wrap(
          spacing: 8,
          children: [
            for (final day in days)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ChoiceChip(
                  label: Text(day.name.isEmpty ? l10n.builderNewDay : day.name),
                  selected: builder.selectedWorkoutId == day.id,
                  onSelected: (_) => onSelect(day),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ActionChip(
                avatar: Icon(Icons.add_rounded, size: 16, color: colors.onSurface),
                label: Text(l10n.builderNewDay),
                onPressed:
                    builder.selectedWorkoutId == null &&
                        builder.draft?.isNew == true
                    ? null
                    : () => onSelect(null),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The plan's days on a phone or tablet: one card per day, then "New day".
/// Capped at [_compactMaxWidth] so a tablet gets a column, not a stretched
/// phone row; aligned to the start so its left edge stays under the plan card.
class _MobileDayList extends StatelessWidget {
  final WorkoutBuilderProvider builder;
  final ValueChanged<ClientWorkout?> onOpen;

  const _MobileDayList({required this.builder, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final draft = builder.draft;
    // Only reachable after a desktop window narrowed with an edit open: the
    // draft lives in the provider, so the card it belongs to says so, and
    // tapping it carries on with the edit rather than replacing it.
    final dirtyDayId = builder.isDraftDirty && draft != null && !draft.isNew
        ? builder.selectedWorkoutId
        : null;

    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _compactMaxWidth),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            for (final day in builder.planWorkouts)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _DayCard(
                  day: day,
                  hasUnsavedChanges: day.id == dirtyDayId,
                  onTap: () => onOpen(day),
                ),
              ),
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () => onOpen(null),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l10n.builderNewDay),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Widest the phone/tablet day list and day editor get, so a 900 px tablet
/// window reads as a column instead of a phone layout stretched across it.
const double _compactMaxWidth = 720;

/// One day of the plan in [_MobileDayList]. Trainers name days in shorthand
/// ("UK A", "OK B"), so the card also lists the day's first exercises — the
/// name alone often doesn't say which day it is.
class _DayCard extends StatelessWidget {
  final ClientWorkout day;
  final bool hasUnsavedChanges;
  final VoidCallback onTap;

  const _DayCard({
    required this.day,
    required this.hasUnsavedChanges,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final name = day.name.isEmpty ? l10n.builderNewDay : day.name;
    final muted = colors.onSurface.withValues(alpha: 0.65);

    final meta = [
      day.exercises.isEmpty
          ? l10n.builderNoExercisesYetTitle
          : l10n.builderDayExerciseCount(day.exercises.length),
      l10n.minutesShort(day.estimatedDurationMinutes),
      _difficultyLabel(l10n, day.difficulty),
    ].join(' · ');
    final preview = day.exercises
        .take(3)
        .map((e) => e.exerciseName)
        .join(' · ');

    // One node for the whole card: the AppCard's InkWell and the texts below
    // would otherwise each be read, the day's name twice.
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: l10n.builderEditDay(name),
      value: [
        meta,
        if (preview.isNotEmpty) preview,
        if (hasUnsavedChanges) l10n.builderUnsavedChangesBadge,
      ].join('. '),
      onTap: onTap,
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    style: TextStyle(
                      fontFamily: 'Exo 2',
                      fontSize: 12,
                      color: muted,
                    ),
                  ),
                  if (preview.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 13,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                  if (hasUnsavedChanges) ...[
                    const SizedBox(height: 8),
                    StatusBadge(
                      tone: StatusTone.warn,
                      label: l10n.builderUnsavedChangesBadge,
                      compact: true,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              color: colors.onSurface.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}

String _difficultyLabel(AppLocalizations l10n, int value) => switch (value) {
  0 => l10n.builderDifficultyBeginner,
  2 => l10n.builderDifficultyAdvanced,
  _ => l10n.builderDifficultyIntermediate,
};

class _NoDaySelected extends StatelessWidget {
  final String clientName;
  final VoidCallback onAddFirstDay;

  const _NoDaySelected({required this.clientName, required this.onAddFirstDay});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return EmptyStateView(
      icon: Icons.fitness_center_rounded,
      title: l10n.builderNoWorkoutsTitle,
      message: l10n.builderNoWorkoutsBody(clientName),
      action: FilledButton.icon(
        onPressed: onAddFirstDay,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: Text(l10n.builderNewDay),
      ),
      inCard: true,
    );
  }
}

/// Opens [workout] — or a new day, when it is null — in [_DayEditorPage].
///
/// A day the provider already has open is carried on with rather than opened
/// again: after a desktop window narrows mid-edit the draft is still there,
/// and `selectDay` would replace it.
Future<void> _openDayEditor(
  BuildContext context, {
  required WorkoutBuilderProvider builder,
  required String clientId,
  required String clientName,
  required ClientWorkout? workout,
}) async {
  // A second tap before the first has pushed would open the day twice. Once
  // the page — or the discard prompt — is up, the list's route is no longer
  // the current one, so that is the guard; there is no flag to reset.
  bool listShown() => ModalRoute.of(context)?.isCurrent ?? false;
  if (!listShown()) return;
  final draft = builder.draft;
  final carriesOn =
      draft != null &&
      (workout == null
          ? draft.isNew
          : workout.id == builder.selectedWorkoutId);
  if (!carriesOn) {
    if (!await _confirmDiscardIfDirty(context, builder)) return;
    if (!context.mounted || !listShown()) return;
    builder.selectDay(workout);
  }
  // A route is built under the navigator, which sits above the console's
  // providers, so what the day's exercise cards read (the demo videos and the
  // plan that decides whether they can be attached) is carried across by hand.
  final demos = context.read<ExerciseDemoProvider?>();
  final licence = context.read<TrainerLicenceProvider?>();
  final carried = <SingleChildWidget>[
    if (demos != null)
      ChangeNotifierProvider<ExerciseDemoProvider>.value(value: demos),
    if (licence != null)
      ChangeNotifierProvider<TrainerLicenceProvider>.value(value: licence),
  ];
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) {
        final page = _DayEditorPage(
          builder: builder,
          clientId: clientId,
          clientName: clientName,
        );
        // A `MultiProvider` with nothing to provide is an assertion, and a
        // console built without the feature carries nothing across.
        return carried.isEmpty
            ? page
            : MultiProvider(providers: carried, child: page);
      },
    ),
  );
}

/// Asks before deleting [name]. A day with logged history can't be deleted;
/// the server says so and the editor shows it.
Future<bool> _confirmDeleteDay(BuildContext context, String name) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.builderDeleteDayConfirmTitle),
      content: Text(l10n.builderDeleteDayConfirmBody(name)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: ForgeColors.statusBad),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.builderDeleteDay),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Deletes the open day and confirms with a snackbar. The messenger is taken
/// before the request: on a phone the editor that asked is closed by the time
/// the answer lands, and the confirmation belongs on the list it returns to.
Future<void> _deleteOpenDay(
  BuildContext context,
  WorkoutBuilderProvider builder,
  String clientId,
  String name,
) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  if (await builder.deleteCurrentDay(clientId)) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.builderDayDeletedConfirmation(name))),
    );
  }
}

/// A day of the plan, full screen, on a phone or tablet: the day's own app
/// bar with Delete, which client and plan this is, the day's details and its
/// exercises, and Save pinned under the thumb. See
/// `docs/trainer-workout-builder.md` §10.
///
/// The draft it edits lives in [builder], which goes on changing underneath a
/// pushed route — a refresh can give the day the server's copy, remove it, or
/// land on another plan; the trainer's own delete removes it; the client can
/// change; the window can widen past the desktop breakpoint. The page follows
/// the draft through the first and closes itself on the rest.
class _DayEditorPage extends StatefulWidget {
  final WorkoutBuilderProvider builder;
  final String clientId;
  final String clientName;

  const _DayEditorPage({
    required this.builder,
    required this.clientId,
    required this.clientName,
  });

  @override
  State<_DayEditorPage> createState() => _DayEditorPageState();
}

class _DayEditorPageState extends State<_DayEditorPage> {
  WorkoutBuilderProvider get _builder => widget.builder;

  /// The day this page edits; null until a new day's first save names it.
  String? _dayId;

  /// The day's name as last seen, for the notice when it disappears.
  String _dayName = '';

  /// Set once the page is going, so nothing closes it twice.
  bool _closing = false;

  /// The trainer's own delete is under way: its disappearance is expected,
  /// and confirmed by the delete itself rather than by a notice.
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _dayId = _builder.selectedWorkoutId;
    _dayName = _builder.draft?.name ?? '';
    _builder.addListener(_onBuilderChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Widened past the breakpoint: the desktop layout shows this same draft
    // inline, so the page steps aside and leaves it open.
    if (Breakpoints.isDesktop(context) && !_closing) _close();
  }

  @override
  void dispose() {
    _builder.removeListener(_onBuilderChanged);
    super.dispose();
  }

  void _onBuilderChanged() {
    if (_closing || !mounted) return;
    final draft = _builder.draft;
    if (_builder.loadedClientId != widget.clientId) {
      _close();
      return;
    }
    if (draft == null) {
      _close(dayGone: !_deleting);
      return;
    }
    final id = _builder.selectedWorkoutId;
    if (id != _dayId) {
      // A new day is always dirty, so a refresh never touches it: the only
      // thing that gives it an id is its own first save.
      if (_dayId != null || id == null) {
        _close(dayGone: true);
        return;
      }
      _dayId = id;
    }
    _dayName = draft.name;
    setState(() {});
  }

  /// Closes the page on the builder's account rather than the trainer's, so
  /// the provider's draft is left as it is. Pops whatever is open above the
  /// page too — a picker or a confirmation for a day that no longer exists —
  /// and pops nothing once the page is no longer on the stack.
  void _close({bool dayGone = false}) {
    _closing = true;
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final name = _dayName;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route == null || !route.isActive) return;
      navigator.popUntil((r) => r == route);
      navigator.pop();
      if (dayGone && name.isNotEmpty) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.builderDayNoLongerInPlan(name))),
        );
      }
    });
  }

  Future<void> _onPopInvoked(bool didPop, Object? _) async {
    // Left with nothing unsaved: the clean day stays open in the provider,
    // which is what a desktop-width window would show next.
    if (didPop) {
      _closing = true;
      return;
    }
    if (_builder.isSavingDay) return;
    if (!await _confirmDiscardIfDirty(context, _builder)) return;
    if (!mounted || _closing) return;
    _closing = true;
    Navigator.of(context).pop();
    _builder.discardDraftEdits();
  }

  Future<void> _delete() async {
    final name = _builder.draft?.name ?? '';
    if (!await _confirmDeleteDay(context, name)) return;
    if (!mounted) return;
    _deleting = true;
    await _deleteOpenDay(context, _builder, widget.clientId, name);
    _deleting = false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final draft = _builder.draft;

    final title = draft == null || draft.name.trim().isEmpty
        ? l10n.builderNewDay
        : draft.name.trim();

    return PopScope(
      // While a save is in flight there is nothing to discard: it is already
      // on its way. Back waits for it to settle.
      canPop: _closing || (!_builder.isDraftDirty && !_builder.isSavingDay),
      onPopInvokedWithResult: _onPopInvoked,
      child: Scaffold(
        appBar: ForgeAppBar(
          title: title,
          actions: [
            if (draft != null && !draft.isNew)
              _builder.isDeletingDay
                  ? const SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  : IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded),
                      tooltip: l10n.builderDeleteDay,
                      onPressed: _delete,
                    ),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _compactMaxWidth),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: draft == null
                    // Only while the page animates away.
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // The page covers the builder's header, where this
                          // notice otherwise lives: a trainer editing here
                          // must still see that what they edit may be stale.
                          RefreshFailedNotice(
                            failed: _builder.refreshFailed,
                            onRetry: () => _builder.refresh(widget.clientId),
                            padding: const EdgeInsets.only(bottom: 12),
                          ),
                          Expanded(
                            child: _DayEditorForm(
                              key: ValueKey(
                                '${_builder.selectedWorkoutId ?? 'new-day'}'
                                '@${_builder.draftRevision}',
                              ),
                              builder: _builder,
                              clientId: widget.clientId,
                              onPage: true,
                              clientName: widget.clientName,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Edits one day's name, metadata and exercises. Keyed by the selected day id
/// in the parent so Flutter tears this state down and rebuilds it fresh
/// whenever the trainer switches days, instead of one controller set being
/// reused across different drafts — and by the draft revision, so it does the
/// same when a refresh replaces a clean day with the server's copy.
///
/// Inline beside the day list on desktop; in [_DayEditorPage] elsewhere
/// ([onPage]) — the page hides the console's client switcher, so the form
/// names the client and plan itself, and Delete lives in the page's app bar.
class _DayEditorForm extends StatefulWidget {
  final WorkoutBuilderProvider builder;
  final String clientId;

  /// Whether the form fills [_DayEditorPage] rather than sitting beside the
  /// day list on desktop: its padding, collapsible details, the line naming
  /// the client and plan, and Delete living in the page's app bar.
  final bool onPage;

  /// Named on the page, which hides the console's client switcher.
  final String? clientName;

  const _DayEditorForm({
    super.key,
    required this.builder,
    required this.clientId,
    this.onPage = false,
    this.clientName,
  }) : assert(!onPage || clientName != null);

  @override
  State<_DayEditorForm> createState() => _DayEditorFormState();
}

class _DayEditorFormState extends State<_DayEditorForm> {
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _durationController;
  final _formKey = GlobalKey<FormState>();

  WorkoutBuilderProvider get _builder => widget.builder;

  bool get _onPage => widget.onPage;

  /// Whether the day's name/description/difficulty/duration fields are shown
  /// on the page — desktop always shows them. Starts open for a new day
  /// (there is nothing else to do yet) and closed for an existing one, which
  /// the trainer opened for its exercises. See
  /// `docs/trainer-workout-builder.md`.
  late bool _detailsExpanded;

  @override
  void initState() {
    super.initState();
    final draft = _builder.draft!;
    _detailsExpanded = draft.isNew;
    _nameController = TextEditingController(text: draft.name)
      ..addListener(() => _builder.updateDayName(_nameController.text));
    _descriptionController = TextEditingController(text: draft.description ?? '')
      ..addListener(
        () => _builder.updateDayDescription(_descriptionController.text),
      );
    _durationController =
        TextEditingController(text: draft.estimatedDurationMinutes.toString())
          ..addListener(() {
            final parsed = int.tryParse(_durationController.text);
            if (parsed != null) _builder.updateDayDuration(parsed);
          });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  Future<void> _pickExercise() async {
    final option = await showModalBottomSheet<ClientExerciseOption>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ExercisePickerSheet(
        builder: _builder,
        clientId: widget.clientId,
      ),
    );
    if (option != null) _builder.addExercise(option);
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      // A collapsed section has no fields for the Form to validate, so a
      // problem it would have caught only surfaces once `saveDraft` itself
      // rejects the day below. Either way, reveal the fields the trainer
      // needs to see.
      if (_onPage) setState(() => _detailsExpanded = true);
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final name = _builder.draft!.name;
    final saved = await _builder.saveDraft(widget.clientId);
    if (saved) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.builderDaySavedConfirmation(name))),
      );
    } else if (mounted && _onPage) {
      setState(() => _detailsExpanded = true);
    }
  }

  Future<void> _delete() async {
    final name = _builder.draft!.name;
    if (!await _confirmDeleteDay(context, name)) return;
    if (!mounted) return;
    await _deleteOpenDay(context, _builder, widget.clientId, name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final draft = _builder.draft!;
    final onPage = _onPage;
    final showDetails = !onPage || _detailsExpanded;
    final muted = colors.onSurface.withValues(alpha: 0.65);

    final dirtyBadge = _builder.isDraftDirty
        ? Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: StatusBadge(
              tone: StatusTone.warn,
              label: l10n.builderUnsavedChangesBadge,
              compact: true,
            ),
          )
        : const SizedBox.shrink();

    // On the page the app bar already names the day, so the card is the
    // day's details, summarised while it is closed.
    final dayDetailsTitle = onPage
        ? Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.builderDayDetails,
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: colors.onSurface,
                  ),
                ),
                if (!_detailsExpanded) ...[
                  const SizedBox(height: 4),
                  Text(
                    [
                      _difficultyLabel(l10n, draft.difficulty),
                      l10n.minutesShort(draft.estimatedDurationMinutes),
                    ].join(' · '),
                    style: TextStyle(
                      fontFamily: 'Exo 2',
                      fontSize: 12,
                      color: muted,
                    ),
                  ),
                ],
              ],
            ),
          )
        : SectionTitle(title: draft.isNew ? l10n.builderNewDay : draft.name);

    final dayDetailsHeader = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: dayDetailsTitle),
        dirtyBadge,
        if (onPage)
          Semantics(
            button: true,
            label: _detailsExpanded
                ? l10n.builderCollapseDayDetails
                : l10n.builderExpandDayDetails,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => setState(() => _detailsExpanded = !_detailsExpanded),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: AnimatedRotation(
                  turns: _detailsExpanded ? 0.5 : 0,
                  duration: ForgeMotion.of(context, ForgeMotion.quick),
                  child: Icon(
                    Icons.expand_more_rounded,
                    color: colors.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    final dayDetailsFields = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        TextFormField(
          controller: _nameController,
          decoration: InputDecoration(
            labelText: l10n.builderDayName,
            hintText: l10n.builderDayNameHint,
          ),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (value) => (value ?? '').trim().isEmpty
              ? l10n.errorWorkoutNameRequired
              : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _descriptionController,
          decoration: InputDecoration(labelText: l10n.planDescriptionOptional),
          maxLines: 2,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final level in const [0, 1, 2])
              ChoiceChip(
                label: Text(_difficultyLabel(l10n, level)),
                selected: draft.difficulty == level,
                onSelected: (_) => _builder.updateDayDifficulty(level),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _durationController,
          decoration: InputDecoration(labelText: l10n.builderDurationMinutes),
          keyboardType: TextInputType.number,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (value) {
            final parsed = int.tryParse(value ?? '');
            if (parsed == null || parsed < 1 || parsed > 1440) {
              return l10n.builderDurationRange;
            }
            return null;
          },
        ),
      ],
    );

    final dayDetailsCard = AppCard(
      radius: onPage ? 12 : 16,
      padding: EdgeInsets.all(onPage ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          dayDetailsHeader,
          AnimatedSize(
            duration: ForgeMotion.of(context),
            curve: ForgeMotion.curve,
            alignment: Alignment.topCenter,
            child: showDetails ? dayDetailsFields : const SizedBox.shrink(),
          ),
        ],
      ),
    );

    final exercisesCard = AppCard(
      padding: EdgeInsets.all(onPage ? 12 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: l10n.builderExercises,
            trailing: TextButton.icon(
              onPressed: _pickExercise,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(l10n.builderAddExercise),
            ),
          ),
          if (draft.exercises.isEmpty)
            EmptyStateView(
              icon: Icons.list_alt_rounded,
              title: l10n.builderNoExercisesYetTitle,
              message: l10n.builderNoExercisesYetBody,
            )
          else
            for (var i = 0; i < draft.exercises.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _ExerciseEditorCard(
                  builder: _builder,
                  index: i,
                  isFirst: i == 0,
                  isLast: i == draft.exercises.length - 1,
                ),
              ),
        ],
      ),
    );

    // The page hides the console's client switcher, and editing the wrong
    // client's plan is the mistake that costs the most — so it says whose.
    final planName = _builder.currentPlan?.name;
    final clientName = widget.clientName;
    final contextLine = !onPage || clientName == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                ClientAvatar(
                  initials: ClientAvatar.initialsFor(clientName),
                  clientId: widget.clientId,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    [clientName, if (planName != null) planName].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Exo 2',
                      fontSize: 13,
                      color: muted,
                    ),
                  ),
                ),
              ],
            ),
          );

    final saveButton = FilledButton(
      onPressed: _builder.isSavingDay ? null : _save,
      style: onPage
          ? FilledButton.styleFrom(minimumSize: const Size.fromHeight(48))
          : null,
      child: _builder.isSavingDay
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(l10n.builderSaveDay),
    );

    // Save (and, on desktop, Delete) are a sibling of the scroll view, not
    // the last thing inside it, so they stay reachable without scrolling —
    // only the exercises ever need to scroll. Per
    // `docs/app-chrome-and-insets.md` this is a plain child of the body
    // Column, not a `bottomNavigationBar` or its own `SafeArea`: the
    // Scaffold around it already owns those insets.
    final actionRow = onPage
        ? saveButton
        : Row(
            children: [
              if (!draft.isNew) ...[
                TextButton(
                  onPressed: _builder.isDeletingDay ? null : _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: ForgeColors.statusBad,
                  ),
                  child: _builder.isDeletingDay
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l10n.builderDeleteDay),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(child: saveButton),
            ],
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (contextLine != null) contextLine,
                  dayDetailsCard,
                  SizedBox(height: onPage ? 12 : 16),
                  exercisesCard,
                ],
              ),
            ),
          ),
        ),
        if (_builder.dayError != null) ...[
          const SizedBox(height: 12),
          Text(
            _builder.dayError!.localizedMessage(l10n),
            style: const TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 12,
              color: ForgeColors.statusBad,
            ),
          ),
        ],
        const SizedBox(height: 12),
        actionRow,
        // Desktop: clear of the edge. The page's SafeArea and padding already
        // keep it off the gesture bar.
        if (!onPage) const SizedBox(height: 12),
      ],
    );
  }
}

class _ExerciseEditorCard extends StatelessWidget {
  final WorkoutBuilderProvider builder;
  final int index;
  final bool isFirst;
  final bool isLast;

  const _ExerciseEditorCard({
    required this.builder,
    required this.index,
    required this.isFirst,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final entry = builder.draft!.exercises[index];
    final isDesktop = Breakpoints.isDesktop(context);

    // On mobile the sets are a full-width column, not a wrapped row of
    // pills: a 56px reps field and a 26px remove target were the two things
    // making the set list itself cramped, on top of the screen-level space
    // problem `docs/trainer-workout-builder.md` covers. Desktop keeps the
    // pill layout as-is.
    final setRows = isDesktop
        ? Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var setIndex = 0; setIndex < entry.sets.length; setIndex++)
                _SetChip(
                  key: ObjectKey(entry.sets[setIndex]),
                  builder: builder,
                  exerciseIndex: index,
                  setIndex: setIndex,
                ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 16),
                label: Text(l10n.builderAddSet),
                onPressed: () => builder.addSet(index),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var setIndex = 0; setIndex < entry.sets.length; setIndex++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _SetChip(
                    key: ObjectKey(entry.sets[setIndex]),
                    builder: builder,
                    exerciseIndex: index,
                    setIndex: setIndex,
                    dense: true,
                  ),
                ),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: () => builder.addSet(index),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l10n.builderAddSet),
                ),
              ),
            ],
          );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  entry.exerciseName,
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: colors.onSurface,
                  ),
                ),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                tooltip: l10n.builderMoveExerciseUp,
                onPressed: isFirst
                    ? null
                    : () => builder.moveExercise(index, index - 1),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                tooltip: l10n.builderMoveExerciseDown,
                onPressed: isLast
                    ? null
                    : () => builder.moveExercise(index, index + 1),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: colors.onSurface.withValues(alpha: 0.6),
                ),
                tooltip: l10n.builderRemoveExercise,
                onPressed: () => builder.removeExercise(index),
              ),
            ],
          ),
          // A demo video, only where one can be filed: not for an exercise
          // the client made themselves. Hidden entirely until the trainer's
          // videos have loaded and the server has said the feature is on.
          if (builder.mediaExerciseIdFor(entry.exerciseId) case final mediaId?) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: ExerciseDemoButton(
                mediaExerciseId: mediaId,
                exerciseName: entry.exerciseName,
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextFormField(
            key: ValueKey('note-${entry.id}-${entry.exerciseId}-$index'),
            initialValue: entry.notes,
            decoration: InputDecoration(
              labelText: l10n.builderCoachNoteLabel,
              hintText: l10n.builderCoachNoteHint,
              isDense: true,
            ),
            style: const TextStyle(fontFamily: 'Exo 2', fontSize: 13),
            maxLines: 2,
            onChanged: (value) => builder.updateExerciseNote(index, value),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.builderSets,
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontWeight: FontWeight.w700,
              fontSize: 11,
              letterSpacing: 0.4,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          setRows,
        ],
      ),
    );
  }
}

class _SetChip extends StatefulWidget {
  final WorkoutBuilderProvider builder;
  final int exerciseIndex;
  final int setIndex;

  /// Renders as a fixed-width pill on desktop (unchanged) or a full-width
  /// row with a real 44x44 remove target on mobile — see the call sites in
  /// `_ExerciseEditorCard` for which is which.
  final bool dense;

  const _SetChip({
    super.key,
    required this.builder,
    required this.exerciseIndex,
    required this.setIndex,
    this.dense = false,
  });

  @override
  State<_SetChip> createState() => _SetChipState();
}

class _SetChipState extends State<_SetChip> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final set = widget
        .builder
        .draft!
        .exercises[widget.exerciseIndex]
        .sets[widget.setIndex];
    _controller = TextEditingController(text: set.targetReps);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;

    final removeButton = Semantics(
      button: true,
      label: l10n.builderRemoveSet,
      child: InkWell(
        borderRadius: BorderRadius.circular(widget.dense ? 8 : 999),
        onTap: () => widget.builder.removeSet(
          widget.exerciseIndex,
          widget.setIndex,
        ),
        child: widget.dense
            ? const SizedBox(
                width: 44,
                height: 44,
                child: Icon(Icons.close_rounded, size: 18),
              )
            : Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: colors.onSurface.withValues(alpha: 0.5),
                ),
              ),
      ),
    );

    final repsField = TextField(
      controller: _controller,
      decoration: InputDecoration(
        hintText: l10n.builderTargetRepsHint,
        border: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(
          vertical: 8,
          horizontal: widget.dense ? 12 : 0,
        ),
      ),
      style: const TextStyle(fontFamily: 'Exo 2', fontSize: 13),
      textAlign: widget.dense ? TextAlign.start : TextAlign.center,
      onChanged: (value) => widget.builder.updateSetReps(
        widget.exerciseIndex,
        widget.setIndex,
        value,
      ),
    );

    if (widget.dense) {
      return Container(
        constraints: const BoxConstraints(minHeight: 44),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 32,
              child: Text(
                '${widget.setIndex + 1}.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Exo 2',
                  fontSize: 13,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(child: repsField),
            removeButton,
          ],
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${widget.setIndex + 1}.',
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 12,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(width: 56, child: repsField),
          removeButton,
        ],
      ),
    );
  }
}

class _ExercisePickerSheet extends StatefulWidget {
  final WorkoutBuilderProvider builder;
  final String clientId;

  const _ExercisePickerSheet({required this.builder, required this.clientId});

  @override
  State<_ExercisePickerSheet> createState() => _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends State<_ExercisePickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _createExercise() async {
    final l10n = AppLocalizations.of(context)!;
    final nameController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final created = await showDialog<ClientExerciseOption>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.builderNewExerciseTitle),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: nameController,
            autofocus: true,
            decoration: InputDecoration(labelText: l10n.builderExerciseNameLabel),
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (value) => (value ?? '').trim().isEmpty
                ? l10n.errorExerciseNameRequired
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () async {
              if (!(formKey.currentState?.validate() ?? false)) return;
              final option = await widget.builder.createExercise(
                widget.clientId,
                name: nameController.text,
              );
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop(option);
              }
            },
            child: Text(l10n.builderCreateExercise),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (created != null && mounted) {
      Navigator.of(context).pop(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final query = _query.trim().toLowerCase();
    final matches = widget.builder.exerciseLibrary
        .where((e) => query.isEmpty || e.name.toLowerCase().contains(query))
        .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.outlineVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  l10n.builderPickExerciseTitle,
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: colors.onSurface,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: l10n.builderSearchExercisesHint,
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      minLeadingWidth: 0,
                      leading: Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: ForgeColors.forgeOrange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          size: 18,
                          color: ForgeColors.forgeOrange,
                        ),
                      ),
                      title: Text(
                        l10n.builderNewExerciseAction,
                        style: const TextStyle(
                          fontFamily: 'Exo 2',
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      onTap: _createExercise,
                    ),
                    const Divider(height: 1),
                    if (matches.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text(
                            l10n.builderNoExercisesFound,
                            style: TextStyle(
                              fontFamily: 'Exo 2',
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else
                      for (final option in matches)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            option.name,
                            style: const TextStyle(
                              fontFamily: 'Exo 2',
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: option.isTrainerOwned
                              ? Text(
                                  l10n.builderTrainerOwnedTag,
                                  style: TextStyle(
                                    fontFamily: 'Exo 2',
                                    fontSize: 11,
                                    color: ForgeColors.forgeOrange,
                                  ),
                                )
                              : null,
                          onTap: () => Navigator.of(context).pop(option),
                        ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
