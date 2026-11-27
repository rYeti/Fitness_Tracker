import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/programme_assigner.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/programme_library_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/assign_programme_sheet.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/day_editor.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The trainer's programme library: build a programme once, then assign a copy
/// of it to as many clients as they like. Nothing here is about the active
/// client — the library is the trainer's own — so there is no client switcher.
/// See `docs/trainer-programme-library.md`.
class ProgrammesScreen extends StatefulWidget {
  /// Injection seam for tests.
  final TrainerConsoleRepository? repository;

  const ProgrammesScreen({super.key, this.repository});

  @override
  State<ProgrammesScreen> createState() => _ProgrammesScreenState();
}

class _ProgrammesScreenState extends State<ProgrammesScreen> {
  late final ProgrammeLibraryProvider _provider;

  @override
  void initState() {
    super.initState();
    _provider = ProgrammeLibraryProvider(repository: widget.repository);
    _loadAndLand();
  }

  /// Reads the library, and on desktop opens the first programme: a wide
  /// window shows a programme beside the list, and an empty pane next to a
  /// list is a step the trainer has to take for nothing. On a phone the list
  /// is the page, and opening a programme is a navigation.
  Future<void> _loadAndLand() async {
    await _provider.load();
    if (!mounted) return;
    if (Breakpoints.isDesktop(context) &&
        _provider.selectedProgrammeId == null &&
        _provider.programmes.isNotEmpty) {
      await _provider.selectProgramme(_provider.programmes.first.id);
    }
  }

