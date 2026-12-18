import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/core/widgets/forge_nav_bar.dart';
import 'package:ForgeForm/feature/chat/presentation/providers/chat_provider.dart';
import 'package:ForgeForm/core/widgets/unread_badge.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/check_ins_provider.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

enum TrainerConsoleRoute {
  dashboard,
  messages,
  builder,
  programmes,
  nutrition,
  sessionReview,
  checkIns,
}

/// Nav metadata in one place, so the sidebar and the bottom bar can't drift
/// apart. `shortLabel` is what fits under a bottom-tab icon.
extension TrainerConsoleRouteInfo on TrainerConsoleRoute {
  String label(AppLocalizations l10n) => switch (this) {
    TrainerConsoleRoute.dashboard => l10n.consoleNavDashboard,
    TrainerConsoleRoute.messages => l10n.consoleNavMessages,
    TrainerConsoleRoute.builder => l10n.consoleNavBuilder,
    TrainerConsoleRoute.programmes => l10n.consoleNavProgrammes,
    TrainerConsoleRoute.nutrition => l10n.consoleNavNutrition,
    TrainerConsoleRoute.sessionReview => l10n.consoleNavSessionReview,
    TrainerConsoleRoute.checkIns => l10n.consoleNavCheckIns,
  };

  String shortLabel(AppLocalizations l10n) => switch (this) {
    TrainerConsoleRoute.dashboard => l10n.consoleNavDashboardShort,
    TrainerConsoleRoute.messages => l10n.consoleNavMessagesShort,
    TrainerConsoleRoute.builder => l10n.consoleNavBuilderShort,
    TrainerConsoleRoute.programmes => l10n.consoleNavProgrammesShort,
    TrainerConsoleRoute.nutrition => l10n.consoleNavNutritionShort,
    TrainerConsoleRoute.sessionReview => l10n.consoleNavSessionReviewShort,
    TrainerConsoleRoute.checkIns => l10n.consoleNavCheckInsShort,
  };

  /// The name a screen reader announces: the section, and what its badge counts.
  String semanticLabel(AppLocalizations l10n, int count) {
    if (count <= 0) return label(l10n);
    return switch (this) {
      TrainerConsoleRoute.checkIns => '${label(l10n)}, ${l10n.checkInsToReviewCount(count)}',
      _ => '${label(l10n)}, ${l10n.chatUnreadCount(count)}',
    };
  }

  /// Outlined by default, filled when active — per the handoff's icon rule.
  IconData get icon => switch (this) {
    TrainerConsoleRoute.dashboard => Icons.dashboard_outlined,
    TrainerConsoleRoute.messages => Icons.forum_outlined,
    TrainerConsoleRoute.builder => Icons.fitness_center_outlined,
    TrainerConsoleRoute.programmes => Icons.library_books_outlined,
    TrainerConsoleRoute.nutrition => Icons.restaurant_outlined,
    TrainerConsoleRoute.sessionReview => Icons.assignment_turned_in_outlined,
    TrainerConsoleRoute.checkIns => Icons.event_available_outlined,
  };

  IconData get activeIcon => switch (this) {
    TrainerConsoleRoute.dashboard => Icons.dashboard_rounded,
    TrainerConsoleRoute.messages => Icons.forum_rounded,
    TrainerConsoleRoute.builder => Icons.fitness_center_rounded,
    TrainerConsoleRoute.programmes => Icons.library_books_rounded,
    TrainerConsoleRoute.nutrition => Icons.restaurant_rounded,
    TrainerConsoleRoute.sessionReview => Icons.assignment_turned_in_rounded,
    TrainerConsoleRoute.checkIns => Icons.event_available_rounded,
  };
}

/// App-shell for the Trainer Console: 240px charcoal sidebar + nav on
/// desktop (>1024px), bottom tab bar on mobile. Tablet inherits mobile until a
/// screen visibly needs its own layout (see CLAUDE.md breakpoints).
///
/// This does NOT own the active-client (client-switcher) state — that's shared
/// across Chat/Builder/Nutrition/Session Review and lives in an
/// ActiveClientProvider registered above this shell.
class TrainerConsoleShell extends StatelessWidget {
  final TrainerConsoleRoute currentRoute;
  final ValueChanged<TrainerConsoleRoute> onRouteSelected;
  final Widget child;

  /// Leaves the console for the trainee-facing app. Null when the console was
  /// pushed as a route (the back gesture already covers it); set on web, where
  /// the console is the landing surface and there is nothing to pop.
  final VoidCallback? onExitConsole;

  const TrainerConsoleShell({
    super.key,
    required this.currentRoute,
    required this.onRouteSelected,
    required this.child,
    this.onExitConsole,
  });

  static const _routes = TrainerConsoleRoute.values;

