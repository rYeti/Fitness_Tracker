import 'package:ForgeForm/feature/progress/domain/chart_scale.dart';
import 'package:flutter_test/flutter_test.dart';

List<double> ticksOf(ChartScale s) => [for (var i = 0; i <= s.ticks; i++) s.tick(i)];

void main() {
  test('reps 0–12 take whole steps that fit, not a 0–20 axis', () {
    final s = ChartScale.nice(0, 12, integer: true);
    expect(ticksOf(s), [0, 3, 6, 9, 12]);
  });

  test('a body weight of 96.2–99.2 kg reads in whole kilograms', () {
    expect(ticksOf(ChartScale.nice(96.2, 99.2)), [96, 97, 98, 99, 100]);
  });

  test('kcal 1 800–3 440 lands on round hundreds', () {
    expect(ticksOf(ChartScale.nice(1800, 3440, integer: true)),
        [1500, 2000, 2500, 3000, 3500]);
  });

  test('a load of 10–100 kg starts at zero in steps of 25', () {
    expect(ticksOf(ChartScale.nice(10, 100)), [0, 25, 50, 75, 100]);
  });

  test('a flat series is centred, never a zero step', () {
    final reps = ChartScale.nice(8, 8, integer: true);
    expect(ticksOf(reps), [6, 7, 8, 9, 10]);
    expect(reps.toChart(8), 2);
  });

  test('a bodyweight exercise (every load 0 kg) still has an axis from 0', () {
    final s = ChartScale.nice(0, 0);
    expect(s.min, 0);
    expect(s.step, greaterThan(0));
  });

  test('a tiny span never steps finer than one decimal, without float noise', () {
    final s = ChartScale.nice(96.2, 96.25);
    expect(s.step, closeTo(0.1, 1e-9));
    expect(ticksOf(s), [96.2, 96.3, 96.4, 96.5, 96.6]);
  });

  test('every value plots inside 0..ticks', () {
    for (final (lo, hi, integer) in [
      (0.0, 12.0, true),
      (96.2, 99.2, false),
      (1800.0, 3440.0, true),
      (12.5, 100.0, false),
      (0.0, 57.5, false),
      (3.0, 11.0, true),
    ]) {
      final s = ChartScale.nice(lo, hi, integer: integer);
      expect(s.toChart(lo), inInclusiveRange(0, s.ticks), reason: '$lo..$hi');
      expect(s.toChart(hi), inInclusiveRange(0, s.ticks + 1e-9), reason: '$lo..$hi');
    }
  });
}
