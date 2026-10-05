import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/providers/theme_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/status_badge.dart';

/// Contrast is a property of a **pair**, and nothing in this codebase used to
/// hold both halves at once: the theme declares a background, a widget
/// declares a foreground, and Flutter composites them at paint time. A type
/// system has nothing to say about it and a green widget test proves only that
/// something rendered — which is exactly how a 2.83:1 primary button shipped
/// on every light-theme screen.
///
/// This file is the one place a pair can be named. Modelled on
/// seat_meter_theme_test.dart, which exists for the same reason: the last
/// defect of this kind "was invisible to tests that used the default theme,
/// and only showed up in a browser".
void main() {
  late ThemeProvider themeProvider;

  setUp(() {
    themeProvider = ThemeProvider(AppDatabase.test(NativeDatabase.memory()));
  });

  group('WCAG AA — brand pairs', () {
    test('white on the light-theme primary clears AA body text', () {
      final scheme = themeProvider.lightTheme.colorScheme;
      expectContrast(
        scheme.onPrimary,
        scheme.primary,
        atLeast: 4.5,
        because: 'every filled button and FAB in the light theme is this pair',
      );
    });

    test('every filled button and FAB carries its label, both themes', () {
      // The light-theme test above checks the scheme's onPrimary/primary
      // *pair*, and the dark theme's pair was never checked at all — but a
      // pair is not what gets drawn. The button draws whatever its own
      // style resolves to, so this reads the colours back from the styles.
      // The dark theme's buttons were white on the raw brand orange (2.83:1)
      // because nothing ever looked here; see ForgeColors.forgeOrangeFill.
      for (final (name, theme) in [
        ('light', themeProvider.lightTheme),
        ('dark', themeProvider.darkTheme),
      ]) {
        final button = theme.filledButtonTheme.style!;
        expectContrast(
          button.foregroundColor!.resolve(const {})!,
          button.backgroundColor!.resolve(const {})!,
          atLeast: 4.5,
          because: '$name FilledButton',
        );
        final fab = theme.floatingActionButtonTheme;
        expectContrast(
          fab.foregroundColor!,
          fab.backgroundColor!,
          atLeast: 4.5,
          because: '$name FAB',
        );
      }
    });

    test('white on forgeOrangeFill clears AA body text', () {
      // Sent chat bubbles, the unread badge and the send button fill with
      // this outside any button theme, in both themes.
      expectContrast(
        const Color(0xFFFFFFFF),
        ForgeColors.forgeOrangeFill,
        atLeast: 4.5,
      );
    });

    test('the raw brand orange still passes on dark surfaces', () {
      // The point of forgeOrangeOnLight is that dark keeps the real brand
      // colour. If this ever fails, the dark theme was darkened needlessly.
      expectContrast(
        ForgeColors.forgeOrange,
        ForgeColors.cardDark,
        atLeast: 4.5,
        because: 'dark surfaces keep the pure brand orange deliberately',
      );
    });

    test('forgeOrangeOnLight carries text on both light surfaces', () {
      for (final bg in [ForgeColors.surfaceLight, ForgeColors.backgroundLight]) {
        expectContrast(ForgeColors.forgeOrangeOnLight, bg, atLeast: 4.5);
      }
    });
  });

  group('WCAG AA — status tones as foreground', () {
    // The raw tones are fills. As text on a light surface they measure 3.30,
    // 2.04 and 4.23 — amber failing even the 3:1 icon bar — which is why the
    // OnLight variants exist. 68 raw Colors.red/green/orange references
    // across the trainee app used to sit at exactly those ratios.
    const onLight = {
      'ok': ForgeColors.statusOkOnLight,
      'warn': ForgeColors.statusWarnOnLight,
      'bad': ForgeColors.statusBadOnLight,
      'info': ForgeColors.statusInfoOnLight,
    };

    test('every OnLight tone reads on both light surfaces', () {
      onLight.forEach((name, colour) {
        for (final bg in [
          ForgeColors.surfaceLight,
          ForgeColors.backgroundLight,
        ]) {
          expectContrast(colour, bg, atLeast: 4.5, because: name);
        }
      });
    });

    test('the raw tones still read on dark surfaces', () {
      // Dark keeps the raw tones deliberately; if this fails, they were
      // darkened somewhere they did not need to be.
      for (final tone in [
        ForgeColors.statusOk,
        ForgeColors.statusWarn,
        ForgeColors.statusBad,
        ForgeColors.statusInfo,
      ]) {
        expectContrast(tone, ForgeColors.cardDark, atLeast: 3.0);
      }
    });

    test('a snackbar fill carries white text', () {
      // Snackbars are filled with the darkened tone in both themes because
      // their label is always white — the raw green measured 3.30 there.
      for (final fill in [
        ForgeColors.statusOkOnLight,
        ForgeColors.statusBadOnLight,
      ]) {
        expectContrast(const Color(0xFFFFFFFF), fill, atLeast: 4.5);
      }
    });
  });

  group('WCAG AA — body text', () {
    test('onSurface reads on surface, both themes', () {
      for (final theme in [themeProvider.lightTheme, themeProvider.darkTheme]) {
        final s = theme.colorScheme;
        expectContrast(s.onSurface, s.surface, atLeast: 4.5);
      }
    });
  });

  group('WCAG 1.4.11 — non-text UI components', () {
    test('input borders are visible against their own fill', () {
      // A border is the only thing marking where a field is, so it needs 3:1.
      //
      // Both light fills are asserted deliberately. Fields are filled two
      // ways — the theme uses surfaceLight, onboardingFieldDecoration uses a
      // tinted grey — and a border sized against white alone still measured
      // 2.48 on the tinted one, so checking a single fill would have passed
      // a border that is invisible on four screens.
      expectContrast(
        ForgeColors.borderLight,
        ForgeColors.surfaceLight,
        atLeast: 3.0,
      );
      expectContrast(
        ForgeColors.borderLight,
        ForgeColors.inputFillLight,
        atLeast: 3.0,
        because: 'onboardingFieldDecoration fills with this, not surfaceLight',
      );
      expectContrast(
        ForgeColors.borderDark,
        ForgeColors.cardDark,
        atLeast: 3.0,
      );
    });

    test('a light card separates from the page behind it', () {
      // White cards on a white page measured 1.00 and were held apart only by
      // a 2dp drop shadow — which is why the elevation work cannot simply
      // delete that shadow without this pair being fixed first.
      expectContrast(
        ForgeColors.surfaceLight,
        ForgeColors.backgroundLight,
        atLeast: 1.05,
        because: 'a card must be distinguishable from the page without relying '
            'on elevation alone',
      );
    });

    test('surfaceContainerLowest is not a page colour in a light scheme', () {
      // Seven console screens set it as their Scaffold background. It is
      // #FFFFFF in a light M3 scheme — the same white the cards are — so the
      // page-background fix reached the trainee app and stopped at the console
      // door, and cards there stayed separated by nothing but a shadow. This
      // is the third fix on this branch that a theme-level change did not
      // reach, and the pattern is always the same: the token is right, and
      // something downstream never asks for it.
      final light = themeProvider.lightTheme.colorScheme;
      expect(
        _contrastRatio(light.surfaceContainerLowest, light.surface),
        lessThan(1.05),
        reason: 'if these ever differ enough to separate, this test can go — '
            'until then, a screen setting it as its page colour is a bug',
      );
    });

    test('the themes actually apply the page background they declare', () {
      // Asserting the token pair is not enough, and this is the exact hole
      // that let the first attempt at this fix ship as a no-op: the page
      // colour was set on ColorScheme.background, which Material 3 deprecated
      // and Scaffold no longer reads, so every page stayed #FFFFFF while the
      // pair-level assertion above passed. Only sampling the rendered pixels
      // caught it. This test closes that gap.
      expect(
        themeProvider.lightTheme.scaffoldBackgroundColor,
        ForgeColors.backgroundLight,
        reason: 'Scaffold reads scaffoldBackgroundColor, not '
            'colorScheme.background',
      );
      expect(
        themeProvider.darkTheme.scaffoldBackgroundColor,
        ForgeColors.backgroundDark,
      );
      // And the card must differ from what is behind it, as rendered.
      expectContrast(
        themeProvider.lightTheme.cardTheme.color!,
        themeProvider.lightTheme.scaffoldBackgroundColor,
        atLeast: 1.05,
      );
    });
  });

  group('StatusBadge foregrounds', () {
    // Measures the colours the badge paints, through the helpers it paints
    // them with — the same ones RefreshFailedNotice takes its tone from.
    for (final isDark in [false, true]) {
      final label = isDark ? 'dark' : 'light';
      final brightness = isDark ? Brightness.dark : Brightness.light;
      test('every tone reads on its own tint ($label)', () {
        for (final tone in StatusTone.values) {
          final background = Color.alphaBlend(
            StatusBadge.tintOf(tone, brightness),
            isDark ? ForgeColors.cardDark : ForgeColors.surfaceLight,
          );
          expectContrast(
            StatusBadge.foregroundOf(tone, brightness),
            background,
            // The badge label is 11px, so it is body text, not large text.
            atLeast: 4.5,
            because: '$tone at $label',
          );
        }
      });
    }
  });

  group('the refresh-failed notice', () {
    // The notice sits on the page; a card behind it is measured too, so it
    // can move into one. Its words are onSurface, not amber: amber on its
    // own tint over the light page is 4.35:1, short of 4.5 at 12px. The icon
    // keeps the tone, against 3:1.
    for (final brightness in Brightness.values) {
      final isDark = brightness == Brightness.dark;
      final behind = isDark
          ? [ForgeColors.backgroundDark, ForgeColors.cardDark]
          : [ForgeColors.backgroundLight, ForgeColors.surfaceLight];

      test('reads on its tint (${brightness.name})', () {
        final scheme = isDark
            ? themeProvider.darkTheme.colorScheme
            : themeProvider.lightTheme.colorScheme;
        for (final page in behind) {
          final fill = Color.alphaBlend(
            StatusBadge.tintOf(StatusTone.warn, brightness),
            page,
          );
          expectContrast(
            scheme.onSurface,
            fill,
            atLeast: 4.5,
            because: '"Couldn\'t refresh" and Retry are 12px text',
          );
          expectContrast(
            StatusBadge.foregroundOf(StatusTone.warn, brightness),
            fill,
            atLeast: 3.0,
            because: 'the warning icon',
          );
        }
      });
    }
  });
}

/// Fails with the measured ratio in the message — a bare `expect(true)` here
/// would tell you a pair is wrong but not by how much, and the gap is what
/// decides how far a colour has to move.
void expectContrast(
  Color foreground,
  Color background, {
  required double atLeast,
  String? because,
}) {
  final ratio = _contrastRatio(foreground, background);
  expect(
    ratio,
    greaterThanOrEqualTo(atLeast),
    reason:
        '${_hex(foreground)} on ${_hex(background)} is '
        '${ratio.toStringAsFixed(2)}:1, needs ${atLeast.toStringAsFixed(1)}:1'
        '${because == null ? '' : ' — $because'}',
  );
}

double _contrastRatio(Color a, Color b) {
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