  @override
  Widget build(BuildContext context) {
    final isDesktop = Breakpoints.isDesktop(context);

    // Nullable on purpose: TrainerConsoleHome only registers a ChatProvider when
    // the chat stack could be built, and the other four sections have nothing to
    // do with chat. `provider` returns null for a nullable type rather than
    // throwing, which is exactly the behaviour wanted here — no badge, no crash.
    //
    // Watching from the shell rather than passing a count in from the console:
    // the shell already sits inside the provider, and `child` is constructed by
    // the parent, so a rebuild here re-inserts the identical widget instance and
    // never reaches the five sections underneath it.
    final unread = context.watch<ChatProvider?>()?.totalUnread ?? 0;
    // The same for check-ins waiting for review: null where no inbox was provided.
    final toReview = context.watch<CheckInsProvider?>()?.toReview ?? 0;
    final badges = {
      TrainerConsoleRoute.messages: unread,
      TrainerConsoleRoute.checkIns: toReview,
    };

    if (isDesktop) {
      return Scaffold(
        body: Row(
          children: [
            _Sidebar(
              currentRoute: currentRoute,
              onRouteSelected: onRouteSelected,
              onExitConsole: onExitConsole,
              badges: badges,
            ),
            Expanded(child: child),
          ],
        ),
      );
    }

    // The bar is the Scaffold's, not the first child of a Column.
    //
    // As a Column child it wrapped itself in its own SafeArea, which removes
    // the status-bar inset for its own subtree only — the sibling holding the
    // sections kept the full inset, and all five sections have a SafeArea of
    // their own, so the inset was paid twice and every tab opened with a band
    // of dead space under the bar. Handing the bar to the Scaffold makes the
    // framework remove the top padding from `body` exactly once.
    return Scaffold(
      appBar: ForgeAppBar(
        title: AppLocalizations.of(context)!.trainerConsole,
        // A tab root, not a pushed page — except when it *is* pushed (from
        // Settings on mobile), and then the framework's own back button is
        // the right affordance and `onExitConsole` is null.
        automaticallyImplyLeading: onExitConsole == null,
        actions: onExitConsole == null
            ? null
            : [_ExitAction(onExitConsole: onExitConsole!)],
      ),
      body: child,
      bottomNavigationBar: _BottomNav(
        currentRoute: currentRoute,
        onRouteSelected: onRouteSelected,
        badges: badges,
      ),
    );
  }
}

/// Leaves the console for the trainee app, from the console's own app bar.
///
/// Narrow layouts have no sidebar to hold the exit, so it rides in the bar's
/// actions — but only when there is no back gesture to rely on.
class _ExitAction extends StatelessWidget {
  final VoidCallback onExitConsole;

