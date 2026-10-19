---
name: ForgeForm website
description: The public trainer landing page in website/ (English, generated German twin), dressed in the ForgeForm app's own material.
colors:
  forge-orange: "#ff6b3e"
  forge-orange-fill: "#b24b2b"
  forge-orange-fill-hover: "#9c4125"
  charcoal: "#333333"
  nav-link: "#e6e6e6"
  ground: "#f5f5f5"
  surface: "#ffffff"
  ink: "#1c1c1c"
  muted: "#666666"
  line: "#d6d6d6"
  accent-tint: "#fbe9e3"
  ok: "#327835"
  close-text: "#fff2ec"
  ground-dark: "#121212"
  surface-dark: "#1e1e1e"
  sunk-dark: "#2c2c2c"
  ink-dark: "#f2f2f2"
  muted-dark: "#b0b0b0"
  line-dark: "#3d3d3d"
  accent-tint-dark: "#3a2620"
  ok-dark: "#5cb860"
typography:
  display:
    fontFamily: "Montserrat, system-ui, sans-serif"
    fontSize: "clamp(2rem, 1.4rem + 2vw, 2.625rem)"
    fontWeight: 700
    lineHeight: 1.12
    letterSpacing: "-0.02em"
  headline:
    fontFamily: "Montserrat, system-ui, sans-serif"
    fontSize: "clamp(1.75rem, 1.25rem + 2vw, 2.625rem)"
    fontWeight: 700
    lineHeight: 1.12
    letterSpacing: "-0.02em"
  title:
    fontFamily: "Montserrat, system-ui, sans-serif"
    fontSize: "1.5rem"
    fontWeight: 700
    lineHeight: 1.12
    letterSpacing: "-0.02em"
  title-sm:
    fontFamily: "Montserrat, system-ui, sans-serif"
    fontSize: "1.125rem"
    fontWeight: 700
    lineHeight: 1.12
    letterSpacing: "-0.02em"
  number:
    fontFamily: "Montserrat, system-ui, sans-serif"
    fontSize: "2.25rem"
    fontWeight: 700
    letterSpacing: "-0.02em"
    fontFeature: "tnum"
  body:
    fontFamily: "Exo 2, system-ui, sans-serif"
    fontSize: "1.0625rem"
    fontWeight: 400
    lineHeight: 1.6
  lede:
    fontFamily: "Exo 2, system-ui, sans-serif"
    fontSize: "1.1875rem"
    fontWeight: 400
    lineHeight: 1.6
  label:
    fontFamily: "Exo 2, system-ui, sans-serif"
    fontSize: "1rem"
    fontWeight: 600
    lineHeight: 1
  caption:
    fontFamily: "Exo 2, system-ui, sans-serif"
    fontSize: "0.875rem"
    fontWeight: 400
    lineHeight: 1.6
rounded:
  sm: "8px"
  md: "12px"
  lg: "16px"
  pill: "999px"
spacing:
  xs: "4px"
  sm: "8px"
  sm-md: "12px"
  md: "16px"
  lg: "24px"
  xl: "32px"
  xl-2: "40px"
  xxl: "48px"
  section: "64px"
  section-wide: "96px"
components:
  button-primary:
    backgroundColor: "{colors.forge-orange-fill}"
    textColor: "{colors.surface}"
    typography: "{typography.label}"
    rounded: "{rounded.sm}"
    padding: "0 24px"
    height: "48px"
  button-primary-hover:
    backgroundColor: "{colors.forge-orange-fill-hover}"
  button-nav:
    backgroundColor: "{colors.forge-orange-fill}"
    textColor: "{colors.surface}"
    rounded: "{rounded.sm}"
    padding: "0 16px"
    height: "40px"
  button-on-fill:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.forge-orange-fill}"
    typography: "{typography.label}"
    rounded: "{rounded.sm}"
    padding: "0 24px"
    height: "48px"
  text-link:
    textColor: "{colors.forge-orange-fill}"
    typography: "{typography.label}"
    height: "44px"
  nav-bar:
    backgroundColor: "{colors.charcoal}"
    textColor: "{colors.nav-link}"
    height: "64px"
  shot:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.md}"
  plan-card:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.md}"
    padding: "24px"
  invite-code:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.sm}"
    padding: "12px 16px"
  close-band:
    backgroundColor: "{colors.forge-orange-fill}"
    textColor: "{colors.surface}"
    padding: "72px 0"
