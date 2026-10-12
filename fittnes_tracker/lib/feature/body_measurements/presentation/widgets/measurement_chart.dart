import 'dart:math';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/core/measurements/body_measurement_limits.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/measurements/measure_label.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

/// One measure over time. Only the entries that recorded it are drawn: a day
/// with just a waist adds no point to the hips line, and is never a zero.
class MeasurementChart extends StatelessWidget {
  const MeasurementChart({
    super.key,
    required this.records,
    required this.measure,
  });

  final List<BodyMeasurementRecordData> records;
  final BodyMeasure measure;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fmt = DisplayFormat.of(context);
    final theme = Theme.of(context);

    final points = [
      for (final r in records)
        if (measure.of(r) != null) (date: r.date, value: measure.of(r)!),
    ]..sort((a, b) => a.date.compareTo(b.date));

    if (points.length < 2) {
      return Center(
        child: Text(
          l10n.measurementChartNotEnoughData,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    var low = points.map((p) => p.value).reduce(min);
    var high = points.map((p) => p.value).reduce(max);
    final padding = max(1.0, high - low) * 0.1;
    low = (low - padding).clamp(0, double.infinity);
    high = high + padding;

    String show(num v) => measure.percent ? fmt.percentValue(v) : fmt.cm(v);

    return Semantics(
      label: l10n.measurementsChartSemantics(
        measureLabel(l10n, measure),
        show(points.first.value),
        show(points.last.value),
      ),
      child: ExcludeSemantics(
        child: LineChart(
          LineChartData(
            gridData: FlGridData(
              drawVerticalLine: false,
              getDrawingHorizontalLine:
                  (_) => FlLine(
                    color: theme.dividerColor.withValues(alpha: 0.3),
                    strokeWidth: 1,
                  ),
            ),
            titlesData: FlTitlesData(
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 30,
                  interval: 1,
                  getTitlesWidget: (value, meta) {
                    final i = value.toInt();
                    if (value != i || i < 0 || i >= points.length) {
                      return const SizedBox();
                    }
                    final every = max(1, (points.length / 4).ceil());
                    if (i % every != 0 && i != points.length - 1) {
                      return const SizedBox();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        fmt.dayMonth(points[i].date),
                        style: theme.textTheme.bodySmall,
                      ),
                    );
                  },
                ),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 44,
                  interval: max(0.1, (high - low) / 4),
                  getTitlesWidget:
                      (value, meta) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          fmt.decimal(value),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                ),
              ),
            ),
            borderData: FlBorderData(
              show: true,
              border: Border(
                bottom: BorderSide(color: theme.dividerColor),
                left: BorderSide(color: theme.dividerColor),
              ),
            ),
            minX: 0,
            maxX: points.length - 1.0,
            minY: low,
            maxY: high,
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipItems:
                    (spots) => [
                      for (final s in spots)
                        LineTooltipItem(
                          '${show(points[s.x.toInt()].value)}\n'
                          '${fmt.dayMonthYear(points[s.x.toInt()].date)}',
                          TextStyle(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: [
                  for (var i = 0; i < points.length; i++)
                    FlSpot(i.toDouble(), points[i].value),
                ],
                isCurved: false,
                color: theme.colorScheme.primary,
                barWidth: 3,
                isStrokeCapRound: true,
                dotData: FlDotData(
                  getDotPainter:
                      (spot, percent, bar, index) => FlDotCirclePainter(
                        radius: 4,
                        color: theme.colorScheme.primary,
                        strokeWidth: 2,
                        strokeColor: theme.colorScheme.surface,
                      ),
                ),
                belowBarData: BarAreaData(
                  show: true,
                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