  @override
  void dispose() {
    _provider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ProgrammeLibraryProvider>.value(
      value: _provider,
      child: Consumer<ProgrammeLibraryProvider>(
        builder: (context, library, _) {
          final isDesktop = Breakpoints.isDesktop(context);
          return Scaffold(
            body: SafeArea(
              child: Padding(
                padding: EdgeInsets.all(isDesktop ? 32 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Header(isDesktop: isDesktop, library: library),
                    const SizedBox(height: 24),
                    Expanded(
                      child: _Body(
                        isDesktop: isDesktop,
                        library: library,
                        onRetry: _loadAndLand,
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
  final ProgrammeLibraryProvider library;

  const _Header({required this.isDesktop, required this.library});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    final title = Text(
      l10n.programmesTitle,
      style: TextStyle(
        fontFamily: 'Montserrat',
        fontWeight: FontWeight.w800,
        fontSize: isDesktop ? 26 : 20,
        letterSpacing: -0.3,
        color: colors.onSurface,
      ),
    );

    // Offered with a library to add to; with none, the empty state carries it.
    final newButton = library.hasLoaded && library.programmes.isNotEmpty
        ? FilledButton.icon(
            onPressed: () => _showDetailsDialog(context, library),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(l10n.programmeNew),
          )
        : const SizedBox.shrink();

    if (isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [Expanded(child: title), newButton],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        if (library.hasLoaded && library.programmes.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: newButton),
        ],
      ],
    );
  }
}

class _Body extends StatelessWidget {
  final bool isDesktop;
  final ProgrammeLibraryProvider library;
  final VoidCallback onRetry;

  const _Body({
    required this.isDesktop,
    required this.library,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (!library.hasLoaded && library.error == null) {
      return LoadingSkeleton(semanticsLabel: l10n.loading);
    }
    if (!library.hasLoaded) {
      return ErrorStateView(
        message: library.error!.localizedMessage(l10n),
        onRetry: onRetry,
      );
    }
    if (library.programmes.isEmpty) {
      return EmptyStateView(
        icon: Icons.library_books_outlined,
        title: l10n.programmesEmptyTitle,
        message: l10n.programmesEmptyBody,
        action: FilledButton.icon(
          onPressed: () => _showDetailsDialog(context, library),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(l10n.programmeNew),
        ),
        inCard: true,
      );
    }

    final list = _ProgrammeList(library: library, isDesktop: isDesktop);
    if (!isDesktop) return list;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 280, child: list),
        const SizedBox(width: 24),
        Expanded(child: _ProgrammePane(library: library, isDesktop: true)),
      ],
    );
  }
}

// ── The list ────────────────────────────────────────────────────────────────

class _ProgrammeList extends StatelessWidget {
  final ProgrammeLibraryProvider library;
  final bool isDesktop;

  const _ProgrammeList({required this.library, required this.isDesktop});

  Future<void> _open(BuildContext context, ProgrammeSummary programme) async {
    final sameProgramme = library.selectedProgrammeId == programme.id;
    if (!sameProgramme) {
      if (!await confirmDiscardIfDirty(context, library)) return;
      if (!context.mounted) return;
      // Not awaited: it is a read, and the page it opens shows it loading.
      library.selectProgramme(programme.id);
    }
    if (!isDesktop && context.mounted) await _openProgrammePage(context, library);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        for (final programme in library.programmes)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _ProgrammeTile(
              programme: programme,
              selected: isDesktop && library.selectedProgrammeId == programme.id,
              onTap: () => _open(context, programme),
            ),
          ),
      ],
    );
  }
}

class _ProgrammeTile extends StatelessWidget {
  final ProgrammeSummary programme;
  final bool selected;
  final VoidCallback onTap;

  const _ProgrammeTile({
    required this.programme,
    required this.selected,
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

    // One node for the tile: the card's InkWell and the two texts below would
    // otherwise each be read.
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: programme.name,
      value: meta,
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
                    programme.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: selected ? colors.primary : colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    maxLines: 2,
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

// ── The open programme ─────────────────────────────────────────────────────

class _ProgrammePane extends StatelessWidget {
  final ProgrammeLibraryProvider library;
  final bool isDesktop;

  const _ProgrammePane({required this.library, required this.isDesktop});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (library.selectedProgrammeId == null) {
      return EmptyStateView(
        icon: Icons.library_books_outlined,
        title: l10n.programmeSelectTitle,
        message: l10n.programmeSelectBody,
        inCard: true,
      );
    }
    if (library.isLoadingProgramme) {
      return LoadingSkeleton(semanticsLabel: l10n.loading);
    }
    if (library.programmeError != null) {
      return ErrorStateView(
        message: library.programmeError!.localizedMessage(l10n),
        onRetry: library.retryProgramme,
      );
    }
    final programme = library.programme;
    if (programme == null) return const SizedBox.shrink();
    return _ProgrammeView(
      library: library,
      programme: programme,
      isDesktop: isDesktop,
    );
  }
}

class _ProgrammeView extends StatelessWidget {
  final ProgrammeLibraryProvider library;
  final Programme programme;
  final bool isDesktop;

  const _ProgrammeView({
    required this.library,
    required this.programme,
    required this.isDesktop,
  });

  Future<void> _selectDay(BuildContext context, ClientWorkout? day) async {
    if (!await confirmDiscardIfDirty(context, library)) return;
    library.selectDay(day);
  }

  /// Opens [day] — a new day, when it is null — on the phone's day page. A day
  /// already open is carried on with, not opened again: after a desktop window
  /// narrows mid-edit the draft is still there, and `selectDay` would replace it.
  Future<void> _openDay(BuildContext context, ClientWorkout? day) async {
    bool listShown() => ModalRoute.of(context)?.isCurrent ?? false;
    if (!listShown()) return;
    final draft = library.draft;
    final carriesOn =
        draft != null &&
        (day == null ? draft.isNew : day.id == library.selectedDayId);
    if (!carriesOn) {
      if (!await confirmDiscardIfDirty(context, library)) return;
      if (!context.mounted || !listShown()) return;
      library.selectDay(day);
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _withLibrary(context, library, const _DayPage()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final days = library.days;
    final l10n = AppLocalizations.of(context)!;

    final Widget daysArea;
    if (!isDesktop) {
      if (days.isEmpty) {
        daysArea = _NoDays(onAdd: () => _openDay(context, null));
      } else {
        final draft = library.draft;
        // Only reachable after a desktop window narrowed with an edit open: the
        // draft lives in the provider, so the card it belongs to says so.
        final dirtyDayId =
            library.isDraftDirty && draft != null && !draft.isNew
            ? library.selectedDayId
            : null;
        daysArea = DayCardList(
          days: days,
          dirtyDayId: dirtyDayId,
          onOpen: (day) => _openDay(context, day),
        );
      }
    } else {
      final Widget editor;
      if (library.draft == null) {
        editor = days.isEmpty
            ? _NoDays(onAdd: () => _selectDay(context, null))
            : EmptyStateView(
                icon: Icons.event_note_rounded,
                title: l10n.builderChooseDayTitle,
                message: l10n.builderChooseDayBody,
                inCard: true,
              );
      } else {
        editor = DayEditorForm(
          // The revision too: discarding gives the day the server's copy, and
          // the fields built from the edited one have to be built again.
          key: ValueKey(
            '${library.selectedDayId ?? 'new-day'}@${library.draftRevision}',
          ),
          editor: library,
          onSave: library.saveDraft,
          onDelete: library.deleteCurrentDay,
          onCreateExercise: library.createExercise,
        );
      }
      // The day list gives way on a narrow pane (a 1080 px window leaves about 470 px):
      // the editor beside it was 228 px and "Tag speichern" wrapped onto three lines.
      daysArea = LayoutBuilder(
        builder: (context, box) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: box.maxWidth < 640 ? 160 : 220,
              child: SingleChildScrollView(
                child: DayChipList(
                  days: days,
                  selectedId: library.selectedDayId,
                  newDayOpen: library.draft?.isNew == true,
                  onSelect: (day) => _selectDay(context, day),
                ),
              ),
            ),
            const SizedBox(width: 24),
            Expanded(child: editor),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProgrammeCard(library: library, programme: programme, isDesktop: isDesktop),
        SizedBox(height: isDesktop ? 24 : 16),
        Expanded(child: daysArea),
      ],
    );
  }
}

/// The programme's name, description and day count, with what can be done to
/// it: change its details, delete it, assign it.
class _ProgrammeCard extends StatelessWidget {
  final ProgrammeLibraryProvider library;
  final Programme programme;
  final bool isDesktop;

  const _ProgrammeCard({
    required this.library,
    required this.programme,
    required this.isDesktop,
  });

  Future<void> _delete(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final name = programme.name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.programmeDeleteConfirmTitle),
        content: Text(l10n.programmeDeleteConfirmBody(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ForgeColors.statusBad),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.programmeDelete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (await library.deleteProgramme()) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.programmeDeletedConfirmation(name))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final busy = library.isSavingProgramme || library.isDeletingProgramme;
    final description = programme.description.trim();

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: const Icon(Icons.edit_outlined),
          tooltip: l10n.programmeEditDetails,
          onPressed: busy
              ? null
              : () => _showDetailsDialog(context, library, programme: programme),
        ),
        library.isDeletingProgramme
            ? const SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            : IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.delete_outline_rounded),
                tooltip: l10n.programmeDelete,
                onPressed: busy ? null : () => _delete(context),
              ),
      ],
    );