---

# Design System: ForgeForm website

Scope: the static marketing site in `website/` (`index.html`, the generated `de/index.html`, `impressum.html`, `privacy.html`), styled by `website/assets/site.css`. The Flutter app's own tokens live in `fittnes_tracker/lib/core/design_tokens.dart`, `fittnes_tracker/lib/core/providers/theme_provider.dart` and the design-token list in `CLAUDE.md`. The site inherits the brand from the app and never redefines it: where the two disagree, the app wins and the site is corrected.

## Overview

**Creative North Star: "The App, Shown Plainly"**

The page wears the ForgeForm app's own material rather than a marketing skin: a charcoal app bar in both themes, a light grey ground with white 12px cards (near-black grounds and charcoal-grey cards in dark), Forge Orange as the single accent, Montserrat for headings and every number, Exo 2 for everything read. The proof is the product itself: real 2x screenshots of the Trainer Console and the trainee app, one frame for all of them, swapped for the reader's colour scheme so the product matches the page.

Density is calm and editorial. Sections breathe (64px, 96px on desktop), copy runs in measured columns (34ch to 66ch), and solid orange is kept for the primary button, the step numbers and the closing band. The one motion is attention, not decoration: a ring that points at the check-in's figures in reading order.

**Key Characteristics:**
- Light and dark follow `prefers-color-scheme`; the screenshots switch with it.
- One accent, two tones: `#B24B2B` for anything under white text or on a light ground, `#FF6B3E` on dark grounds.
- Real screenshots in one frame component; no device mockups, no illustrations.
- Self-hosted everything; the page contacts no host but its own.

## Colors

One warm accent on app neutrals; status and macro colours stay inside the product screenshots.

### Primary
- **Forge Orange** (`forge-orange`): the brand colour. On the site it is the dark-theme accent (links, rings, focus, FAQ chevrons, the invite-code border) and the focus ring inside the charcoal nav. Never under white text.
- **Forge Orange Fill** (`forge-orange-fill`): the app's `ForgeColors.forgeOrangeFill` / `forgeOrangeOnLight`. Every fill under white text in either theme (buttons, step numbers, the closing band, text selection) and the light-theme accent for links, rings and focus (5.32:1 with white). Hover darkens it to `forge-orange-fill-hover`.
- **Accent Tint** (`accent-tint`, `accent-tint-dark`): the quiet orange wash behind the legal pages' draft notice.

### Neutral
- **Charcoal** (`charcoal`): the app bar, in both themes, with `nav-link` text and white for the active language.
- **Ground / Surface** (`ground`, `surface`; dark `ground-dark`, `surface-dark`, `sunk-dark`): page, cards and screenshot frames. In dark, plan cards and the invite code sit on `sunk-dark`, one step above the surface, as the app's cards do.
- **Ink / Muted** (`ink`, `muted`; dark `ink-dark`, `muted-dark`): headings and body; muted carries every secondary line (sublines, ledes, captions, plan seats, footer).
- **Line** (`line`, `line-dark`): 1px hairlines between sections, plan list rules, FAQ rows, screenshot borders.
- **Ok** (`ok`, `ok-dark`): the check marks in plan lists, always beside the word they confirm.
- **Close Text** (`close-text`): the closing band's paragraph, a warm off-white on the fill.

### Named Rules
**The Fill Rule.** White text sits on Forge Orange only as `#B24B2B`. Raw `#FF6B3E` under white is 2.83:1 and never ships. (White on charcoal is the app bar and is correct.)

**The Rare Fill Rule.** Full orange fills are the primary button, the step numbers and the closing band. Everything else uses orange as a line, a ring or text.

**The Inherited Brand Rule.** Brand hexes are copied from `design_tokens.dart`, not chosen here. A new site colour that the app does not have needs a reason in the stylesheet comment beside it.

## Typography

**Display Font:** Montserrat (with system-ui, sans-serif), weights 600 and 700
**Body Font:** Exo 2 (with system-ui, sans-serif), weights 400, 500 and 600

**Character:** A tight, confident geometric sans for headings and figures over a slightly technical humanist sans for reading, the same pairing the app uses. All five faces are self-hosted WOFF2 from the app's own copies, subset to Latin, Latin-1 (umlauts, ß), general punctuation, € and the minus sign (`website/assets/fonts/README.md`). A character outside that subset needs the subset widened first.

