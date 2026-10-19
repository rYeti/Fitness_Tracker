---
version: 1
slug: "website-index-html"
primary_target: "website/index.html"
related_targets: ["website/de/index.html"]
---

## Scope

The public marketing landing page for trainers (`website/index.html`, German twin `website/de/index.html`). Visitor mode: Persuade. Static HTML/CSS, self-hosted assets, no third-party requests.

## Audience and job

Personal trainers and online coaches deciding whether to move their roster onto ForgeForm. Action: "Invite your first client" (links to the console at app.forgeform.com). Proof available: the product's real behaviour, shown as live HTML previews with example data labeled as such. No numbers, testers or testimonials exist; none are shown.

## Constraints

Brand binding (PRODUCT.md). EN and DE, labels fit at 360 px in German. Impressum and privacy linked from every page. Prices: Free 3, Solo 10 at 59, Pro 30 at 119, Studio 200 at 239 (currency and period assumed EUR per month; Studio seats differ from the code's 100).

## Direction contract

THESIS: The check-in arrives already filled in. The page opens on one client's weekly check-in assembling itself, then traces every figure back to where it came from. It refuses the category default of a headline over three equal feature cards and a decorative device mockup.

OWN-WORLD: The ForgeForm app's own material: charcoal app bar, Forge Orange as the one accent (B24B2B under white text or on light grounds), light grey ground with white 12 px cards in light, 121212/1E1E1E/2C2C2C in dark, macro red, blue and green on nutrition figures only, status tones paired with words. Montserrat Bold for headings and every number, Exo 2 for labels and body. Material Symbols Rounded icons. 8/12/16 px radii, pill for chips and progress.

STORY: A trainer sees a finished check-in, believes the client's own logging produces it, sees where each number comes from, sees programmes and targets reach the client, checks price and privacy, and invites a client.

FIRST VIEWPORT: Charcoal nav bar (wordmark, three links, EN/DE, primary button). Left 5 of 12 columns: headline at about 56 px Montserrat, 19-word subline, primary button and a "See pricing" text link. Right 7 columns: the check-in card at real UI scale, rows filling in one after another (sessions, average calories against target, protein days as seven day chips, weight trend, three answers), small "Example check-in" label under it. Primary action visible without scrolling at 1280x720 and 390x844.

FORM: "The week, assembled", fourth on my ordered list, chosen by the user over the dealt three as Impeccable's pick; seed key 271cc20b (degraded roll, no challengers). Signature interaction: the hero check-in fills in once on load; in the trace section a sticky copy of the card highlights the row whose source is on screen.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

## Unresolved

Impressum operator details, privacy policy for the website, currency and billing period, Studio seat count in code, real screenshots to replace or sit beside the HTML previews, testimonials once beta trainers exist.