    final assign = FilledButton.icon(
      onPressed: busy
          ? null
          : () => AssignProgrammeSheet.show(context, programme: programme),
      icon: const Icon(Icons.group_add_outlined, size: 18),
      label: Text(l10n.programmeAssign),
    );

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          programme.name,
          style: TextStyle(
            fontFamily: 'Montserrat',
            fontWeight: FontWeight.w800,
            fontSize: isDesktop ? 20 : 18,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          [
            l10n.programmeDayCount(programme.days.length),
            if (description.isNotEmpty) description,
          ].join(' · '),
          style: TextStyle(
            fontFamily: 'Exo 2',
            fontSize: 13,
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );

    final error = library.writeError;
    return AppCard(
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Chosen by the card's own width, not the screen's: beside the sidebar and the
          // programme list a 1080 px window leaves the card about 420 px, and the title
          // was left 146 px of it and broke mid-word.
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 520
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: text),
                      const SizedBox(width: 12),
                      actions,
                      const SizedBox(width: 8),
                      assign,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Expanded(child: text), actions],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(height: 48, child: assign),
                    ],
                  ),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(
              error.localizedMessage(l10n),
              style: const TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 12,
                color: ForgeColors.statusBad,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoDays extends StatelessWidget {
  final VoidCallback onAdd;

  const _NoDays({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return EmptyStateView(
      icon: Icons.fitness_center_rounded,
      title: l10n.programmeNoDaysTitle,
      message: l10n.programmeNoDaysBody,
      action: FilledButton.icon(
        onPressed: onAdd,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: Text(l10n.builderNewDay),
      ),
      inCard: true,
    );
  }
}

// ── Creating and renaming ───────────────────────────────────────────────────

/// Opens the create form, or — with [programme] — the one that changes its
/// name and description. A dialog on every width: two fields don't earn a page.
Future<void> _showDetailsDialog(
  BuildContext context,
  ProgrammeLibraryProvider library, {
  Programme? programme,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ProgrammeDetailsDialog(library: library, programme: programme),
  );
}

class _ProgrammeDetailsDialog extends StatefulWidget {
  final ProgrammeLibraryProvider library;

  /// The programme being renamed; null while creating one.
  final Programme? programme;

  const _ProgrammeDetailsDialog({required this.library, required this.programme});

  @override
  State<_ProgrammeDetailsDialog> createState() => _ProgrammeDetailsDialogState();
}

class _ProgrammeDetailsDialogState extends State<_ProgrammeDetailsDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.programme?.name ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.programme?.description ?? '',
  );
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final name = _name.text.trim();
    final creating = widget.programme == null;
    final saved = creating
        ? await widget.library.createProgramme(
            name: name,
            description: _description.text,
          )
        : await widget.library.updateDetails(
            name: name,
            description: _description.text,
          );
    if (!saved) return;
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          creating
              ? l10n.programmeCreatedConfirmation(name)
              : l10n.programmeSavedConfirmation(name),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final creating = widget.programme == null;

    return ListenableBuilder(
      listenable: widget.library,
      builder: (context, _) {
        final saving = widget.library.isSavingProgramme;
        final error = widget.library.writeError;
        return AlertDialog(
          title: Text(creating ? l10n.programmeNew : l10n.programmeEditDetails),
          content: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _name,
                  autofocus: true,
                  decoration: InputDecoration(labelText: l10n.programmeNameLabel),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? l10n.errorProgrammeNameRequired
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  decoration: InputDecoration(
                    labelText: l10n.planDescriptionOptional,
                  ),
                  maxLines: 2,
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    error.localizedMessage(l10n),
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
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(context).pop(),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: saving ? null : _submit,
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      creating ? l10n.programmeCreate : l10n.programmeSaveDetails,
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ── The phone's pages ───────────────────────────────────────────────────────

/// A pushed route is not under the console's providers, so what its pages read
/// is handed across — the same three the console's sections are given.
Widget _withLibrary(
  BuildContext context,
  ProgrammeLibraryProvider library,
  Widget page,
) {
  final assigner = context.read<ProgrammeAssigner>();
  final activeClient = context.read<ActiveClientProvider>();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ProgrammeLibraryProvider>.value(value: library),
      ChangeNotifierProvider<ProgrammeAssigner>.value(value: assigner),
      ChangeNotifierProvider<ActiveClientProvider>.value(value: activeClient),
    ],
    child: page,
  );
}

Future<void> _openProgrammePage(
  BuildContext context,
  ProgrammeLibraryProvider library,
) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _withLibrary(context, library, const _ProgrammePage()),
    ),
  );
}

