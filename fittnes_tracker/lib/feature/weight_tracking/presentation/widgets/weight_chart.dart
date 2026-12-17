import 'dart:math';
import 'package:ForgeForm/core/app_database.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/progress/domain/chart_scale.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

class WeightChart extends StatelessWidget {
  final List<WeightRecordData> weightRecords;

  const WeightChart({Key? key, required this.weightRecords}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final fmt = DisplayFormat.of(context);
    final theme = Theme.of(context);

    // Need at least 2 points to draw a chart
    if (weightRecords.length < 2) {
      return Center(
        child: Text(
          AppLocalizations.of(context)!.weightChartNotEnoughData,
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    // Sort records by date (oldest to newest)
    final sortedRecords = List<WeightRecordData>.from(weightRecords)
      ..sort((a, b) => a.date.compareTo(b.date));

    final labelStyle = theme.textTheme.bodySmall;
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    Size measure(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        textScaler: textScaler,
        textDirection: textDirection,
        maxLines: 1,
      )..layout();
      final size = painter.size;
      painter.dispose();
      return size;
    }

    // The axes are sized from the labels as the user's text size draws them:
    // fixed reserved sizes and a fixed five ticks wrapped "68,1" digit by
    // digit and stacked the labels on each other at 200 % text.
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final labelHeight = measure('0').height;
        final bottomReserved = labelHeight + gap;
        // Each value label gets twice its own height, so neighbours never touch.
        final ticks = ((constraints.maxHeight - bottomReserved) /
                (labelHeight * 2))
            .floor()
            .clamp(1, 4);
        final scale = ChartScale.nice(
          sortedRecords.map((r) => r.weight).reduce(min),
          sortedRecords.map((r) => r.weight).reduce(max),
          ticks: ticks,
        );
        final leftReserved =
            List.generate(
              ticks + 1,
              (i) => measure(fmt.compact(scale.tick(i))).width,
            ).reduce(max) +
            gap;
        // Label every n-th date, as many as fit side by side.
        final dateWidth =
            sortedRecords
                .map((r) => measure(fmt.dayMonth(r.date)).width)
                .reduce(max) +
            gap;
        // An empty right axis as wide as half a date, so the last date,
        // centred on the last dot, stays inside the card.
        final rightReserved = dateWidth / 2;
        final slot =
            (constraints.maxWidth - leftReserved - rightReserved) /
            sortedRecords.length;
        final every = max(1, (dateWidth / slot).ceil());

        return LineChart(
          LineChartData(
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: 1,
              getDrawingHorizontalLine: (value) {
                return FlLine(
                  color: theme.dividerColor.withValues(alpha: 0.3),
                  strokeWidth: 1,
                );
              },
            ),
            titlesData: FlTitlesData(
              show: true,
              rightTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: rightReserved,
                  getTitlesWidget: (_, _) => const SizedBox.shrink(),
                ),
              ),
              topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: bottomReserved,
                  interval: 1,
                  getTitlesWidget: (value, meta) {
                    final i = value.round();
                    if ((value - i).abs() > 1e-6 ||
                        i < 0 ||
                        i >= sortedRecords.length ||
                        i % every != 0) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      meta: meta,
                      space: gap,
                      child: Text(
                        fmt.dayMonth(sortedRecords[i].date),
                        style: labelStyle,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    );
                  },
                ),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: leftReserved,
                  // The line is plotted in tick units (0 … ticks), so each
                  // grid line is a whole number and its label a round weight.
                  interval: 1,
                  getTitlesWidget: (value, meta) {
                    final i = value.round();
                    if ((value - i).abs() > 1e-6) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      meta: meta,
                      space: gap,
                      fitInside: SideTitleFitInsideData.fromTitleMeta(
                        meta,
                        distanceFromEdge: 0,
                      ),
                      child: Text(
                        fmt.compact(scale.tick(i)),
                        style: labelStyle,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    );
                  },
                ),
              ),
            ),
            borderData: FlBorderData(
              show: true,
              border: Border(
                bottom: BorderSide(color: theme.dividerColor, width: 1),
                left: BorderSide(color: theme.dividerColor, width: 1),
                right: BorderSide(color: Colors.transparent),
                top: BorderSide(color: Colors.transparent),
              ),
            ),
            // Half a slot either side, so the first and last dots sit clear
            // of the axes.
            minX: -0.5,
            maxX: sortedRecords.length - 0.5,
            minY: 0,
            maxY: ticks.toDouble(),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                fitInsideHorizontally: true,
                fitInsideVertically: true,
                getTooltipItems: (touchedSpots) {
                  return touchedSpots.map((touchedSpot) {
                    final record = sortedRecords[touchedSpot.x.toInt()];
                    return LineTooltipItem(
                      '${fmt.kg(record.weight)}\n${fmt.dayMonthYear(record.date)}',
                      TextStyle(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                    );
                  }).toList();
                },
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: List.generate(sortedRecords.length, (index) {
                  return FlSpot(
                    index.toDouble(),
                    scale.toChart(sortedRecords[index].weight),
                  );
                }),
                isCurved: true,
                preventCurveOverShooting: true,
                color: theme.colorScheme.primary,
                barWidth: 3,
                isStrokeCapRound: true,
                dotData: FlDotData(
                  show: true,
                  getDotPainter: (spot, percent, barData, index) {
                    return FlDotCirclePainter(
                      radius: 4,
                      color: theme.colorScheme.primary,
                      strokeWidth: 2,
                      strokeColor: theme.colorScheme.surface,
                    );
                  },
                ),
                belowBarData: BarAreaData(
                  show: true,
                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
