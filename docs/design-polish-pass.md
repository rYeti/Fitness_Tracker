# Design polish pass (December 2026)

A short list of "seventeen design polish tips" went round in December 2026, and
the owner asked for them to be applied wherever they fit. This document records
what each tip found in ForgeForm, what was changed, and — because most of them
were already true — why the ones that were missing had gone unnoticed.

## How it was checked

The website (`website/`) is plain HTML and CSS, so most of the tips are about
it. Every page, English and German, was opened in Chromium at 320, 360, 768 and
1280 px wide, in the light and the dark theme, and a script asked each one
three questions: is the document wider than the window (sideways scroll), does
any button or link-button take more than one line, and is any text both under
14 px and lighter than weight 400. The Flutter app was checked by reading: every
`boxShadow`, every gradient, every `FontWeight` below 400 and every place a
focus colour is made transparent.

That script found two faults, both German, both invisible at the width and in
the language the pages were written in — the same shape as
`docs/text-wrap-check.md` and `docs/food-details-ui.md`. Nothing in CI renders
the website, and a layout that overflows is still a valid layout: no tool
reports it.

## What changed

**A heading wider than a phone.** The German privacy policy's title,
"Datenschutzerklärung", is one word. At the legal pages' smallest heading size
(30 px) it is 358 px wide, so on a 320 px phone the whole page scrolled
sideways. English headings never meet this, because English doesn't build
twenty-letter compounds. Headings now set `hyphens: auto` (the pages carry
`lang="de"`, so the browser hyphenates with its German dictionary:
"Datenschutz- / erklärung") and `overflow-wrap: break-word` as the fallback for
a browser without one. Shrinking the heading would have fixed this one word and
left the next.

**A link-button on two lines.** `.link` — the underlined secondary action —
could wrap, unlike `.btn`, which already had `white-space: nowrap`. On the
German app page at desktop width, "ForgeForm bei Google Play laden" sits in a
quarter-width column and broke after "Play". `.link` now never wraps, and the
German label is "Bei Google Play laden", which fits its column; the heading
above it already says ForgeForm. Following the rule in
`docs/text-wrap-check.md`, a label is made to fit by wording, not by a smaller
font. With `nowrap`, a future label that is too long overflows instead of
wrapping, and the check above reports that as an element off the edge.

**A grey shadow on orange.** The white button in the orange closing band
(`.btn--on-fill`) inherited `.btn`'s neutral black shadow. On a coloured ground a
black shadow at low opacity reads as a grey smudge, because the eye expects a
shadow to be a darker version of what it falls on. It is now a dark shade of the
band's own hue (`rgb(90 30 12 / 0.45)`). Every other shadow in the site and the
app falls on a neutral surface, or (the colour pickers in the plan editor)
already takes its element's colour.

**A gradient with a hard edge.** The Client Detail sparkline fades its fill
from 22 % to 0 % opacity in two stops. A linear ramp in opacity does not look
linear: the last stretch, where it approaches zero, reads as an edge. The fade
now follows an ease-out curve through five stops (0.22, 0.16, 0.09, 0.03, 0).
Not compiled in this change; there was no Flutter SDK in the session.

**No preview for links to the web app.** `forgeform.de` has had Open Graph tags
and preview images since the site launched, but `app.forgeform.de`, the address
trainers and iPhone users actually paste into chats, had only a `description`.
`fittnes_tracker/web/index.html` now carries `og:title`, `og:description`,
`og:image` (the website's app image, by absolute address, which a link-preview
crawler fetches and the browser never does — so it doesn't touch the
third-party rule in `docs/legal-compliance-eu-de.md` §17) and `theme-color`.
There is deliberately no `og:url`: the same bundle is served by the E2E suite
and by any host it is deployed to.

## The tips that were already met, or don't apply

| Tip | Where ForgeForm stands |
|---|---|
| 1. Fewer alignment lines | Not audited: it is a judgement made by looking, screen by screen, not a rule a script can check. |
| 2. Meta tags + preview image | Website: already done. Web app: added (above). |
| 3. 24 fps or more | No video or frame animation on the site; the app's motion is Flutter's own. |
| 4. All shades the same hue | The neutrals are true greys, as the design tokens fix them; every orange tint is the brand hue. |
| 5. Buttons on one line | `.btn` already; `.link` added (above). The app's labels follow `docs/text-wrap-check.md`. |
| 6. Eased gradients | The sparkline was the only gradient in either client; eased (above). |
| 7. Slashed zeros in code | Not possible: neither Montserrat nor Exo 2 ships a `zero` feature. Invite codes are hex, so there is no letter O to mistake for 0. |
| 8. Fade overlaps as a group | Nothing fades while overlapping something else. |
| 9. Highlights stick out | No highlighted text on the site. |
| 10. Use my design system | The site's tokens mirror `design_tokens.dart`; the app uses `ForgeColors` and the theme. |
| 11. Keep the focus ring | The site sets a visible `:focus-visible` ring everywhere and never removes one; the app makes no focus colour transparent. |
| 12. Nothing scrolls sideways | Fixed for German headings (above); every page now passes at 320 px. |
| 13. No thin small text | No weight under 400 anywhere, on the site or in the app. |
| 14. Urgency in words | Status in the app is a word with a colour (`StatusBadge`), per CLAUDE.md. |
| 15. Full screens in svh | Nothing on the site is sized in `vh`; the web app's splash uses `height: 100%`. |
| 16. Tint shadows on colour | One shadow on orange fixed (above). |
| 17. Hang the quote marks | The site has no pull quotes; its quotation marks are all mid-sentence. |

## The lesson

Most of these tips were already true, because CLAUDE.md and the earlier audits
had turned them into rules. The two faults that were left were both in German
and both at a width nobody designs at — and both would have been found by one
pass of a script that loads every page at every width in both languages. When a
new page or a German string goes onto the website, run that kind of pass: the
browser is the only thing that knows how wide a word is.