### Hierarchy
- **Display** (700, `clamp(2rem, 1.4rem + 2vw, 2.625rem)`, 1.12, -0.02em): the hero headline only. Balanced wrapping.
- **Headline** (700, `clamp(1.75rem, 1.25rem + 2vw, 2.625rem)`, max 22ch): section headings. The closing band's heading goes up to 3rem at 18ch.
- **Title** (700, 1.5rem; problem statements fluid to 1.625rem; 1.125rem to 1.1875rem for list, step and plan titles): sub-headings.
- **Number** (700, tabular figures): prices (2.25rem) and the invite code (1.375rem, +0.08em tracking). Every figure on the page is Montserrat.
- **Body** (400, 1.0625rem, 1.6): running text, 52ch to 66ch. Ledes and the hero subline at 1.1875rem in muted.
- **Label** (600, 1rem, line-height 1): buttons and links. Nav links at 500; FAQ questions in Montserrat 600 at 1.125rem.
- **Caption** (400, 0.875rem; 0.8125rem under the invite code): screenshot captions in muted, with an 18px icon.

### Named Rules
**The Numbers Are Montserrat Rule.** A price, a count or a code is set in Montserrat Bold with tabular figures, as in the app.

**The Subset Rule.** No font is fetched from anywhere but `website/assets/fonts/`.

## Layout

A single 1200px column (`wrap`) with a responsive gutter: 16px under 600px, 24px from 600px, 32px from 1024px. Spacing steps are 4, 8, 12, 16, 24, 32, 40, 48, 56, 64, 72 and 96px. Sections pad 64px vertically (96px from 1024px); the hero pads 40px/64px (64px/96px on desktop).

Breakpoints: 600px (gutter), 640px (plans two up), 760px (feature list two up), 900px (nav links and nav button appear; problem statements three up over a hairline), 1024px (desktop: hero grid 4fr/5fr, trace grid 4fr/7fr with a sticky check-in at `top: 104px`, plans and feature list four up, steps horizontal with a connecting 2px line). Anchors land below the sticky nav (`scroll-padding-top: 88px`).

Every interactive element is at least 44px tall: buttons 48px (40px inside the nav), text links 44px, language links 44 x 36 inside a 4px-padded pill, FAQ rows 64px. German labels fit at 360px without a smaller font.

## Elevation & Depth

Nearly flat. Depth comes from tonal steps (ground, surface, sunk) and 1px hairlines; shadows are the faintest lift.

### Shadow Vocabulary
- **Frame lift** (light `0 1px 2px rgb(40 40 40 / 0.06), 0 2px 8px -2px rgb(40 40 40 / 0.10)`; dark `0 1px 2px rgb(0 0 0 / 0.5)`): screenshot frames only.
- **Button lift** (`0 1px 2px rgb(0 0 0 / 0.18)`): primary buttons.
- **Highlight ring** (`0 0 0 3px` accent, `0 0 0 9px rgb(178 75 43 / 0.16)`): the attention ring over a check-in figure. A state, not elevation.

### Named Rules
**The Hairline Rule.** Separate with a 1px line or a tonal step before reaching for a shadow. Plan cards carry none; the free plan is dashed and transparent.

## Shapes

Corners follow the app: 8px for buttons, the invite code, the skip link and the draft notice; 12px for screenshot frames, plan cards and the highlight ring; pill (999px) for the language switch; circles for step numbers (40px). Borders are 1px solid, dashed for "not a full card" (the free plan), and 1.5px dashed accent for the invite code, which reads as something to copy. Screenshot frames clip their image to the 12px corner.

## Components

### Buttons
- **Shape:** gently rounded (8px), 48px tall, 24px side padding, 8px gap to a trailing 20px arrow icon.
- **Primary:** Forge Orange Fill with white Exo 2 600 text and the button lift. One label per intent: every primary button on the page says "Invite your first client".
- **Hover / Active / Focus:** darkens to `#9C4125` over 180ms, the arrow nudges 3px right, press scales to 0.97; focus is a 2px accent outline at 3px offset (Forge Orange inside the nav, white inside the closing band).
- **On fill:** inverted on the closing band, white with Forge Orange Fill text, hovering to `#FDF1ED`.
- **In the nav:** 40px tall, 16px padding, shown from 900px.

