# Creative playbook

How ForgeForm's short-form videos are made, published and improved. The
evidence is in `research.md` and `competitor-analysis.md`; the hard rules are in
`retention-framework.md`; the concepts are in `video-concepts.md`; the engine is
`marketing/` (its README has the commands).

## 1. What a ForgeForm video is

A ForgeForm video is the real app, framed by one sharp idea, in under 30
seconds. It earns its place in a feed by being useful or recognisable
*before* it is an ad; the product appears because it is the clearest way to
show the idea, not because a product shot is due.

Three commitments come from `PRODUCT.md` and are not up for testing:

1. **Every screen is a capture of the app.** Crops and camera moves only. If a
   video needs a screen that doesn't exist, the video waits.
2. **Every number is either the app's or a study's.** App numbers come from the
   seeded demo accounts and say "demo data/demo client" where a viewer could take
   them for a real result; study numbers name the study on screen.
3. **No people, results or praise we don't have.** No testimonials, user counts,
   transformations or "as seen in". `founder/facts.md` says there are none yet.

## 1a. German first

The owner's direction (28 November 2026): **German mainly.** The German set
(`marketing/src/info/reels.de.ts`: info reels, coaches first, then solo users;
`video-engine.md` §9) is the primary one; the English set
is kept for later and for English-speaking coaches in Germany.

- **The app on screen is German.** Captures come from a German browser over
  German demo data (`marketing/capture/`, `LANG=de`). Never put German captions
  over English screens.
- **"Du", like the app.** Short, direct, no anglicism where German has a plain
  word ("Trainingstreue" over "Adherence" in copy, though the console's own
  labels are shown as they are). Coach terms Germans actually use stay English:
  Coach, Check-in, Tracking, Split, RPE.
- **German numbers.** 1,6 g/kg · 1.850 kcal · 35 %. `useNumber` formats
  animated numbers; hand-written numbers in copy follow the same rules.
- **The German-only angle:** values from the Bundeslebensmittelschlüssel (BLS)
  and German exercise names. `bls-verified` exists only in German.
- **Legal points for German posts** (see `docs/legal-compliance-eu-de.md` before
  changing any of them):
  - No misleading claims (§5 UWG): every number is the app's or a cited study's.
    The app's screens show seeded demo data, unlabelled by the owner's choice
    (28 November 2026), so they are never presented as a real client's result.
  - No comparisons that name or identify a competitor (§6 UWG); the copy asks
    questions ("Von irgendwem eingetippt? Oder nachgemessen?") instead of
    disparaging other apps.
  - A creator paid to post a ForgeForm video must label it as advertising
    ("Werbung"/"Anzeige", §5a UWG). Our own brand account doesn't need the label.
  - A commercial social-media profile needs an Impressum link (§5 DDG), like the
    website.
  - Music is our own (`make-audio.mjs`), so no GEMA licence is needed; a sound
    picked from TikTok's or Instagram's library at upload must come from the
    commercial library on a business account.

## 2. Voice

Short, direct, specific: the app's own copy rules (CLAUDE.md "Copy & tone").

Write like a person posts, not like a brand advertises. Advice is "du". Where
the founder shows what he built, it's "ich" ("Hab ich für meine App gebaut"):
those lines are drafts until he confirms or rewords them, because they speak for
him. Never invent a persona: no "meine Kunden", no "ich hab 10 kg verloren".
Endings ask a question, prompt a save or a send, or stop; they never say "jetzt
herunterladen".

| Write | Not |
|---|---|
| Your client's check-in, already filled in. | Revolutionise your coaching workflow! |
| Tom: 35%. | Gain powerful insights into client engagement. |
| Schick das deinem Trainingspartner. | Jetzt kostenlos bei Google Play laden! |
| 150 g of skyr: 96 kcal. | Super accurate nutrition tracking. |

Hooks are statements or questions a person would say out loud. Captions are one
clause. Numbers beat adjectives.

## 3. Visual system: a post, not an ad

The first version had a brand look: device mockups, a browser frame with the URL,
six designed backgrounds with orange glows, kinetic titles, whooshes, and a logo
end card with "Kostenlos bei Google Play". The owner's verdict: *it reads like a
software ad, not like a post from someone you'd follow.* He was right, and it
matters for reach: people swipe past what looks like an ad before the first word
lands, and an ad earns no follows. So every video now looks the way creators
post their own clips:

| Then (ad) | Now (post) |
|---|---|
| Phone and browser mockups | The capture full-screen, like a screen recording, with the editor's slow zoom toward the thing that matters |
| Designed backgrounds | Text-only beats sit on the video's own screen, blurred and darkened |
| Kinetic word-by-word titles | The platforms' own text boxes (white box for the main line, dark box for captions and labels) that pop in whole |
| Slides, whips and zooms between scenes | Hard cuts |
| Whooshes and impact hits | A soft pop when a text box appears; the bed can be swapped for a trending sound at upload |
| Logo end card, store chip | A last line in the account's voice ("Schick das deinem Trainingspartner.") and one plain mention ("App: ForgeForm") |
| Highlight glows | The red circle an editor draws around a number |
| Link and store in the video | Link, store and hashtags in the upload description (`post`, written next to each MP4) |

One look for every video, the way a creator's account has one. Variety comes from
the formats and the screens, not from backgrounds.

