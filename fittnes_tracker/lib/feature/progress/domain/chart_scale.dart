import 'dart:math' as math;

/// A value axis with round ticks: `min`, `min + step`, … `min + ticks * step`.
///
/// The progress charts put two series with unrelated units (reps and kg,
/// kg and kcal) on one plot. They used to rescale the second series onto the
/// first's axis, and then every default that reads a plotted y — fl_chart's
/// tooltip, the second axis's labels — printed the rescaled float
/// ("0.3333333333333333", "97.20664451827243", "99 kcal" on a weight tick).
/// With a [ChartScale] per axis and the *same* tick count on both, each
/// series is plotted in tick units ([toChart]), the two axes share their grid
/// lines, and every label is a round value read from its own scale. See
/// `docs/progress-charts.md`.
class ChartScale {
  const ChartScale._(this.min, this.step, this.ticks);

  final double min;
  final double step;
  final int ticks;

  double get max => tick(ticks);

  /// The value at grid line [i], with the float noise of `min + i * step`
  /// rounded away so `0.1 * 10` labels as "1", not "1.0000000000000002".
  double tick(int i) => ((min + i * step) * 1e6).round() / 1e6;

  /// [value] in tick units: 0 at [min], [ticks] at [max].
  double toChart(num value) => (value - min) / step;

  /// The smallest round scale covering [lo]..[hi] in exactly [ticks] steps.
  ///
  /// Steps are 1, 2, 2.5 or 5 × 10^k, never finer than 0.1 (what a
  /// one-decimal label can show) and never 0.25 (which it can't). An
  /// [integer] axis (reps, kcal) takes whole steps only (25 and 250 but not
  /// 2.5), and any whole step
  /// up to 10, so 0–12 reps reads 0/3/6/9/12 rather than 0–20. A flat series
  /// is centred in a band around its value instead of collapsing to a zero
  /// step. A scale over non-negative values never starts below 0.
  factory ChartScale.nice(
    double lo,
    double hi, {
    int ticks = 4,
    bool integer = false,
  }) {
    assert(ticks > 0 && lo <= hi);
    final floor = lo >= 0 ? 0.0 : double.negativeInfinity;
    if (hi - lo < 1e-9) {
      final band = math.max(lo.abs() * 0.2, ticks.toDouble());
      lo = math.max(floor, lo - band / 2);
      hi = hi + band / 2;
    }

    ChartScale? fits(double step) {
      final min = math.max(floor, (lo / step + 1e-9).floorToDouble() * step);
      return min + ticks * step >= hi - 1e-9
          ? ChartScale._(min, step, ticks)
          : null;
    }

    final raw = (hi - lo) / ticks;
    if (integer && raw <= 10) {
      for (var step = math.max(1, raw.ceil()); ; step++) {
        final scale = fits(step.toDouble());
        if (scale != null) return scale;
      }
    }

    var exponent = (math.log(math.max(raw, 0.1)) / math.ln10).floor();
    while (true) {
      final magnitude = math.pow(10, exponent).toDouble();
      for (final m in const [1.0, 2.0, 2.5, 5.0]) {
        final step = m * magnitude;
        if (step < raw || step < 0.1) continue;
        if (m == 2.5 && magnitude < (integer ? 10 : 1)) continue;
        final scale = fits(step);
        if (scale != null) return scale;
      }
      exponent++;
    }
  }
}