### Text links
Accent-coloured, underlined (0.25em offset), 600 weight, 44px tall; hover thickens the underline to 2px. Body links inherit colour with a 1px underline.

### Navigation
The app bar: sticky, charcoal, 64px. Wordmark is the app icon (32px) plus "ForgeForm" in Montserrat 700. Three in-page links (from 900px), a pill language switch (EN/DE, the current one white with charcoal text) and the primary button.

### Screenshot frame (signature)
One frame for every product image: 12px radius, 1px line border, surface background, frame lift, image clipped. Each is a `<picture>` whose dark `<source>` swaps in the dark-theme capture; every capture is 2x and comes from `website/assets/shots/{en,de}/{light,dark}/` (provenance in its README).
- **Phone** variant: capped at 392px, the trainee app capture at its own size.
- **Chat** variant: capped at 414px for the chat crop.
- **Wide** variant: 40px top margin, full column, for the dashboard and programme library.
- Captures narrower than their column are shown at half their pixels, never stretched.
- A caption under it: 0.875rem muted, with a leading icon.

### Highlight ring (signature)
An absolutely positioned ring over one tile of the real check-in capture, placed by percentages matching the capture's crop (`website/tools/capture.mjs`, `CROPS`). Hidden at rest (opacity 0, scale 1.03); `on` fades and settles it in 260ms on the expo-out ease `cubic-bezier(0.16, 1, 0.3, 1)`. In the hero it points at sessions, calories, protein, weight and answers once, 700ms apart after 600ms, then clears; in the trace section the sticky card rings the figure whose source is in the middle of the viewport. The page is complete without the script. Under reduced motion the hero sequence does not run and every transition collapses to 1ms; smooth scrolling is turned off.

### Cards
Plan cards: surface (sunk in dark), 1px line, 12px radius, 24px padding, price in Montserrat 2.25rem with a muted Exo 2 period, a hairline above the feature list, check icons in ok and a muted remove icon for what a plan lacks.

### Invite code
An inline block in Montserrat 700, 1.375rem, +0.08em tracking, in a 1.5px dashed accent border, with a 0.8125rem muted note under it ("Example code").

### Steps
Ordered list with counter circles (40px, Forge Orange Fill, white Montserrat). Stacked with 56px left indent on mobile; four columns joined by a 2px line on desktop.

### FAQ
Native `details`/`summary` between hairlines, Montserrat 600 questions, 64px rows, a 28px accent chevron that rotates 180deg in 220ms when open.

### Closing band
The page's one full field of colour: Forge Orange Fill, white heading, `close-text` paragraph, the on-fill button.

### Icons
Material Symbols Rounded, weight 400, as an inline SVG sprite (`website/assets/icons.svg`, referenced by `<use>`), sized 1.25em, `currentColor`, always `aria-hidden` beside a text label.

## Do's and Don'ts

### Do:
- **Do** put white text on Forge Orange only as `#B24B2B`, in both themes; use `#FF6B3E` only on dark grounds or as a non-text mark.
- **Do** keep every target at least 44px tall (buttons 48px).
- **Do** show the product with real screenshots in the one screenshot frame, with light and dark captures in a `<picture>`.
- **Do** honour `prefers-reduced-motion`: the page must read completely with no script and no motion.
- **Do** regenerate the German page with `python3 -I tools/make-de.py index.html de/index.html` (from `website/`) after every change to `index.html`, and add the German string there.
- **Do** keep spacing on the steps listed under Layout and corners at 8px, 12px or pill.

### Don't:
- **Don't** write a `style` attribute or inline `<style>`/`<script>`: the CSP is `style-src 'self'; script-src 'self'`, so they are refused.
- **Don't** load anything from another host (fonts, CDNs, analytics, images); `connect-src` is `'none'` and the page must contact no third party before consent.
- **Don't** use en or em dashes in copy, in either language.
- **Don't** hand-edit `de/index.html`; it is generated.
- **Don't** add a device mockup, an illustration, a testimonial, a usage number or a logo the product does not have.
- **Don't** change a brand value (Forge Orange, the fill, charcoal, the neutrals, the fonts, the radii) on the site alone; change it in the app's `design_tokens.dart` and copy it here.