  const _ExitAction({required this.onExitConsole});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: TextButton.icon(
        onPressed: onExitConsole,
        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
        label: Text(l10n.consoleMyTraining),
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          // 44px minimum tap target, per CLAUDE.md — TextButton's default
          // height is 36.
          minimumSize: const Size(0, 44),
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final TrainerConsoleRoute currentRoute;
  final ValueChanged<TrainerConsoleRoute> onRouteSelected;
  final VoidCallback? onExitConsole;
  final Map<TrainerConsoleRoute, int> badges;

  const _Sidebar({
    required this.currentRoute,
    required this.onRouteSelected,
    required this.badges,
    this.onExitConsole,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: 240,
      // Charcoal in both themes, per the handoff — the sidebar is brand
      // chrome, not a themed surface.
      color: ForgeColors.charcoal,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 28),
              child: Text(
                'ForgeForm',
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontWeight: FontWeight.w800,
                  fontSize: 19,
                  letterSpacing: -0.3,
                  color: Colors.white,
                ),
              ),
            ),
            for (final route in TrainerConsoleShell._routes)
              _SidebarItem(
                route: route,
                selected: route == currentRoute,
                onTap: () => onRouteSelected(route),
                // Messages and Check-ins carry a count; a badge hides itself at zero.
                count: badges[route] ?? 0,
              ),
            const Spacer(),
            if (onExitConsole != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Semantics(
                  button: true,
                  label: l10n.consoleSwitchToMyTraining,
                  excludeSemantics: true,
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: onExitConsole,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Icon(
                              Icons.swap_horiz_rounded,
                              size: 20,
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l10n.consoleMyTraining,
                                style: TextStyle(
                                  fontFamily: 'Exo 2',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: 0.8),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Text(
                l10n.trainerConsole,
                style: TextStyle(
                  fontFamily: 'Exo 2',
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final TrainerConsoleRoute route;
  final bool selected;
  final VoidCallback onTap;
  final int count;

  const _SidebarItem({
    required this.route,
    required this.selected,
    required this.onTap,
    this.count = 0,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final color = selected ? ForgeColors.forgeOrange : Colors.white;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Semantics(
        selected: selected,
        button: true,
        // Explicit label: without it the icon and text announce as two loose
        // nodes and the item has no accessible name of its own. The count goes
        // in the label rather than being left to the badge — `excludeSemantics`
        // drops the badge's own text, and an orange pill nobody announces is
        // invisible to a screen reader.
        label: route.semanticLabel(l10n, count),
        excludeSemantics: true,
        child: Material(
          color: selected
              ? ForgeColors.forgeOrange.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(
                    selected ? route.activeIcon : route.icon,
                    size: 22,
                    // Unselected icons sit back so the active one reads first.
                    color: selected ? color : color.withValues(alpha: 0.7),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      route.label(l10n),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: selected ? color : color.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                  if (count > 0) ...[
                    const SizedBox(width: 8),
                    UnreadBadge(count: count),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Seven destinations don't fit a phone's bottom bar: a Material 3
/// [NavigationBar] splits the width equally, so each got ~51dp at 360dp and
/// "Check-ins" wrapped (German "Bibliothek" and "Rückblick" cannot fit at all).
/// A bar holds at most five, so the four a trainer reaches for most stay and the
/// rest sit behind "More". See docs/text-wrap-check.md. Each label must fit
/// its 72dp at 130 % text, where [NavigationBar] caps it
/// (docs/agent-tester-findings-2026-12.md §9).
class _BottomNav extends StatelessWidget {
  static const _tabs = [
    TrainerConsoleRoute.dashboard,
    TrainerConsoleRoute.messages,
    TrainerConsoleRoute.builder,
    TrainerConsoleRoute.sessionReview,
  ];
  static const _more = [
    TrainerConsoleRoute.programmes,
    TrainerConsoleRoute.nutrition,
    TrainerConsoleRoute.checkIns,
  ];

  final TrainerConsoleRoute currentRoute;
  final ValueChanged<TrainerConsoleRoute> onRouteSelected;
  final Map<TrainerConsoleRoute, int> badges;

  const _BottomNav({
    required this.currentRoute,
    required this.onRouteSelected,
    required this.badges,
  });

  Future<void> _openMore(BuildContext context) async {
    final picked = await showModalBottomSheet<TrainerConsoleRoute>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _MoreSheet(
        currentRoute: currentRoute,
        badges: badges,
      ),
    );
    if (picked != null) onRouteSelected(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final moreCount = _more.fold(0, (sum, r) => sum + (badges[r] ?? 0));
    final tabIndex = _tabs.indexOf(currentRoute);
    return ForgeNavBar(
      selectedIndex: tabIndex >= 0 ? tabIndex : _tabs.length,
      onSelected: (index) => index < _tabs.length
          ? onRouteSelected(_tabs[index])
          : _openMore(context),
      destinations: [
        for (final route in _tabs)
          ForgeNavDestination(
            label: route.shortLabel(l10n),
            icon: route.icon,
            activeIcon: route.activeIcon,
            // Messages carries a count; a badge hides itself at zero.
            badgeCount: badges[route] ?? 0,
            semanticLabel: route.semanticLabel(l10n, badges[route] ?? 0),
          ),
        ForgeNavDestination(
          label: l10n.consoleNavMore,
          icon: Icons.more_horiz,
          activeIcon: Icons.more_horiz_rounded,
          // Only Check-ins counts today; the badge keeps a waiting review
          // visible while its tab is out of sight.
          badgeCount: moreCount,
          semanticLabel: moreCount > 0
              ? '${l10n.consoleNavMore}, ${l10n.checkInsToReviewCount(moreCount)}'
              : l10n.consoleNavMore,
        ),
      ],
    );
  }
}

/// The destinations that don't fit the bar, under their full names.
class _MoreSheet extends StatelessWidget {
  final TrainerConsoleRoute currentRoute;
  final Map<TrainerConsoleRoute, int> badges;

  const _MoreSheet({required this.currentRoute, required this.badges});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // useSafeArea on the sheet keeps it off the status bar and the sides only;
    // the bottom edge is the content's, or the last row sits under the
    // system navigation bar.
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final route in _BottomNav._more)
            ListTile(
              selected: route == currentRoute,
              // Same pair as navigationBarTheme: raw orange fails on white.
              selectedColor: Theme.of(context).brightness == Brightness.dark
                  ? ForgeColors.forgeOrange
                  : ForgeColors.forgeOrangeOnLight,
              leading: Icon(
                route == currentRoute ? route.activeIcon : route.icon,
              ),
              title: Text(route.label(l10n)),
              trailing: (badges[route] ?? 0) > 0
                  ? UnreadBadge(count: badges[route]!)
                  : null,
              onTap: () => Navigator.of(context).pop(route),
            ),
        ],
      ),
    );
  }
}
