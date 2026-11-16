# Play screenshots: how they are made

The eight phone screenshots per language in `out/play/<lang>/` are photographs
of the running app with a caption above them. Nothing on a phone screen is
drawn: Playwright drives the real Flutter web bundle in Chromium, signed in to a
seeded account, and `compose.mjs` only adds the caption, the background and the
device outline. If a frame ever disagrees with the app, recapture it; never
edit the markup to make it agree.

| Step | Script | Writes |
|---|---|---|
| Seed two accounts, Alex (English) and Jonas (German) | `seed-store.mjs` | rows on the local API |
| Photograph the app, 1080 × 2280 | `capture.mjs` | `out/en/*.png`, `out/de/*.png` |
| Frame them, 1080 × 1920, plus the feature graphic | `compose.mjs` | `out/play/<lang>/` (upload these) |

The listing text and the order to upload them in are in `../LISTING.md`.

## The stack, from nothing

The app is local-first: every trainee screen reads a database in the browser,
and a fresh browser profile fills it from the API on sign-in. So there is no
shortcut past the API: no server, no data, no screenshots.

```bash
# 1. a fresh database (the seed is not idempotent, so recreate it every run)
pg_ctlcluster 16 main start
su postgres -c "psql -c \"CREATE USER forge WITH PASSWORD 'forge' SUPERUSER;\""
su postgres -c "dropdb --force --if-exists forgeform && createdb -O forge forgeform"

# 2. the API on :5080; migrations run at startup, so restart it after recreating the database
cd FitTracker.Api && dotnet build -c Release
ASPNETCORE_URLS=http://127.0.0.1:5080 \
ConnectionStrings__DefaultConnection="Host=127.0.0.1;Port=5432;Database=forgeform;Username=forge;Password=forge" \
Jwt__Key=local-screenshot-signing-key-0123456789abcdef0123456789 Jwt__Issuer=forgeform-local Jwt__Audience=forgeform-local \
Cors__AllowedOrigins__0=http://127.0.0.1:4173 \
dotnet bin/Release/net10.0/FitTracker.Api.dll &

# 3. the web bundle pointed at that API, served on :4173 (docs/e2e-playwright.md)
cd fittnes_tracker
flutter build web --release --no-web-resources-cdn --dart-define=FORGE_API_URL=http://127.0.0.1:5080/
node ../e2e/tools/serve-web.mjs --port 4173 &

# 4. seed, photograph, frame
cd ../store/screenshots
node seed-store.mjs
node capture.mjs            # or: node capture.mjs de plan,diary  to redo single shots
node compose.mjs
```

Every value above is local and throwaway: none is a production setting.

Run the seed and the capture on the same day, on a day the plan trains (the
cycle starts on a Monday and today's session is the plan shot). The seed asserts
it and stops otherwise.

## The data

`seed-store.mjs` writes one account per language, because a food's or a
workout's name is stored once, in the language it was typed in. Exercises are
the exception: each carries an English and a German name, and the app shows the
one that matches its language. Food values are the BLS figures from the app's
own verified list, so the diary's numbers are real ones.

Three facts about the app's data model decided how the seed writes, and getting
any of them wrong produced a diary or a calendar that looked broken:

- **A logged portion stores its own values.** `FoodDetailsScreen` saves a food
  item whose calories and macros are already scaled to the amount eaten, with
  `gramm` as that amount. Seeding per-100 g values showed "Skyr 64 kcal" for a
  250 g pot.
- **A meal lists its entries, not its `foodItemId`.** The meal's own food id is
  cosmetic (`nutrition_sync.dart` says so); the app sends every food as an entry
  and shows only entries. Seeding the first food through `foodItemId` alone made
  it vanish from every meal.
- **The calendar dots a finished day only if its workout has a colour.** The
  plan editor's palette sets `Workout.Color`, a signed 32-bit int (the app sends
  `toSigned(32)`). Without colours the calendar shows no history at all.

## Things that will bite you

**Flutter's semantics tree is what Playwright can see, and an Android user
agent changes how it switches on.** The barcode scanner only runs when Flutter
believes it is on a phone, and on the web it takes the platform from the user
agent, so the capture presents as Android Chrome. That also switches the engine
to its mobile semantics enabler, which ignores a synthetic click on the
placeholder and only accepts a tap within one pixel of the placeholder's
centre. The placeholder covers the viewport, so `boot()` taps the exact centre.

**The first keystroke after focusing a field is sometimes dropped.** A sign-in
sent "torePass!2026" and got a 401. `typeReliably` types, reads the field back
and types again until it holds the value.

**The Login button disappears while the request runs.** Waiting for it to
detach proves nothing; the capture waits for what only a signed-in app shows
(the profile-setup skip or the tab bar) and checks the login response. Auth
allows five requests a minute, so a 429 waits the window out.

**The Gym tab is labelled `navGymShort`**, "Training" in German, not `gym`
("Fitnessstudio"), which is only the screen's title.

**A wheel delta scrolls a ninth of itself at device scale 3** (900 moved the
content 100 CSS px), so `scroll()` takes CSS pixels and multiplies.

**The active workout goes last.** Leaving it open makes every later app start
ask "Resume workout?".

**`Manage Exercises` is in the semantics tree but is not hit-testable**, so a
normal click times out; dispatching the click to the node works.

## The camera and the barcode

The capture machine has no camera and cannot reach Open Food Facts, so those two
are stood in for, and nothing else is:

- `capture.mjs` draws one camera frame in the browser (a product label with an
  EAN-13) and hands it to Chromium's fake camera as a Y4M file. The barcode is a
  `2…` in-store number, so it names no real product, and it sits in the middle
  of the frame, because the scanner's window is a strip across the middle of the
  screen; drawn lower, the window showed blank label.
- The reader decodes it for real. The product lookup it then sends is held
  until the viewfinder is photographed, then answered with typical skyr values.
  Open Food Facts search is answered with no hits, which leaves the app's own
  verified list in the search shot.

## Found while capturing

Defects in the app, recorded here and not fixed by this change:

- **The paywall and the settings disagree about CSV export.** `PaywallScreen`
  lists "Export workout data (CSV)" as Pro; the settings screen offers every
  export to everyone.
- **A scanned product's portion reads "1 serving (150 g)" in German.** The
  serving label is not localised.
- **The weight chart's top axis labels overlap** ("88.3" drawn over "88.2").
- **The Gym calendar's toggle reaches the semantics tree as a bare group**
  ("Mon 9/11"), with no label or state saying it opens and closes the calendar.

Two defects the September capture recorded are gone: today's diary renders, and
logged sets come back to a fresh device (`_reconcileLoggedSets`).

## History

An English-only listing package with an iOS set was made on 1 September on
`claude/app-store-listing-optimization-f8mpd4` and never merged. This one
replaces it: same approach, current app, both languages, Play only (there is no
App Store app), and the plan and the scanner first.
