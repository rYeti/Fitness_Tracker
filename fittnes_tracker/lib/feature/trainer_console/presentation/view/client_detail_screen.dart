import 'dart:math' as math;

import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/core/measurements/measure_label.dart';
import 'package:ForgeForm/feature/progress_photos/domain/progress_photo.dart';
import 'package:ForgeForm/feature/progress_photos/presentation/widgets/progress_photo_viewer.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/client_data_change.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/client_detail_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/console_live_updates.dart';
import 'package:ForgeForm/core/widgets/client_avatar.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/macro_summary.dart';
import 'package:ForgeForm/core/widgets/stat_tile.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/refresh_failed_notice.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/check_in_card.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/plan_run_out_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Deep dive on one client: adherence, weight trend, attendance, strength
/// progression, and today's macros.
///
/// Takes an explicit [clientId] rather than reading ActiveClientProvider —
/// this screen is reached by tapping a specific roster row, and shouldn't
/// change under the trainer if they switch the active client elsewhere.
/// A client in the review queue.
typedef CheckInQueueEntry = ({String clientId, String clientName});

class ClientDetailScreen extends StatefulWidget {
  final String clientId;
  final String clientName;

  /// Injection seam for tests.
  final TrainerConsoleRepository? repository;

  /// The clients whose check-ins are waiting, in inbox order, when this screen
  /// was opened from the Check-ins section; null when it was opened from the
  /// roster. Gives the screen its "2 of 5" and its "Next client".
  final List<CheckInQueueEntry>? reviewQueue;

  /// Opens the next client in [reviewQueue], replacing this screen.
  final ValueChanged<CheckInQueueEntry>? onOpenNext;

  /// Takes the coach to this client's chat.
  final ValueChanged<String>? onMessage;

  const ClientDetailScreen({
    super.key,
    required this.clientId,
    required this.clientName,
    this.repository,
    this.reviewQueue,
    this.onOpenNext,
    this.onMessage,
  });

  @override
  State<ClientDetailScreen> createState() => _ClientDetailScreenState();
}

