# Design system & UI rules — spec

Prefix `UI` · Status: as-built 2026-11-22 · Code: `lib/core/design_tokens.dart`, `lib/core/providers/theme_provider.dart`, `lib/core/forge_motion.dart`, `lib/core/widgets/`, `lib/core/utils/display_format.dart`, `lib/l10n/`; reference `design/trainer_console/design_handoff_trainer_console/README.md`, `DESIGN.md`

## 1. Purpose
Make every screen in both surfaces look, read and behave like one product: tokens, shared
widgets, the four data states, accessibility, number and date formatting, and translation.

## 2. Scope
In: tokens, theme, app/nav bars, shared widgets, screen states, motion, a11y, layout
breakpoints, formatting, l10n, copy.
Out: individual screen layouts (feature specs). The handoff mockup is a reference, never code.

## 3. Domain model
- Tokens: Forge Orange `#FF6B3E`; `ForgeColors.forgeOrangeFill` behind white; charcoal `#333`
  app bar; light bg `#F5F5F5`/white cards; dark bg `#121212`, surface `#1E1E1E`, cards
  `#2C2C2C`; macros protein `#E53935`, carbs `#1E88E5`, fat `#43A047`; status ok/warn/bad =
  green/amber/red.
- Radii 8 (buttons, inputs, tiles) · 12 (cards) · 16 (hero) · pill.
- Type: Montserrat (headings, numbers), Exo 2 (UI, body). Icons: Material Symbols Rounded.
- Spacing scale 4/8/12/16/24/32/48. Breakpoints: mobile <600, tablet 600–1024, desktop >1024.
- Shared widgets: `ForgeAppBar`, `ForgeNavBar`, `ClientAvatar`, `StatusBadge`, `StatTile`,
  `ProgressBar`, `MacroSummary`, `NutrientBarRow`, `TrackedNutrientsCard`,
  `PersonalBestCard`, `UnreadBadge`, `LegalLinksRow`, `ConsentCheckbox`, `ContentPane`,
  `FormPane`, `LazyIndexedStack`, `TrainerTargetsNote`.

## 4. Requirements

**Tokens and chrome**
- UI-R1 Colours, radii, spacing and fonts SHALL come from the tokens; no one-off values.
- UI-R2 White text or icons SHALL sit on `forgeOrangeFill` (or a status `…OnLight` tone),
  never raw Forge Orange, in either theme.
- UI-R3 The dark scheme's `onPrimary`/`onSecondary` SHALL be black and `inversePrimary`
  `forgeOrangeOnLight`; pairs Material draws itself are fixed in the scheme.
- UI-R4 App and bottom bars SHALL come from `ForgeAppBar`/`ForgeNavBar` and set no colour
  or size of their own; the theme SHALL stop Material 3's scrolled-under tint.
- UI-R5 A `SafeArea` SHALL NOT wrap a `Scaffold`; the Scaffold owns the insets of its bars.
- UI-R6 Secondary text SHALL be `colorScheme.onSurfaceVariant`, never dimmed `onSurface`.

**Shared patterns**
- UI-R7 A repeated pattern SHALL have one widget; widget names SHALL mirror the handoff's
  component names.
- UI-R8 Status SHALL use `StatusBadge` with a tone enum and a label or icon (never colour
  alone); surfaces toned like a badge take `StatusBadge.tintOf`/`foregroundOf`.
- UI-R9 `ClientAvatar` SHALL be the only widget that draws a person (`AVATAR-R6`).

**States**
- UI-R10 Every data-bound screen SHALL design loading (skeleton matching the layout for
  >300 ms), empty (icon, message, action), error (inline, retry, no raw exception) and
  populated states.
- UI-R11 A `finally` that restores a loading flag SHALL NOT turn a failed load into an empty
  state.

**Interaction**
- UI-R12 Press feedback: ~8–10% darken or scale 0.97; transitions 150–250 ms ease-out,
  ≤300 ms; reduced motion falls back to instant or cross-fade.
- UI-R13 Hover and keyboard shortcuts SHALL be desktop/web only and never the only way to
  reach a function.
- UI-R14 An async action SHALL be guarded before its first `await`, not by disabling its
  button.
- UI-R15 A pinned action bar SHALL be the body's last child (a `bottomNavigationBar` sits
  under the keyboard).
- UI-R16 Destructive actions SHALL need a confirmation step.

**Accessibility**
- UI-R17 Tap targets SHALL be ≥44×44 on mobile (≥32 in dense desktop tables); a single
  button SHALL NOT set compact density under 44 px; a dense `ListTile` holding 44 px buttons
  sets standard density itself.
- UI-R18 Text contrast SHALL meet WCAG AA (4.5:1 body, 3:1 large text and icons) in both
  themes.
- UI-R19 Every interactive element SHALL have a semantic label; focus SHALL be visible and in
  visual order.

**Formatting and language**
- UI-R20 Numbers, weights, macro lines and dates SHALL go through `DisplayFormat`, never
  `toStringAsFixed`, `'${n}g'` or a `DateFormat` pattern at the call site; English dates stay
  day-first. An editable field SHALL use `DisplayFormat.field`, which never rounds.
- UI-R21 Every visible string SHALL come from l10n in English and German; a translation SHALL
  never be cut apart with `replaceFirst`; a count with its noun SHALL be one plural message.
- UI-R22 A new or reworded label SHALL be checked at 360 px in both languages; labels SHALL be
  made to fit by wording or padding, never a smaller font; only a label holding data of
  unknown length SHALL ellipsise, with German putting the verb first.
- UI-R23 An error under a narrow field SHALL go under the whole row.
- UI-R24 Amount inputs SHALL accept a decimal comma.
- UI-R25 Copy SHALL be short, direct and trainer-facing; example data SHALL look real.

## 5. Invariants
- UI-I1 Raw orange under white was 2.8:1 in the dark theme
  (`docs/trainee-screens-audit-2026-10.md`).
- UI-I2 A wrapped label is a valid layout nothing reports (`docs/text-wrap-check.md`).
- UI-I3 Pixels, colours, tap targets and wrapping are checked by looking, not asserting
  (`docs/testing-guidelines.md`).

## 6. Interfaces
`ForgeColors`, `ThemeProvider`, `ForgeMotion`, `DisplayFormat`, `AppLocalizations`
(`intl_en.arb`, `intl_de.arb`), widgets in `lib/core/widgets/`.

## 7. Non-functional
- Flutter web paints into a canvas: the semantics tree is the only thing a screen reader or a
  browser test can see.

## 8. Acceptance criteria
- Checked by review and by hand at 360 px in DE and EN, light and dark, per UI-I3.

## 9. Open questions
None. (§4.6 of the architecture review — shared widgets living in the console — is done:
`StatTile`, `StatusBadge`, `MacroSummary` and `PaneReads` now live in `lib/core/`.)

## 10. Sources
CLAUDE.md "Design tokens" and "UI/UX Conventions", `DESIGN.md`, the handoff README,
`docs/app-chrome-and-insets.md`, `docs/food-details-ui.md`, `docs/text-wrap-check.md`,
`docs/trainee-screens-audit-2026-10.md`, `docs/test-phone-findings-2026-10.md`,
`docs/frontend-design-review.md`.
