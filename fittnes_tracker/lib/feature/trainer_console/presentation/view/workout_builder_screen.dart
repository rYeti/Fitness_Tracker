import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/plan_run_out_badge.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/core/utils/plan_run_out.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/plan_schedule.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/exercise_demo_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/programme_assigner.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/workout_builder_provider.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/client_data_change.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/console_live_updates.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/client_switcher.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/day_editor.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/plan_schedule_editor.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/refresh_failed_notice.dart';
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

  bool _wasShown = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Back from another section: the trainer may have built a programme there,
    // and nothing else tells this pane (the create flow's list is the trainer's,
    // not the client's).
    final shown = Visibility.of(context);
    if (shown && !_wasShown) _provider.reloadProgrammes();
    _wasShown = shown;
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

  /// The programme being assigned, and why the last assign failed.
  String? _assigningProgrammeId;
  ConsoleError? _assignError;

  /// The custom plan's schedule. A Cycle gets its start and length here and
  /// its days once the plan has some ([_ScheduleLine]).
  late PlanSchedule _schedule = PlanSchedule.freeChoice(_today());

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
      schedule: _schedule,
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

  /// Starts the client's plan from one of the trainer's programmes: asks for
  /// its schedule (Free choice already picked, so the usual case is one more
  /// tap), then assigns them a copy as their current plan and opens it to
  /// adjust. What the copy is, and why it is a copy, is in
  /// `docs/trainer-programme-library.md`.
  Future<void> _startFrom(ProgrammeSummary summary) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final assigner = context.read<ProgrammeAssigner>();
    setState(() {
      _assignError = null;
      _assigningProgrammeId = summary.id;
    });

    final programme = await widget.builder.readProgramme(summary.id);
    if (!mounted) return;
    // Not busy while the trainer is choosing: nothing is in flight.
    setState(() {
      _assigningProgrammeId = null;
      if (programme == null) _assignError = ConsoleError.loadProgrammes;
    });
    if (programme == null) return;
    final today = _today();
    final choice = await showPlanScheduleEditor(
      context,
      days: [for (final day in programme.days) (day.id, day.name)],
      initial: PlanSchedule.freeChoice(today),
      firstDate: today,
    );
    if (!mounted || choice == null) return;
    setState(() => _assigningProgrammeId = programme.id);

    final outcome = await assigner.assign(
      programme.id,
      widget.clientId,
      makeActive: true,
      schedule: choice.schedule,
    );
    if (!mounted) return;
    setState(() => _assigningProgrammeId = null);

    switch (outcome) {
      case ProgrammeAssigned(:final plan):
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              l10n.programmeAssignedToClient(programme.name, widget.clientName),
            ),
          ),
        );
        // This form is gone once the plan is taken up.
        await widget.builder.takeAssignedPlan(widget.clientId, plan);
      case ProgrammeAssignFailed(:final error):
        setState(() => _assignError = error);
      // A second tap while the first is in flight: its answer is the one that counts.
      case ProgrammeAssignAlreadyRunning():
        break;
    }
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
                  SectionTitle(title: l10n.builderCustomPlanTitle),
                  Text(
                    l10n.builderCustomPlanBody(widget.clientName),
                    style: TextStyle(
                      fontFamily: 'Exo 2',
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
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
                  ScheduleModeSelector(
                    isFreeChoice: _schedule.isFreeChoice,
                    onChanged: (free) => setState(
                      () => _schedule = _schedule.copyWith(isFreeChoice: free),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _schedule.isFreeChoice
                        ? l10n.scheduleFreeChoiceHint
                        : l10n.builderCustomCycleLater,
                    style: TextStyle(
                      fontFamily: 'Exo 2',
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (!_schedule.isFreeChoice) ...[
                    const SizedBox(height: 12),
                    ScheduleStartField(
                      date: _schedule.startDate,
                      firstDate: _today(),
                      onChanged: (date) => setState(
                        () => _schedule = _schedule.copyWith(startDate: date),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ScheduleWeeksChips(
                      weeks: _schedule.weeks,
                      onChanged: (weeks) => setState(
                        () => _schedule = _schedule.copyWith(weeks: weeks),
                      ),
                    ),
                  ],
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
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle(title: l10n.builderStartFromProgramme),
                  if (builder.programmesFailed && builder.programmes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              ConsoleError.loadProgrammes.localizedMessage(l10n),
                              style: TextStyle(
                                fontFamily: 'Exo 2',
                                fontSize: 13,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: builder.reloadProgrammes,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: Text(l10n.retry),
                          ),
                        ],
                      ),
                    )
                  else if (builder.programmes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        l10n.builderNoProgrammes,
                        style: TextStyle(
                          fontFamily: 'Exo 2',
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    for (final programme in builder.programmes)
                      _ProgrammeRow(
                        programme: programme,
                        busy: _assigningProgrammeId == programme.id,
                        onTap: _assigningProgrammeId == null
                            ? () => _startFrom(programme)
                            : null,
                      ),
                  if (_assignError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _assignError!.localizedMessage(l10n),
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
          ],
        ),
      ),
    );
  }
}

/// One of the trainer's programmes in the create form. Tapping it assigns it.
class _ProgrammeRow extends StatelessWidget {
  final ProgrammeSummary programme;
  final bool busy;
  final VoidCallback? onTap;

  const _ProgrammeRow({
    required this.programme,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final meta = [
      l10n.programmeDayCount(programme.dayCount),
      if (programme.description.trim().isNotEmpty) programme.description.trim(),
    ].join(' · ');

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: programme.name,
      value: meta,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
                  Icons.library_books_rounded,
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
                      programme.name,
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: colors.onSurface,
                      ),
                    ),
                    Text(
                      meta,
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
              const SizedBox(width: 8),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.onSurface.withValues(alpha: 0.6),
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

    final startedOn = _ScheduleLine(
      builder: builder,
      clientId: clientId,
      plan: plan,
      fontSize: isDesktop ? 12 : 11,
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
                startedOn,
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
                startedOn,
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
        _PlanRunOutBanner(builder: builder, clientId: clientId, plan: plan),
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
    if (!await confirmDiscardIfDirty(context, builder)) return;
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
                              DisplayFormat.of(context).dayMonthYear(p.startDate),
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

/// Under the plan card, on the client's active trainer Cycle when it is running
/// out: how long is left, and the one action that helps. Nothing for a plan that
/// isn't the one they are training, isn't a Cycle, or isn't the trainer's.
class _PlanRunOutBanner extends StatelessWidget {
  final WorkoutBuilderProvider builder;
  final String clientId;
  final WorkoutPlanSummary plan;

  const _PlanRunOutBanner({required this.builder, required this.clientId, required this.plan});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final extendable = plan.id == builder.activePlanId &&
        plan.assignedByTrainer &&
        !plan.isFreeChoice &&
        plan.slots.isNotEmpty &&
        plan.durationDays != null;
    final state = extendable ? planRunOut(builder.activePlanEndsOn, DateTime.now()) : null;
    if (state == null) return const SizedBox.shrink();

    final brightness = Theme.of(context).brightness;
    final tone = PlanRunOutBadge.toneOf(state);
    final color = StatusBadge.foregroundOf(tone, brightness);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: StatusBadge.tintOf(tone, brightness),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.event_busy_rounded, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                PlanRunOutBadge.labelOf(l10n, state),
                style: TextStyle(fontFamily: 'Exo 2', fontWeight: FontWeight.w700, fontSize: 13, color: color),
              ),
            ),
            if (builder.isExtendingPlan)
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            else
              TextButton(
                onPressed: () => _extend(context),
                style: TextButton.styleFrom(
                  minimumSize: Size(0, Breakpoints.isDesktop(context) ? 32 : 44),
                  foregroundColor: color,
                ),
                child: Text(l10n.scheduleExtend),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _extend(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final weeks = await showExtendPlanDialog(context, planName: plan.name);
    if (weeks == null) return;
    if (await builder.extendPlan(clientId, weeks)) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.scheduleSaved)));
    }
  }
}

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// Under the plan's name: when it started, for a plan the client built (its
/// schedule is theirs), or its schedule with the action that changes it, for
/// one a trainer gave them.
class _ScheduleLine extends StatelessWidget {
  final WorkoutBuilderProvider builder;
  final String clientId;
  final WorkoutPlanSummary plan;
  final double fontSize;