Brand tokens still apply where the app is on screen (it is the app) and in the
type: Montserrat for every text box.

## 4. The engine in one paragraph

The German set is info reels, described in `video-engine.md` §9: narrated
chapters that build up like a training log, the app shown in one consistent
phone frame. The rest of this section describes the English set's format.

A video is a config in `src/videos.ts`: an
id, a tempo, a music bed, three hooks, a list of scenes (`hook`, `statement`,
`phone`, `desktop`, `zoom`, `counter`, `list`, `compare`, `chaos`, `split`,
`montage`, `cta`) and `post`, the upload description. Scene lengths come from the tempo unless set. One `Video` composition
renders any config; each extra hook is its own composition (`id--h2`, `id--h3`)
that changes only the first line, so an A/B test compares one variable. Focus
regions on the screenshots are named in `src/regions.ts`.

## 5. Content mix, as an experiment

The starting split, from the brief, is a hypothesis:

| Share | Category | Why we expect it to work | Rendered |
|---|---|---|---|
| 40% | Education (useful to someone who's never heard of us) | Earns sends and saves, which drive non-follower reach on Reels [Platform] | 8 de · 7 en |
| 30% | Product demos | The product *is* the hook when it's demonstrable in 3 s [Vendor] | 5 · 5 |
| 20% | Relatable problems | Recognition drives sends ("this is you") [Observed] | 3 · 3 |
| 10% | Direct promotion | Needed, and the least likely to travel | 2 · 2 |

After 4 weeks of posting (§7), the split moves toward whatever the analytics
show converts, not what gets views.

### Audience split

Trainers and independent users are different buyers. Post trainer content where
coaches are (Instagram Reels, LinkedIn video as a secondary channel, YouTube
Shorts) and independent-user content where lifters are (TikTok, Reels, Shorts).
`analytics/performance.csv` records the audience, so this too can be read back.

## 6. QA checklist (before anything is published)

`npm run qa` checks the mechanical rules. A person checks these on the rendered
MP4, at phone size, **once muted and once with sound**:

- [ ] Frame 0 shows the hook; nothing to wait for.
- [ ] The hook is specific; it would make *me* stop.
- [ ] Every screenshot is real and unedited; the crop doesn't change its meaning.
- [ ] Every number is the app's or cited, and no demo figure is presented as a real result.
- [ ] Text is readable at phone size; nothing important sits under the platform's
      bottom bar or right rail (`SAFE` in `theme.ts`).
- [ ] No text overlaps another layer; no element is cut at the frame edge
      unless it's a deliberate camera push.
- [ ] The question in the hook is answered before the CTA.
- [ ] Cuts land on beats; the hit lands on the number.
- [ ] It looks like a post: no logo card, no mockup, no store chip; the last line is the account talking.
- [ ] The upload description (`<id>.txt`) has the link and the hashtags.
- [ ] Pro features are labelled Pro where shown.
- [ ] German version (if any): labels fit, the app is in German.

`npm run stills` writes a contact sheet per video to `out/qa/` for a quick look
at every 1.5 s.

## 7. Testing protocol

**Week 0 (before posting).** Finish the research step this session could not do:
an hour in TikTok's Creative Center, Top Ads, Health & Fitness, last 30 days;
log 50 ads into `marketing/analytics/swipe-file.csv`. Adjust concepts where the
swipe file disagrees with `research.md`.

**Weeks 1–4.** Post one video a day per active platform, rotating categories to
match §5. For each video post hook 1; after 48 h, post hook 2 of the best two
videos of the week. Record every post in `analytics/performance.csv` at 48 h and
7 days.

**Read-outs.** `npm run analyze` ranks hooks, lengths, styles, categories and
audiences on the metrics that matter, in this order:

1. **Viewed vs. swiped / 3-second hold**: is the hook working?
2. **Average % viewed** and **average watch time**: is the body working?
3. **Sends/shares and saves per 1,000 views**: is it worth passing on?
4. **Profile visits and link clicks per 1,000 views**: does it make people curious about the app?
5. **Installs/sign-ups** (UTM or promo code, see `analytics/README.md`): does it sell?

A result counts only with ≥ 3 videos per group and ≥ 1,000 views each; below
that, `analyze` says "not enough data" rather than naming a winner.

**Decisions.** Kill a hook pattern after 3 losses. Scale a format after 3 wins
by producing two new concepts in it. Change one variable at a time.

## 8. Publishing notes per platform

| | TikTok | Instagram Reels | YouTube Shorts |
|---|---|---|---|
| File | 1080 × 1920, H.264, AAC | same | same |
| Sound | Consider swapping our bed for a trending sound at upload | Same; Reels' audio library | Our bed is fine |
| Caption | Hook restated + 3–5 hashtags | Hook + line break + CTA; DM-share prompt ("send this to a coach friend") for sends | Title = hook |
| Link | Bio link / TikTok Ads app install | Bio link; Reels ads with app install | Related video / channel link |
| Watch | 3-s views, % viewed | Watch time, sends, likes per reach | Viewed vs. swiped, avg % viewed |

German posts use the German renders (`marketing/videos/de/`); hashtags in German
where the audience searches in German (e.g. #kalorienzählen, #krafttraining,
#personaltrainer, #onlinecoaching), English for the rest.
