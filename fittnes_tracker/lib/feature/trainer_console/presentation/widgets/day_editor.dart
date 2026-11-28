import 'package:flutter/material.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/forge_motion.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/day_draft_editor.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/exercise_demo_editor.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

// The day editor: the widgets that edit one day of a plan or a programme —
// its details, its exercises and their sets — shared by the Workout Builder and
// the programme library. They hold no client and no programme: the draft and
// its edits come from a [DayDraftEditor], and saving, deleting and creating an
// exercise from callbacks. See `docs/trainer-programme-library.md`.

/// Confirms discarding an unsaved draft before switching away from it.
/// Returns true if the caller should proceed.
Future<bool> confirmDiscardIfDirty(
  BuildContext context,
  DayDraftEditor editor,
) async {
  if (!editor.isDraftDirty) return true;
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


/// The desktop column of day chips beside the inline editor.
class DayChipList extends StatelessWidget {
  final List<ClientWorkout> days;

  /// The day open in the editor; null for none, or for a day not yet saved.
  final String? selectedId;

  /// A brand-new day is open: "New day" would only open it again.
  final bool newDayOpen;
  final ValueChanged<ClientWorkout?> onSelect;

  const DayChipList({
    super.key,
    required this.days,
    required this.selectedId,
    required this.newDayOpen,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;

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
                  // One line, cut with an ellipsis: the list can be 160 px wide.
                  label: Text(
                    day.name.isEmpty ? l10n.builderNewDay : day.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  selected: selectedId == day.id,
                  onSelected: (_) => onSelect(day),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ActionChip(
                avatar: Icon(Icons.add_rounded, size: 16, color: colors.onSurface),
                label: Text(l10n.builderNewDay),
                onPressed: selectedId == null && newDayOpen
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
/// Capped at [compactMaxWidth] so a tablet gets a column, not a stretched
/// phone row; aligned to the start so its left edge stays under the plan card.
class DayCardList extends StatelessWidget {
  final List<ClientWorkout> days;

  /// The day whose card says it has unsaved changes, if any.
  final String? dirtyDayId;
  final ValueChanged<ClientWorkout?> onOpen;

  const DayCardList({
    super.key,
    required this.days,
    required this.dirtyDayId,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: compactMaxWidth),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            for (final day in days)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DayCard(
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
const double compactMaxWidth = 720;

/// One day of the plan in [DayCardList]. Trainers name days in shorthand
/// ("UK A", "OK B"), so the card also lists the day's first exercises — the
/// name alone often doesn't say which day it is.
class DayCard extends StatelessWidget {
  final ClientWorkout day;
  final bool hasUnsavedChanges;
  final VoidCallback onTap;

  const DayCard({
    super.key,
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
      difficultyLabel(l10n, day.difficulty),
    ].join(' · ');
    final preview = day.exercises
        .take(3)
        .map((e) => consoleExerciseName(
              Localizations.localeOf(context).languageCode,
              name: e.exerciseName,
              nameDe: e.exerciseNameDe,
            ))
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

String difficultyLabel(AppLocalizations l10n, int value) => switch (value) {
  0 => l10n.builderDifficultyBeginner,
  2 => l10n.builderDifficultyAdvanced,
  _ => l10n.builderDifficultyIntermediate,
};


/// Asks before deleting [name]. A day with logged history can't be deleted;
/// the server says so and the editor shows it.
Future<bool> confirmDeleteDay(BuildContext context, String name) async {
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

/// Deletes the open day ([delete] sends it, and answers whether it went) and
/// confirms with a snackbar. The messenger is taken before the request: on a
/// phone the editor that asked is closed by the time the answer lands, and the
/// confirmation belongs on the list it returns to.
Future<void> deleteOpenDay(
  BuildContext context,
  String name,
  Future<bool> Function() delete,
) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  if (await delete()) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.builderDayDeletedConfirmation(name))),
    );
  }
}


/// Edits one day's name, metadata and exercises. Keyed by the selected day id
/// in the parent so Flutter tears this state down and rebuilds it fresh
/// whenever the trainer switches days, instead of one controller set being
/// reused across different drafts — and by the draft revision, so it does the
/// same when a refresh replaces a clean day with the server's copy.
///
/// Inline beside the day list on desktop; on a page of its own elsewhere
/// ([onPage]) — the page hides the console's own chrome, so it can name where
/// the day is ([header]), and Delete lives in the page's app bar.
///
/// What the day belongs to — a client's plan, or a programme in the library —
/// is not known here: [editor] holds the draft, and saving, deleting and
/// creating an exercise are the callbacks of whoever owns it.
class DayEditorForm extends StatefulWidget {
  final DayDraftEditor editor;

  /// Saves the open day; answers whether it was saved.
  final Future<bool> Function() onSave;

  /// Deletes the open day; answers whether it went.
  final Future<bool> Function() onDelete;

  /// Creates an exercise of the trainer's own named [name] for the picker;
  /// null when it could not be.
  final Future<ClientExerciseOption?> Function(String name) onCreateExercise;

  /// Whether the form fills a page rather than sitting beside the day list on
  /// desktop: its padding, collapsible details, [header], and Delete living in
  /// the page's app bar.
  final bool onPage;

  /// A line above the day's details saying whose day this is. Wanted on a page,
  /// which hides the console's client switcher: editing the wrong client's
  /// plan is the mistake that costs the most.
  final Widget? header;

  const DayEditorForm({
    super.key,
    required this.editor,
    required this.onSave,
    required this.onDelete,
    required this.onCreateExercise,
    this.onPage = false,
    this.header,
  });

  @override
  State<DayEditorForm> createState() => _DayEditorFormState();
}

class _DayEditorFormState extends State<DayEditorForm> {
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _durationController;
  final _formKey = GlobalKey<FormState>();

  DayDraftEditor get _editor => widget.editor;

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
    final draft = _editor.draft!;
    _detailsExpanded = draft.isNew;
    _nameController = TextEditingController(text: draft.name)
      ..addListener(() => _editor.updateDayName(_nameController.text));
    _descriptionController = TextEditingController(text: draft.description ?? '')
      ..addListener(
        () => _editor.updateDayDescription(_descriptionController.text),
      );
    _durationController =
        TextEditingController(text: draft.estimatedDurationMinutes.toString())
          ..addListener(() {
            final parsed = int.tryParse(_durationController.text);
            if (parsed != null) _editor.updateDayDuration(parsed);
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
      builder: (_) => ExercisePickerSheet(
        editor: _editor,
        onCreateExercise: widget.onCreateExercise,
      ),
    );
    if (option != null) _editor.addExercise(option);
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
    final name = _editor.draft!.name;
    final saved = await widget.onSave();
    if (saved) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.builderDaySavedConfirmation(name))),
      );
    } else if (mounted && _onPage) {
      setState(() => _detailsExpanded = true);
    }
  }

  Future<void> _delete() async {
    final name = _editor.draft!.name;
    if (!await confirmDeleteDay(context, name)) return;
    if (!mounted) return;
    await deleteOpenDay(context, name, widget.onDelete);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final draft = _editor.draft!;
    final onPage = _onPage;
    final showDetails = !onPage || _detailsExpanded;
    final muted = colors.onSurface.withValues(alpha: 0.65);

    final dirtyBadge = _editor.isDraftDirty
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
                      difficultyLabel(l10n, draft.difficulty),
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
                label: Text(difficultyLabel(l10n, level)),
                selected: draft.difficulty == level,
                onSelected: (_) => _editor.updateDayDifficulty(level),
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
                child: ExerciseEditorCard(
                  editor: _editor,
                  index: i,
                  isFirst: i == 0,
                  isLast: i == draft.exercises.length - 1,
                ),
              ),
        ],
      ),
    );

    final saveButton = FilledButton(
      onPressed: _editor.isSavingDay ? null : _save,
      style: onPage
          ? FilledButton.styleFrom(minimumSize: const Size.fromHeight(48))
          : null,
      child: _editor.isSavingDay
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
                  onPressed: _editor.isDeletingDay ? null : _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: ForgeColors.statusBad,
                  ),
                  child: _editor.isDeletingDay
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
                  if (widget.header != null) widget.header!,
                  dayDetailsCard,
                  SizedBox(height: onPage ? 12 : 16),
                  exercisesCard,
                ],
              ),
            ),
          ),
        ),
        if (_editor.dayError != null) ...[
          const SizedBox(height: 12),
          Text(
            _editor.dayError!.localizedMessage(l10n),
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

class ExerciseEditorCard extends StatelessWidget {
  final DayDraftEditor editor;
  final int index;
  final bool isFirst;
  final bool isLast;

  const ExerciseEditorCard({
    super.key,
    required this.editor,
    required this.index,
    required this.isFirst,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final entry = editor.draft!.exercises[index];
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
                SetChip(
                  key: ObjectKey(entry.sets[setIndex]),
                  editor: editor,
                  exerciseIndex: index,
                  setIndex: setIndex,
                ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 16),
                label: Text(l10n.builderAddSet),
                onPressed: () => editor.addSet(index),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var setIndex = 0; setIndex < entry.sets.length; setIndex++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SetChip(
                    key: ObjectKey(entry.sets[setIndex]),
                    editor: editor,
                    exerciseIndex: index,
                    setIndex: setIndex,
                    dense: true,
                  ),
                ),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: () => editor.addSet(index),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l10n.builderAddSet),
                ),
              ),
            ],
          );

    final shownName = consoleExerciseName(
      Localizations.localeOf(context).languageCode,
      name: entry.exerciseName,
      nameDe: entry.exerciseNameDe,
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
                child: entry.isMissing
                    // The exercise was deleted from the trainer's library. The
                    // badge says so in words as well as colour, and the day
                    // cannot be assigned until the exercise is swapped.
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.programmeExerciseMissingName,
                            style: TextStyle(
                              fontFamily: 'Exo 2',
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          StatusBadge(
                            tone: StatusTone.bad,
                            label: l10n.programmeExerciseMissing,
                            compact: true,
                          ),
                        ],
                      )
                    : Text(
                        shownName,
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
                    : () => editor.moveExercise(index, index - 1),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                tooltip: l10n.builderMoveExerciseDown,
                onPressed: isLast
                    ? null
                    : () => editor.moveExercise(index, index + 1),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: colors.onSurface.withValues(alpha: 0.6),
                ),
                tooltip: l10n.builderRemoveExercise,
                onPressed: () => editor.removeExercise(index),
              ),
            ],
          ),
          // A demo video, only where one can be filed: not for an exercise
          // the client made themselves. Hidden entirely until the trainer's
          // videos have loaded and the server has said the feature is on.
          if (editor.mediaExerciseIdFor(entry.exerciseId) case final mediaId?) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: ExerciseDemoButton(
                mediaExerciseId: mediaId,
                exerciseName: shownName,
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
            onChanged: (value) => editor.updateExerciseNote(index, value),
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

class SetChip extends StatefulWidget {
  final DayDraftEditor editor;
  final int exerciseIndex;
  final int setIndex;

  /// Renders as a fixed-width pill on desktop (unchanged) or a full-width
  /// row with a real 44x44 remove target on mobile — see the call sites in
  /// [ExerciseEditorCard] for which is which.
  final bool dense;

  const SetChip({
    super.key,
    required this.editor,
    required this.exerciseIndex,
    required this.setIndex,
    this.dense = false,
  });

  @override
  State<SetChip> createState() => _SetChipState();
}

class _SetChipState extends State<SetChip> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final set = widget
        .editor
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
        onTap: () => widget.editor.removeSet(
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
      onChanged: (value) => widget.editor.updateSetReps(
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

class ExercisePickerSheet extends StatefulWidget {
  final DayDraftEditor editor;

  /// Creates an exercise of the trainer's own named [name]; null when it could
  /// not be, in which case the editor's `dayError` says so.
  final Future<ClientExerciseOption?> Function(String name) onCreateExercise;

  const ExercisePickerSheet({
    super.key,
    required this.editor,
    required this.onCreateExercise,
  });

  @override
  State<ExercisePickerSheet> createState() => _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends State<ExercisePickerSheet> {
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
              final option = await widget.onCreateExercise(nameController.text);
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
    final matches = widget.editor.exerciseLibrary
        .where((e) =>
            query.isEmpty ||
            e.name.toLowerCase().contains(query) ||
            (e.nameDe ?? '').toLowerCase().contains(query))
        .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: EdgeInsets.only(
            // Above the keyboard and the system bar both.
            bottom:
                MediaQuery.viewInsetsOf(context).bottom +
                MediaQuery.paddingOf(context).bottom,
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
                            consoleExerciseName(
                              Localizations.localeOf(context).languageCode,
                              name: option.name,
                              nameDe: option.nameDe,
                            ),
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