  const _ScheduleLine({
    required this.builder,
    required this.clientId,
    required this.plan,
    required this.fontSize,
  });

  /// A Cycle with no days yet has nothing on the client's calendar to replace.
  bool get _laidOut => plan.isFreeChoice || plan.slots.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final style = TextStyle(
      fontFamily: 'Exo 2',
      fontSize: fontSize,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    // The server's day is a UTC midnight; its fields are the day.
    final start = DateTime(plan.startDate.year, plan.startDate.month, plan.startDate.day);

    if (!plan.assignedByTrainer) {
      return Text(
        l10n.planStartedOn(DisplayFormat.of(context).dayMonthYear(start)),
        style: style,
      );
    }

    final summary = scheduleSummary(
      context,
      PlanSchedule(
        isFreeChoice: plan.isFreeChoice,
        slots: plan.slots,
        startDate: start,
        weeks: (plan.durationDays ?? 0) ~/ 7,
      ),
    );
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(summary, style: style),
        if (builder.isSchedulingPlan)
          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
        else
          TextButton(
            onPressed: () => _change(context),
            style: TextButton.styleFrom(
              minimumSize: Size(0, Breakpoints.isDesktop(context) ? 32 : 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(_laidOut ? l10n.scheduleChange : l10n.scheduleSetCycle),
          ),
      ],
    );
  }