/// The open programme, full screen, on a phone or tablet: its days as cards,
/// and what can be done to the programme. Leaves the programme closed, so the
/// list is what the library shows again.
class _ProgrammePage extends StatelessWidget {
  const _ProgrammePage();

  @override
  Widget build(BuildContext context) {
    final library = context.watch<ProgrammeLibraryProvider>();
    final l10n = AppLocalizations.of(context)!;
    final name = library.programme?.name ?? '';

    // Deleted from this page, or closed: nothing left to show.
    if (library.selectedProgrammeId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
          Navigator.of(context).pop();
        }
      });
    }

    return PopScope(
      canPop: !library.isDraftDirty && !library.isSavingDay,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          library.closeProgramme();
          return;
        }
        if (library.isSavingDay) return;
        if (!await confirmDiscardIfDirty(context, library)) return;
        if (!context.mounted) return;
        Navigator.of(context).pop();
        library.closeProgramme();
      },
      child: Scaffold(
        appBar: ForgeAppBar(title: name.isEmpty ? l10n.programmesTitle : name),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: compactMaxWidth),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _ProgrammePane(library: library, isDesktop: false),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One day of the open programme, full screen: its details and exercises, and
/// Save pinned under the thumb.
///
/// The draft lives in the provider, which goes on changing under a pushed
/// route — a delete removes the day, a close takes the programme away, the
/// window can widen past the desktop breakpoint — so the page closes itself
/// when the day it edits is gone.
class _DayPage extends StatefulWidget {
  const _DayPage();

  @override
  State<_DayPage> createState() => _DayPageState();
}

class _DayPageState extends State<_DayPage> {
  bool _closing = false;

  /// Closes the page on the library's account rather than the trainer's, so the
  /// provider's draft is left as it is.
  void _close() {
    if (_closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    });
  }

  Future<void> _delete(ProgrammeLibraryProvider library) async {
    final name = library.draft?.name ?? '';
    if (!await confirmDeleteDay(context, name)) return;
    if (!mounted) return;
    await deleteOpenDay(context, name, library.deleteCurrentDay);
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<ProgrammeLibraryProvider>();
    final l10n = AppLocalizations.of(context)!;
    final draft = library.draft;

    // Widened past the breakpoint: the desktop layout shows this same draft
    // inline, so the page steps aside and leaves it open.
    if (draft == null || Breakpoints.isDesktop(context)) _close();

    final title = draft == null || draft.name.trim().isEmpty
        ? l10n.builderNewDay
        : draft.name.trim();

    return PopScope(
      // While a save is in flight there is nothing to discard: it is already on
      // its way. Back waits for it to settle.
      canPop: _closing || (!library.isDraftDirty && !library.isSavingDay),
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || library.isSavingDay) return;
        if (!await confirmDiscardIfDirty(context, library)) return;
        if (!context.mounted) return;
        _closing = true;
        Navigator.of(context).pop();
        library.discardDraftEdits();
      },
      child: Scaffold(
        appBar: ForgeAppBar(
          title: title,
          actions: [
            if (draft != null && !draft.isNew)
              library.isDeletingDay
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
                      onPressed: () => _delete(library),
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
                    : DayEditorForm(
                        key: ValueKey(
                          '${library.selectedDayId ?? 'new-day'}'
                          '@${library.draftRevision}',
                        ),
                        editor: library,
                        onSave: library.saveDraft,
                        onDelete: library.deleteCurrentDay,
                        onCreateExercise: library.createExercise,
                        onPage: true,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
