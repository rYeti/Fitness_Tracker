import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Shared by contrast_test.dart and the screen tests that measure what a
// widget actually draws, so a ratio is computed one way everywhere.

/// Fails with the measured ratio in the message — a bare `expect(true)` here
/// would tell you a pair is wrong but not by how much, and the gap is what
/// decides how far a colour has to move.
void expectContrast(
  Color foreground,
  Color background, {
  required double atLeast,
  String? because,
}) {
  final ratio = contrastRatio(foreground, background);
  expect(
    ratio,
    greaterThanOrEqualTo(atLeast),
    reason:
        '${_hex(foreground)} on ${_hex(background)} is '
        '${ratio.toStringAsFixed(2)}:1, needs ${atLeast.toStringAsFixed(1)}:1'
        '${because == null ? '' : ' — $because'}',
  );
}

double contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// WCAG 2.x relative luminance.
double _relativeLuminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

String _hex(Color c) {
  String p(double v) =>
      (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${p(c.r)}${p(c.g)}${p(c.b)}'.toUpperCase();
}