  /// Asks for the new schedule, then — when it replaces sessions already on
  /// the client's calendar — for confirmation, and sends it.
  Future<void> _change(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    // From tomorrow when sessions are laid, so today's is never taken away.
    final firstDate = _laidOut ? _today().add(const Duration(days: 1)) : _today();
    final choice = await showPlanScheduleEditor(
      context,
      days: [for (final day in builder.planWorkouts) (day.id, day.name)],
      initial: PlanSchedule.of(plan, firstDate),
      firstDate: firstDate,
    );
    if (choice == null || !context.mounted) return;

    if (_laidOut) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.scheduleConfirmTitle),
          content: Text(
            l10n.scheduleConfirmBody(
              DisplayFormat.of(context).shortWeekdayDate(choice.schedule.startDate),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.scheduleChange),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    if (await builder.setPlanSchedule(clientId, choice.schedule)) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.scheduleSaved)));
    }
  }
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
    if (!await confirmDiscardIfDirty(context, builder)) return;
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
      // Only reachable after a desktop window narrowed with an edit open: the
      // draft lives in the provider, so the card it belongs to says so, and
      // tapping it carries on with the edit rather than replacing it.
      final draft = builder.draft;
      final dirtyDayId = builder.isDraftDirty && draft != null && !draft.isNew
          ? builder.selectedWorkoutId
          : null;
      return DayCardList(
        days: builder.planWorkouts,
        dirtyDayId: dirtyDayId,
        onOpen: open,
      );
    }

    final dayList = DayChipList(
      days: builder.planWorkouts,
      selectedId: builder.selectedWorkoutId,
      newDayOpen: builder.draft?.isNew == true,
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
      editor = DayEditorForm(
        // The revision too: a refresh that gives a clean day the server's
        // copy has to rebuild the fields built from the old one.
        key: ValueKey(
          '${builder.selectedWorkoutId ?? 'new-day'}'
          '@${builder.draftRevision}',
        ),
        editor: builder,
        onSave: () => builder.saveDraft(clientId),
        onDelete: () => builder.deleteCurrentDay(clientId),
        onCreateExercise: (name) => builder.createExercise(clientId, name: name),
      );
    }

    // Narrower list on a narrow pane, so the editor keeps room for its save button.
    return LayoutBuilder(
      builder: (context, box) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: box.maxWidth < 640 ? 160 : 220, child: dayList),
          const SizedBox(width: 24),
          Expanded(child: editor),
        ],
      ),
    );
  }
}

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
    if (!await confirmDiscardIfDirty(context, builder)) return;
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
    if (!await confirmDiscardIfDirty(context, _builder)) return;
    if (!mounted || _closing) return;
    _closing = true;
    Navigator.of(context).pop();
    _builder.discardDraftEdits();
  }

  Future<void> _delete() async {
    final name = _builder.draft?.name ?? '';
    if (!await confirmDeleteDay(context, name)) return;
    if (!mounted) return;
    _deleting = true;
    await deleteOpenDay(
      context,
      name,
      () => _builder.deleteCurrentDay(widget.clientId),
    );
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
              constraints: const BoxConstraints(maxWidth: compactMaxWidth),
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
                            child: DayEditorForm(
                              key: ValueKey(
                                '${_builder.selectedWorkoutId ?? 'new-day'}'
                                '@${_builder.draftRevision}',
                              ),
                              editor: _builder,
                              onSave: () => _builder.saveDraft(widget.clientId),
                              onDelete: () =>
                                  _builder.deleteCurrentDay(widget.clientId),
                              onCreateExercise: (name) => _builder
                                  .createExercise(widget.clientId, name: name),
                              onPage: true,
                              header: _ContextLine(
                                clientId: widget.clientId,
                                clientName: widget.clientName,
                                planName: _builder.currentPlan?.name,
                              ),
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

/// Whose day this is, on the phone's day page: the page hides the console's
/// client switcher, and editing the wrong client's plan is the mistake that
/// costs the most — so it says whose.
class _ContextLine extends StatelessWidget {
  final String clientId;
  final String clientName;
  final String? planName;

  const _ContextLine({
    required this.clientId,
    required this.clientName,
    required this.planName,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = colors.onSurface.withValues(alpha: 0.65);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          ClientAvatar(
            initials: ClientAvatar.initialsFor(clientName),
            clientId: clientId,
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
  }
}
