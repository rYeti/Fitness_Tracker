import 'package:ForgeForm/core/avatars/avatar_provider.dart';
import 'dart:async';
import 'package:ForgeForm/core/app_router.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/widgets/lazy_indexed_stack.dart';
import 'package:ForgeForm/feature/chat/data/chat_repository.dart';
import 'package:ForgeForm/feature/chat/data/signalr_hub_chat_client.dart';
import 'package:ForgeForm/feature/chat/presentation/providers/chat_attachment_provider.dart';
import 'package:ForgeForm/feature/chat/presentation/providers/chat_provider.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/client_data_change.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/exercise_demo_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/check_ins_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/check_ins_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/console_live_updates.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/programme_assigner.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/client_detail_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/messages_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/nutrition_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/programmes_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/session_review_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/trainer_dashboard_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/workout_builder_screen.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/trainer_console_shell.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Entry point for the Trainer Console.
///
/// Owns the things that must outlive any single screen: the shared
/// [ActiveClientProvider] (CLAUDE.md — one active client across Chat, Builder,
/// Nutrition and Session Review, switching without a navigation reload), the
/// current route, and the [TrainerLicenceProvider] — seat usage is
/// console-wide state, not the Dashboard's private business, and minting an
/// invite from one screen has to move the seat meter on another.
///
/// Screens are built on their first visit and kept alive from then on, so switching
/// sections doesn't re-fetch everything; a screen reloads only when the active client
/// actually changes, which each screen watches for itself.
///
/// The "kept alive" half used to be spelled as a plain [IndexedStack], which also builds
/// every child immediately — so opening the console mounted all five sections at once and
/// each fired its own loads for a screen nobody was looking at. [LazyIndexedStack] keeps
/// the part that was wanted and drops the part that wasn't.
class TrainerConsoleHome extends StatefulWidget {
  /// Injection seam for tests.
  final TrainerConsoleRepository? repository;

  /// Injection seam for chat, so tests never open a socket or need a database.
  final ChatRepository? chatRepository;
  /// Injection seam for tests. Defaults to a live provider.
  final TrainerLicenceProvider? licenceProvider;

  /// Injection seam for tests; built here when absent.
  final ExerciseDemoProvider? exerciseDemoProvider;

  /// Injection seam for tests, so they can say a client's data changed
  /// without a socket. Defaults to one fed by the chat connection.
  final ConsoleLiveUpdates? liveUpdates;

  final TrainerConsoleRoute initialRoute;

  /// Leaves the console for the trainee app. Set on web, where the console is
  /// the landing surface and there's no route to pop back to.
  final VoidCallback? onExitConsole;

  /// Whether switching sections should also update the address bar via
  /// `GoRouter.go`.
  ///
  /// True only for the instance [PostAuthHome] mounts at `/` or
  /// `/console/:section` — the one that actually owns that location. A
  /// console reached by pushing `/trainer-console` (Settings, on any
  /// platform) or by a notification tap is a second, independent instance
  /// layered on top of whatever page is already showing; it must never call
  /// `go()`. `go()` rebuilds the router's *entire* match list for the target
  /// location, and because `/console/:section` is a single route matched by
  /// pattern, that rebuild reuses the page already in the stack for that
  /// pattern — the original PostAuthHome instance sitting under the push —
  /// rather than the freshly pushed one. That page still carries whatever
  /// `_showTraineeApp` was last set to, so a trainer who had switched to "My
  /// Training" before opening this second console got dropped straight back
  /// into it the moment they picked a section, instead of seeing the section
  /// they tapped. See `docs/trainer-console-route-collision.md`.
  final bool syncUrl;

  /// A client to open a conversation with as soon as the console starts.
  ///
  /// "Message client" can't rely on the console it was pressed in: after a sign-in the
  /// first section change makes `go()` build a second console (a new page for
  /// `/console/:section`, see `docs/trainer-console-route-collision.md`), and the thread
  /// opened in the first one was in a chat provider nobody was looking at. The address
  /// carries the intent (`?client=`) so whichever console the router lands on applies it.
  final String? initialClientId;

  const TrainerConsoleHome({
    super.key,
    this.repository,
    this.chatRepository,
    this.licenceProvider,
    this.exerciseDemoProvider,
    this.liveUpdates,
    this.initialRoute = TrainerConsoleRoute.dashboard,
    this.initialClientId,
    this.onExitConsole,
    this.syncUrl = false,
  });