class _ClientDetailScreenState extends State<ClientDetailScreen>
    with LiveRefreshPane<ClientDetailScreen> {
  late final ClientDetailProvider _provider;

  @override
  String? get liveClientId => widget.clientId;

  /// Every area: this screen shows the client's plan, attendance, weight and
  /// today's intake together.
  @override
  bool concernsLive(ConsoleRefresh refresh) {
    final concerns =
        refresh is ClientRefresh &&
        refresh.concerns(liveClientId, ClientDataArea.values.toSet());
    if (concerns && refresh.clientId == null) {
      _everythingPending = true;
    }
    return concerns;
  }

  /// Whether a focus or reconnect refetch (every client, every area) is among
  /// the ones this read stands for: those, unlike an area's change, read the
  /// photos too.
  bool _everythingPending = false;

  @override
  void refreshLive() {
    final everything = _everythingPending;
    _everythingPending = false;
    _provider.load(keepShown: true, includePhotos: everything);
  }

  @override
  void initState() {
    super.initState();
    _provider = ClientDetailProvider(
      clientId: widget.clientId,
      repository: widget.repository,
    );
    _provider.load();
  }

  @override
  void dispose() {
    _provider.dispose();
    super.dispose();
  }

  String get _initials => ClientAvatar.initialsFor(widget.clientName);

  /// This client's place in the review queue, or null when not reviewing one.
  _QueuePosition? get _queue {
    final queue = widget.reviewQueue;
    final onOpenNext = widget.onOpenNext;
    if (queue == null || onOpenNext == null) return null;
    final index = queue.indexWhere((c) => c.clientId == widget.clientId);
    if (index < 0) return null;
    return _QueuePosition(
      position: index + 1,
      total: queue.length,
      onNext: index + 1 < queue.length
          ? () => onOpenNext(queue[index + 1])
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ClientDetailProvider>.value(
      value: _provider,
      child: Consumer<ClientDetailProvider>(
        builder: (context, provider, _) {
          final isDesktop = Breakpoints.isDesktop(context);

          return Scaffold(
            appBar: AppBar(
              title: Row(
                children: [
                  ClientAvatar(
                    initials: _initials,
                    clientId: widget.clientId,
                    size: 32,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      widget.clientName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Montserrat',
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            body: SafeArea(
              child: Padding(
                padding: EdgeInsets.all(isDesktop ? 32 : 16),
                child: _Body(
                  provider: provider,
                  isDesktop: isDesktop,
                  clientName: widget.clientName,
                  queue: _queue,
                  onMessage: widget.onMessage == null
                      ? null
                      : () => widget.onMessage!(widget.clientId),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _QueuePosition {
  final int position;
  final int total;
  final VoidCallback? onNext;

  const _QueuePosition({required this.position, required this.total, this.onNext});
}

class _Body extends StatelessWidget {
  final ClientDetailProvider provider;
  final bool isDesktop;
  final String clientName;
  final _QueuePosition? queue;
  final VoidCallback? onMessage;

  const _Body({
    required this.provider,
    required this.isDesktop,
    required this.clientName,
    required this.queue,
    required this.onMessage,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (provider.isLoading && !provider.hasAnyData) {
      return LoadingSkeleton(semanticsLabel: l10n.clientDetailLoading);
    }
    // Only when nothing at all came back. The three sections load independently, so one
    // failing endpoint costs its own card and leaves the rest of the client's picture up.
    if (provider.error != null && !provider.hasAnyData) {
      return ErrorStateView(
        message: provider.error!.localizedMessage(l10n),
        onRetry: provider.load,
      );
    }

    final summary = provider.workoutSummary;
    final cards = <Widget>[
      CheckInCard(provider: provider, clientName: clientName, onMessage: onMessage),
      _StatsRow(provider: provider),
      if (summary?.currentPlan != null)
        _PlanCard(plan: summary!.currentPlan!, endsOn: summary.activePlanEndsOn),
      _WeightCard(history: provider.weightHistory, delta: provider.weightDelta),
      _MeasurementsCard(
        measurements: provider.measurements,
        failed: provider.measurementsFailed,
        onRetry: () => provider.load(keepShown: true),
      ),
      _ProgressPhotosCard(
        photos: provider.photos,
        failed: provider.photosFailed,
        onRetry: () => provider.load(keepShown: true),
      ),
      _AttendanceCard(weeks: summary?.attendance ?? const []),
      _StrengthCard(progression: summary?.strengthProgression ?? const []),
      if (provider.nutrition != null) _MacrosCard(nutrition: provider.nutrition!),
    ];

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (queue != null) _QueueBar(queue: queue!),
          RefreshFailedNotice(
            failed: provider.refreshFailed,
            onRetry: () => provider.load(keepShown: true),
            padding: const EdgeInsets.only(bottom: 16),
          ),
          for (final card in cards) ...[
            card,
            if (card != cards.last) const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

/// "2 of 5" and a way to the next client still waiting.
class _QueueBar extends StatelessWidget {
  final _QueuePosition queue;

  const _QueueBar({required this.queue});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.checkInQueuePosition(queue.position, queue.total),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (queue.onNext != null)
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: queue.onNext,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              iconAlignment: IconAlignment.end,
              label: Text(l10n.checkInNextClient),
            ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  final ClientDetailProvider provider;

  const _StatsRow({required this.provider});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final adherence = provider.overallAdherence;
    final delta = provider.weightDelta;
    final latest = provider.weightHistory.isEmpty
        ? null
        : provider.weightHistory.last.weight;

    final tiles = <Widget>[
      StatTile(
        icon: Icons.trending_up_rounded,
        accentColor: ForgeColors.statusOk,
        value: adherence == null ? '—' : '${adherence.round()}%',
        label: l10n.adherence28d,
      ),
      StatTile(
        icon: Icons.monitor_weight_outlined,
        accentColor: ForgeColors.carbsColor,
        value: latest == null ? '—' : '${_trim(context, latest)} kg',
        label: l10n.clientCurrentWeight,
      ),
      StatTile(
        icon: delta != null && delta < 0
            ? Icons.south_rounded
            : Icons.north_rounded,
        accentColor: ForgeColors.forgeOrange,
        value: delta == null ? '—' : '${delta > 0 ? '+' : ''}${_trim(context, delta)} kg',
        label: l10n.change,
      ),
    ];

    return Row(
      children: [
        for (final tile in tiles) ...[
          Expanded(child: AppCard(child: tile)),
          if (tile != tiles.last) const SizedBox(width: 12),
        ],
      ],
    );
  }

  /// Whole numbers without a decimal, the rest with one, in the locale's
  /// separator ("82,5 kg").
  static String _trim(BuildContext context, double value) =>
      DisplayFormat.of(context).decimal(
        value,
        digits: value == value.roundToDouble() ? 0 : 1,
      );
}

class _PlanCard extends StatelessWidget {
  final WorkoutPlanSummary plan;
  final DateTime? endsOn;

  const _PlanCard({required this.plan, required this.endsOn});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AppCard(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ForgeColors.forgeOrange.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.assignment_outlined,
              size: 20,
              color: ForgeColors.forgeOrange,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  plan.name,
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: colors.onSurface,
                  ),
                ),
                Text(
                  AppLocalizations.of(context)!.planStartedOn(
                    DisplayFormat.of(context).dayMonthYear(plan.startDate),
                  ),
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                // A trainer's Cycle that is running out; nothing for any other plan.
                if (plan.assignedByTrainer && !plan.isFreeChoice)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: PlanRunOutBadge(endsOn: endsOn),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Weight trend as a simple polyline. Deliberately not fl_chart: this is a
/// glanceable sparkline in a summary card, not an interactive chart.
class _WeightCard extends StatelessWidget {
  final List<ClientWeightEntry> history;
  final double? delta;

  const _WeightCard({required this.history, required this.delta});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (history.length < 2) {
      return EmptyStateView(
        icon: Icons.show_chart_rounded,
        title: l10n.weightTrendEmptyTitle,
        message: l10n.weightTrendEmptyBody,
        inCard: true,
      );
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: l10n.weightTrend,
            trailing: Text(
              l10n.entryCount(history.length),
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 12,
                color: Theme.of(
                  context,
                ).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          SizedBox(
            height: 120,
            child: Semantics(
              label: l10n.weightTrendSemantics(
                '${history.first.weight}',
                '${history.last.weight}',
              ),
              child: CustomPaint(
                painter: _SparklinePainter(
                  values: history.map((e) => e.weight).toList(),
                  color: ForgeColors.forgeOrange,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _AxisLabel(
                DisplayFormat.of(context).dayMonth(history.first.date),
              ),
              _AxisLabel(
                DisplayFormat.of(context).dayMonth(history.last.date),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Body measurements: the latest value of each measure with its change since
/// the client's first entry, and a sparkline for one chosen measure.
///
/// Five states, each with words as well as an icon: loading is the screen's
/// own skeleton (the sections settle together); [failed] has a retry of its
/// own; [ClientMeasurements.locked] says why there is nothing to see — the
/// server sent no values, so there is nothing here to hide; empty; populated.
class _MeasurementsCard extends StatefulWidget {
  final ClientMeasurements? measurements;
  final bool failed;
  final VoidCallback onRetry;

  const _MeasurementsCard({
    required this.measurements,
    required this.failed,
    required this.onRetry,
  });

  @override
  State<_MeasurementsCard> createState() => _MeasurementsCardState();
}

class _MeasurementsCardState extends State<_MeasurementsCard> {
  BodyMeasure _selected = BodyMeasure.waist;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final data = widget.measurements;

    if (data == null) {
      if (!widget.failed) return const SizedBox.shrink();
      return EmptyStateView(
        icon: Icons.error_outline_rounded,
        title: l10n.consoleMeasurementsErrorTitle,
        message: l10n.consoleMeasurementsErrorBody,
        inCard: true,
        action: OutlinedButton.icon(
          onPressed: widget.onRetry,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: Text(l10n.retry),
        ),
      );
    }
    if (data.locked) {
      return EmptyStateView(
        icon: Icons.lock_outline_rounded,
        title: l10n.consoleMeasurementsLockedTitle,
        message: l10n.consoleMeasurementsLockedBody,
        inCard: true,
      );
    }
    if (data.entries.isEmpty) {
      return EmptyStateView(
        icon: Icons.straighten,
        title: l10n.measurementsEmptyTitle,
        message: l10n.consoleMeasurementsEmptyBody,
        inCard: true,
      );
    }

    final colors = Theme.of(context).colorScheme;
    final fmt = DisplayFormat.of(context);
    String show(BodyMeasure m, double v) =>
        m.percent ? fmt.percentValue(v) : fmt.cm(v);
    final recorded = [
      for (final m in BodyMeasure.values)
        if (data.latest(m) != null) m,
    ];
    final selected = recorded.contains(_selected) ? _selected : recorded.first;
    final readings = data.readings(selected);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: l10n.bodyMeasurements,
            trailing: Text(
              l10n.entryCount(data.entries.length),
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 12,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          for (final m in recorded)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      measureLabel(l10n, m),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 14,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  Text(
                    show(m, data.latest(m)!),
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: colors.onSurface,
                    ),
                  ),
                  SizedBox(
                    width: 88,
                    child: _MeasureChange(change: data.change(m)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Semantics(
            container: true,
            label: l10n.consoleMeasurementsSelectorLabel,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in recorded)
                  ChoiceChip(
                    label: Text(measureLabel(l10n, m)),
                    selected: m == selected,
                    onSelected: (_) => setState(() => _selected = m),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (readings.length < 2)
            SizedBox(
              height: 48,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  l10n.measurementChartNotEnoughData,
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else ...[
            SizedBox(
              height: 120,
              child: Semantics(
                label: l10n.measurementsChartSemantics(
                  measureLabel(l10n, selected),
                  show(selected, readings.first.$2),
                  show(selected, readings.last.$2),
                ),
                child: CustomPaint(
                  painter: _SparklinePainter(
                    values: [for (final r in readings) r.$2],
                    color: ForgeColors.forgeOrange,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _AxisLabel(fmt.dayMonth(readings.first.$1)),
                _AxisLabel(fmt.dayMonth(readings.last.$1)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The client's latest progress photos as a small grid of thumbnails; tapping
/// one opens the viewer, which pages through all of them.
///
/// Four states, each with words as well as an icon: loading is the screen's own
/// skeleton; [failed] has a retry of its own, so one failing endpoint costs
/// this card and not the client's picture; empty; populated. A deployment with
/// no object store says so rather than looking like a client with no photos.
class _ProgressPhotosCard extends StatelessWidget {
  final ProgressPhotoList? photos;
  final bool failed;
  final VoidCallback onRetry;

  const _ProgressPhotosCard({
    required this.photos,
    required this.failed,
    required this.onRetry,
  });

  /// Enough to see how the client is changing; the viewer holds the rest.
  static const _shown = 6;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final data = photos;

    if (data == null) {
      if (!failed) return const SizedBox.shrink();
      return EmptyStateView(
        icon: Icons.error_outline_rounded,
        title: l10n.consolePhotosErrorTitle,
        message: l10n.consolePhotosErrorBody,
        inCard: true,
        action: OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: Text(l10n.retry),
        ),
      );
    }
    if (!data.enabled) {
      return EmptyStateView(
        icon: Icons.photo_camera_outlined,
        title: l10n.progressPhotos,
        message: l10n.progressPhotosUnavailableBody,
        inCard: true,
      );
    }
    if (data.photos.isEmpty) {
      return EmptyStateView(
        icon: Icons.photo_camera_outlined,
        title: l10n.progressPhotosEmptyTitle,
        message: l10n.consolePhotosEmptyBody,
        inCard: true,
      );
    }

    final colors = Theme.of(context).colorScheme;
    final latest = data.photos.take(_shown).toList();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: l10n.progressPhotos,
            trailing: Text(
              l10n.photoCount(data.photos.length),
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 12,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 120,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: latest.length,
            itemBuilder:
                (context, i) => ProgressPhotoThumbnail(
                  photo: latest[i],
                  onTap:
                      () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder:
                              (_) => ProgressPhotoViewer(
                                photos: data.photos,
                                initialIndex: i,
                              ),
                        ),
                      ),
                ),
          ),
        ],
      ),
    );
  }
}

/// A change since the first reading as an arrow and a signed number, so the
/// direction never rests on colour. Whether down is good depends on the
/// measure, so it carries no good/bad tone.
class _MeasureChange extends StatelessWidget {
  final double? change;

  const _MeasureChange({required this.change});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final value = change;
    final style = TextStyle(
      fontFamily: 'Exo 2',
      fontSize: 13,
      color: colors.onSurfaceVariant,
    );
    if (value == null) {
      return Text('—', textAlign: TextAlign.end, style: style);
    }
    final rounded = (value * 10).round();
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (rounded != 0)
          Icon(
            rounded > 0 ? Icons.arrow_upward : Icons.arrow_downward,
            size: 14,
            color: colors.onSurfaceVariant,
          ),
        const SizedBox(width: 4),
        Text(DisplayFormat.of(context).signed(value), style: style),
      ],
    );
  }
}

class _AxisLabel extends StatelessWidget {
  final String text;

  const _AxisLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontFamily: 'Exo 2',
      fontSize: 10,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

class _SparklinePainter extends CustomPainter {
  final List<double> values;
  final Color color;

  _SparklinePainter({required this.values, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;

    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    // A flat series would divide by zero; pin it to the middle instead.
    final range = (max - min).abs() < 0.001 ? 1.0 : max - min;

    final points = <Offset>[
      for (var i = 0; i < values.length; i++)
        Offset(
          size.width * (i / (values.length - 1)),
          size.height - ((values[i] - min) / range) * size.height,
        ),
    ];

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path, line);

    // Fade under the line so the direction reads at a glance.
    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        // Eased, not linear: a two-stop fade ends in a visible hard line at the bottom.
        colors: [
          for (final a in const [0.22, 0.16, 0.09, 0.03, 0.0])
            color.withValues(alpha: a),
        ],
        stops: const [0, 0.25, 0.5, 0.75, 1],
      ).createShader(Offset.zero & size);
    final area = Path.from(path)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(area, fill);
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.values != values || old.color != color;
}

class _AttendanceCard extends StatelessWidget {
  final List<AttendanceWeek> weeks;

  const _AttendanceCard({required this.weeks});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();

    if (weeks.isEmpty) {
      return EmptyStateView(
        icon: Icons.calendar_month_outlined,
        title: l10n.attendanceEmptyTitle,
        message: l10n.attendanceEmptyBody,
        inCard: true,
      );
    }

    // The endpoint returns newest-first; a calendar reads oldest-to-newest.
    final ordered = [...weeks]
      ..sort((a, b) => a.weekStart.compareTo(b.weekStart));

    final labelStyle = TextStyle(
      fontFamily: 'Exo 2',
      fontSize: 10,
      color: colors.onSurfaceVariant,
    );
    final labels = [
      for (final week in ordered)
        DisplayFormat.of(context).numericDayMonth(week.weekStart),
    ];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(title: l10n.attendanceByWeek),
          SizedBox(
            height: 110,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Twelve weeks share the card's width, so on a phone a column
                // is narrower than a label like "20/7". Letting each label
                // wrap on its own pushed only those bars up off the baseline;
                // instead, measure the widest label once and label every
                // `stride`-th week, counting back from the newest so the
                // current week is always named.
                final textScaler = MediaQuery.textScalerOf(context);
                double widthOf(String text) =>
                    (TextPainter(
                      text: TextSpan(text: text, style: labelStyle),
                      textDirection: Directionality.of(context),
                      textScaler: textScaler,
                      maxLines: 1,
                    )..layout()).width;
                final widest = labels.map(widthOf).reduce(math.max);
                final slot = constraints.maxWidth / ordered.length;
                final stride = ((widest + 8) / slot).ceil().clamp(
                  1,
                  ordered.length,
                );
                final labelHeight =
                    textScaler.scale(labelStyle.fontSize!) * 1.4;

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < ordered.length; i++)
                      Expanded(
                        child: Semantics(
                          label: l10n.attendanceWeekSemantics(
                            DateFormat(
                              'd MMM',
                              locale,
                            ).format(ordered[i].weekStart),
                            ordered[i].completedSessions,
                            ordered[i].plannedSessions,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: slot < 16 ? 1 : 2,
                                  ),
                                  child: _AttendanceBar(week: ordered[i]),
                                ),
                              ),
                              const SizedBox(height: 8),
                              // A shown label may be wider than its own
                              // column; the stride guarantees its neighbours
                              // are blank, so let it overflow into them,
                              // centred under its bar.
                              SizedBox(
                                height: labelHeight,
                                child:
                                    (ordered.length - 1 - i) % stride == 0
                                        ? OverflowBox(
                                          maxWidth: double.infinity,
                                          child: Text(
                                            labels[i],
                                            maxLines: 1,
                                            softWrap: false,
                                            style: labelStyle,
                                          ),
                                        )
                                        : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AttendanceBar extends StatelessWidget {
  final AttendanceWeek week;

  const _AttendanceBar({required this.week});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder:
          (context, constraints) => Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height:
                  week.plannedSessions == 0
                      ? 2
                      : (constraints.maxHeight * week.ratio).clamp(
                        2.0,
                        constraints.maxHeight,
                      ),
              decoration: BoxDecoration(
                color:
                    week.plannedSessions == 0
                        ? colors.onSurface.withValues(alpha: 0.12)
                        : ForgeColors.forgeOrange.withValues(
                          alpha: 0.35 + week.ratio * 0.65,
                        ),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
    );
  }
}

class _StrengthCard extends StatelessWidget {
  final List<StrengthProgression> progression;

  const _StrengthCard({required this.progression});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    if (progression.isEmpty) {
      return EmptyStateView(
        icon: Icons.fitness_center_outlined,
        title: l10n.strengthEmptyTitle,
        message: l10n.strengthEmptyBody,
        inCard: true,
      );
    }

    // Biggest movers first — that's what a trainer scans for.
    final ordered = [...progression]
      ..sort((a, b) => b.deltaFromPrevious.abs().compareTo(
            a.deltaFromPrevious.abs(),
          ));

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(title: l10n.strengthProgression),
          for (final item in ordered.take(6))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.exerciseName.isEmpty
                          ? l10n.exercise
                          : consoleExerciseName(
                              Localizations.localeOf(context).languageCode,
                              name: item.exerciseName,
                              nameDe: item.exerciseNameDe,
                            ),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  Text(
                    '${_trim(context, item.bestWeight)} kg',
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(width: 10),
                  _DeltaChip(delta: item.deltaFromPrevious),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Whole numbers without a decimal, the rest with one, in the locale's
  /// separator ("82,5 kg").
  static String _trim(BuildContext context, double value) =>
      DisplayFormat.of(context).decimal(
        value,
        digits: value == value.roundToDouble() ? 0 : 1,
      );
}

class _DeltaChip extends StatelessWidget {
  final double delta;

  const _DeltaChip({required this.delta});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final flat = delta.abs() < 0.001;
    final color = flat
        ? colors.onSurface.withValues(alpha: 0.45)
        : delta > 0
        ? ForgeColors.statusOk
        : ForgeColors.statusBad;

    return SizedBox(
      width: 62,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Icon(
            flat
                ? Icons.remove_rounded
                : delta > 0
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 2),
          Text(
            flat ? '—' : DisplayFormat.of(context).decimal(delta.abs()),
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MacrosCard extends StatelessWidget {
  final ClientNutritionSummary nutrition;

  const _MacrosCard({required this.nutrition});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: l10n.todaysMacros,
            trailing: Text(
              l10n.caloriesOfGoal(
                nutrition.totalCalories,
                nutrition.calorieGoal,
              ),
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ),
          MacroSummary(
            protein: nutrition.macros.protein,
            carbs: nutrition.macros.carbs,
            fat: nutrition.macros.fat,
            calorieGoal: nutrition.calorieGoal,
          ),
        ],
      ),
    );
  }
}