  @override
  State<TrainerConsoleHome> createState() => _TrainerConsoleHomeState();
}

class _TrainerConsoleHomeState extends State<TrainerConsoleHome> {
  static final _guid = RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$');

  late final ActiveClientProvider _activeClient;
  late final ProgrammeAssigner _assigner;

  /// The check-in inbox, here and not in its section: its count is the nav
  /// badge and the Dashboard's strip, so it has to be right whichever section
  /// the console opened on.
  late final CheckInsProvider _checkIns;
  /// Null when chat could not be constructed — see [initState]. Everything else
  /// in the console still works, so this is a missing tab, not a broken screen.
  ChatProvider? _chat;

  /// Built alongside [_chat], never per screen. Its own doc comment says why:
  /// switching the active client must not restart another thread's in-flight
  /// downloads. `MessagesScreen` used to build one of these itself, which
  /// contradicted that invariant even though Provider's element reuse
  /// happened to mask it in the common case — this is the shell CLAUDE.md's
  /// shared-state rule and the provider's own doc comment both say it
  /// belongs at.
  ChatAttachmentProvider? _attachments;

  /// Only set when this widget built the transport itself, so an injected one
  /// is never closed out from under its owner.
  SignalRHubChatClient? _signalR;

  late final TrainerLicenceProvider _licence;
  late final bool _ownsLicenceProvider;

  /// The trainer's demo videos. Theirs, not a client's, so it lives here at
  /// the shell with the other providers and survives switching client.
  late final ExerciseDemoProvider _demos;
  late final bool _ownsDemos;
  late TrainerConsoleRoute _route;

  /// When what the console shows should be read again: a client's data
  /// changed, the socket is back in the trainer's group, or the tab came back
  /// into focus.
  /// `docs/sync-architecture.md`, part four.
  late final ConsoleLiveUpdates _live;

  /// The app's, read once: the roster's refreshes reload it.
  AvatarProvider? _avatars;
  late final bool _ownsLive;
  StreamSubscription<ConsoleRefresh>? _rosterRefreshes;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _route = widget.initialRoute;
    _activeClient = ActiveClientProvider(repository: widget.repository);
    _activeClient.loadClients();
    _avatars = context.read<AvatarProvider?>()?..load();
    _assigner = ProgrammeAssigner(repository: widget.repository);
    _checkIns = CheckInsProvider(repository: widget.repository)..load();

    // Built here rather than inside MessagesScreen: it owns the SignalR
    // connection, which has to survive switching to Nutrition and back. A
    // provider created by the screen would drop the socket on every tab change.
    final injected = widget.chatRepository;
    if (injected != null) {
      _chat = ChatProvider(repository: injected);
      _attachments = ChatAttachmentProvider(
        retentionDays: () => _chat!.attachmentCapabilities.retentionDays,
        uploadProgress: _chat!.uploadProgress,
      );
    } else if (sl.isRegistered<AppDatabase>()) {
      // The console's socket, and only the console's, joins the trainer's
      // live-updates group — on every connect, since a group is joined per
      // connection id (`docs/sync-architecture.md`, part four).
      final signalR = SignalRHubChatClient(joinTrainerGroup: true);
      _signalR = signalR;
      final repository = ChatRepository(db: sl<AppDatabase>(), signalR: signalR);
      _chat = ChatProvider(repository: repository);
      _attachments = ChatAttachmentProvider(
        retentionDays: () => _chat!.attachmentCapabilities.retentionDays,
        uploadProgress: _chat!.uploadProgress,
      );

      // Not awaited: the console renders its roster and KPIs fine while the
      // socket is still opening, and the connection banner covers the gap.
      // Errors are dropped here rather than left unhandled — the failure is
      // already reported twice over, on the status stream that drives the banner
      // and again from the next joinGroup/send, which retries the connect.
      unawaited(signalR.connect().catchError((Object _) {}));
    }
    // Otherwise chat stays null. The outbox needs the local database, and
    // reaching for it unguarded meant a console that could not open *at all*
    // when it was missing — four of five sections have nothing to do with chat.

    // Started next to the connect, and for the same reason: these are network
    // round trips that must not block the console's first paint. A failure
    // leaves this device with no published key, which shows up as messages the
    // other side cannot read -- so it is retried on the next visit rather than
    // swallowed forever. See ChatProvider.prepareSession for what else rides
    // along with it and why the three are ordered rather than fired off
    // independently. Outside the branch above so an injected repository takes
    // the same path a real one does; nothing in it is a socket call.
    unawaited(_chat?.prepareSession() ?? Future<void>.value());

    // Conversations are loaded here rather than by MessagesScreen, for the same reason the
    // socket is: the sidebar's unread badge is folded from them, and loading them is what
    // joins this device to every thread's hub group. Both have to happen whether or not the
    // trainer ever opens Messages.
    unawaited(_chat?.loadConversations() ?? Future<void>.value());
    // An id is only a Guid here: it reaches a hub join, which the server checks itself.
    final startWith = widget.initialClientId;
    if (startWith != null && _guid.hasMatch(startWith)) {
      _activeClient.setActiveClient(startWith);
      unawaited(_chat?.openThread(startWith) ?? Future<void>.value());
    }
    _ownsLicenceProvider = widget.licenceProvider == null;
    _licence = widget.licenceProvider ?? TrainerLicenceProvider();
    _ownsDemos = widget.exerciseDemoProvider == null;
    _demos = widget.exerciseDemoProvider ?? ExerciseDemoProvider();

    // The same socket as chat, not a second one: the server sends
    // `ClientDataChanged` to the trainer group this connection joins. Without
    // chat there is no socket, and focus is the only thing that refreshes.
    _ownsLive = widget.liveUpdates == null;
    final signalR = _signalR;
    _live = widget.liveUpdates ??
        (signalR == null
            ? ConsoleLiveUpdates()
            : ConsoleLiveUpdates(
                changes: signalR.clientDataChanges
                    .map(ClientDataChange.tryParse)
                    .where((change) => change != null)
                    .cast<ClientDataChange>(),
                // The join, not the status: a refetch on `connected` read
                // while the connection might still be outside the group.
                // Every join, the first included, and a reconnect's first
                // join that fails.
                joined: signalR.trainerGroupJoined,
                joinFailed: signalR.trainerGroupJoinFailed,
              ));
    // The roster is the shell's, and every pane shows it in its switcher, so
    // it is refreshed here rather than by whichever pane is on screen.
    _rosterRefreshes = _live.refreshes
        .where((refresh) => refresh is RosterRefresh)
        .listen((_) {
          _activeClient.loadClients(keepShown: true);
          // Who is on the roster may have changed, and a client may have a new
          // picture. One small query; no picture already held is fetched again.
          _avatars?.load();
          // Every change event is a roster refresh, so a client sending a
          // check-in lands here too.
          _checkIns.load(keepShown: true);
        });
    // Resumed covers a browser tab or window coming back into focus as well
    // as an app coming back to the foreground.
    _lifecycle = AppLifecycleListener(onResume: _live.focusRegained);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_rosterRefreshes?.cancel() ?? Future<void>.value());
    if (_ownsLive) _live.dispose();
    _activeClient.dispose();
    _assigner.dispose();
    _checkIns.dispose();
    _chat?.dispose();
    _attachments?.dispose();
    unawaited(_signalR?.dispose() ?? Future<void>.value());
    if (_ownsLicenceProvider) _licence.dispose();
    if (_ownsDemos) _demos.dispose();
    super.dispose();
  }

  /// Opens [clientId]'s Client Detail.
  ///
  /// [waiting] is the check-in queue when this was opened from the Check-ins
  /// section: it gives the screen its "2 of 5" and a "Next client", which
  /// [replace]s the screen rather than stacking another on top.
  void _openClientDetail(
    String clientId,
    String clientName, {
    List<CheckInQueueEntry>? waiting,
    bool replace = false,
  }) {
    final route = MaterialPageRoute<void>(
      // A pushed route is not under the console's providers, so the one
      // it refreshes from is handed across.
      builder: (_) => Provider<ConsoleLiveUpdates>.value(
        value: _live,
        child: ClientDetailScreen(
          // Keyed by client so stepping to the next one builds a new screen
          // and a new provider, never the last client's under a new name.
          key: ValueKey(clientId),
          clientId: clientId,
          clientName: clientName,
          repository: widget.repository,
          reviewQueue: waiting,
          onOpenNext: waiting == null
              ? null
              : (next) => _openClientDetail(
                  next.clientId,
                  next.clientName,
                  waiting: waiting,
                  replace: true,
                ),
          onMessage: _messageClient,
        ),
      ),
    );
    final navigator = Navigator.of(context);
    if (replace) {
      navigator.pushReplacement(route);
    } else {
      navigator.push(route);
    }
  }

  /// Takes the coach from a client's detail to their chat.
  void _messageClient(String clientId) {
    // Closes the Client Detail it was pressed on, back to the console: the chat
    // is one of its sections.
    Navigator.of(context).pop();
    _activeClient.setActiveClient(clientId);
    // Messages only opens a thread on a tap in its list, so open this one here.
    _chat?.openThread(clientId);
    _selectRoute(TrainerConsoleRoute.messages, clientId: clientId);
  }

  /// Switches section *and* puts it in the address bar.
  ///
  /// The URL is written with `go` rather than `push` so the five sections stay
  /// siblings rather than stacking: a trainer moving Dashboard → Messages →
  /// Nutrition and pressing back expects Messages, not a history entry per
  /// visit. Keeping `_route` as the source of truth for the visible pane means
  /// `LazyIndexedStack` still holds each section's state across switches —
  /// routing rebuilds the URL, not the panes.
  void _selectRoute(TrainerConsoleRoute route, {String? clientId}) {
    if (route == _route) return;
    setState(() => _route = route);
    // Only the instance PostAuthHome mounts at the current location owns the
    // address bar — see the doc comment on [TrainerConsoleHome.syncUrl].
    if (!widget.syncUrl) return;
    // maybeOf, not of: the console is mounted directly in widget tests and
    // could be embedded anywhere else, and it should not require a router to
    // function. The URL is an enhancement on top of the section state, not
    // the state itself.
    final client = clientId == null ? '' : '?client=$clientId';
    GoRouter.maybeOf(context)?.go('/console/${AppRouter.segmentFor(route)}$client');
  }

  @override
  Widget build(BuildContext context) {
    final chat = _chat;
    final attachments = _attachments;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ActiveClientProvider>.value(value: _activeClient),
        ChangeNotifierProvider<TrainerLicenceProvider>.value(value: _licence),
        ChangeNotifierProvider<ExerciseDemoProvider>.value(value: _demos),
        Provider<ConsoleLiveUpdates>.value(value: _live),
        // One for the console, so an assign from the Programmes section and one
        // from the Workout Builder share the copy ids of those that may have
        // reached the server.
        ChangeNotifierProvider<ProgrammeAssigner>.value(value: _assigner),
        ChangeNotifierProvider<CheckInsProvider>.value(value: _checkIns),
        if (chat != null)
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        if (attachments != null)
          ChangeNotifierProvider<ChatAttachmentProvider>.value(value: attachments),
      ],
      child: TrainerConsoleShell(
        currentRoute: _route,
        onRouteSelected: _selectRoute,
        onExitConsole: widget.onExitConsole,
        child: LazyIndexedStack(
          index: TrainerConsoleRoute.values.indexOf(_route),
          builders: [
            (_) => TrainerDashboardScreen(
              repository: widget.repository,
              licenceProvider: _licence,
              onClientSelected: (entry) =>
                  _openClientDetail(entry.clientId, entry.clientName),
              onOpenCheckIns: () => _selectRoute(TrainerConsoleRoute.checkIns),
            ),
            (_) => chat != null ? const MessagesScreen() : const _ChatUnavailable(),
            (_) => WorkoutBuilderScreen(repository: widget.repository),
            (_) => ProgrammesScreen(repository: widget.repository),
            (_) => NutritionScreen(repository: widget.repository),
            (_) => SessionReviewScreen(repository: widget.repository),
            (_) => CheckInsScreen(
              onOpen: (row, waiting) => _openClientDetail(
                row.clientId,
                row.clientName,
                // Only an answer waiting for review has a queue to step through.
                waiting: row.status == CheckInStatus.submitted
                    ? [for (final w in waiting) (clientId: w.clientId, clientName: w.clientName)]
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown in place of Messages when the chat stack could not be built.
///
/// Says so plainly rather than rendering an empty thread: a trainer who sees a
/// blank inbox assumes nobody has written to them.
class _ChatUnavailable extends StatelessWidget {
  const _ChatUnavailable();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: SafeArea(
        child: EmptyStateView(
          icon: Icons.forum_outlined,
          title: l10n.chatUnavailable,
          message: l10n.chatUnavailableBody,
        ),
      ),
    );
  }
}
