# Competitor analysis: how fitness apps sell themselves in short form

Researched 28 November 2026. Evidence labels as in `research.md`
([Platform], [Study], [Vendor], [Observed], [Hypothesis]). This is about
*creative*: what competitors say and how they show it. It is not a feature
matrix; ForgeForm's own feature list is in `PRODUCT.md` and `store/LISTING.md`.

## 1. Who ForgeForm is up against

ForgeForm sells to two audiences with one product, which no competitor below
does in its marketing. That is the first finding.

| Competitor | Audience | Creative they're known for | Evidence |
|---|---|---|---|
| **MyFitnessPal** (acquired Cal AI, Dec 2025) | Calorie counters | Athlete partnerships (e.g. NFL's Nick Chubb), expert-led content; Cal AI's UGC machine now in the family | [Vendor] ([Latterly](https://www.latterly.org/myfitnesspal-marketing-strategy/), [Netinfluencer](https://www.netinfluencer.com/?p=55375)) |
| **Cal AI** | Calorie counters | Hundreds of creators, product shown in under 3 s (photo → calories), a dozen-plus faceless brand accounts | [Vendor] / founder interviews ([Virlo](https://virlo.ai/resources/cal-ai-marketing-strategy), [RevenueCat](https://www.revenuecat.com/blog/growth/jake-castillo-cal-ai-sub-club-podcast-2026)) |
| **Hevy** | Lifters | Growth without paid ads, attributed to social features and ASO; users' shareable workout graphics do the marketing | [Platform case study] ([Meta](https://developers.facebook.com/success-stories/hevy/), [The Bridge](https://thebridge.jp/2023/11/fitness-social-app-hevy-surpasses-millions-of-downloads-in-5-months-without-paid-promotion)) |
| **Ladder** | Gym-goers wanting a plan | Time-bound challenges ("give me 6 weeks"), calendar anchors, identity archetypes, gendered creative | [Vendor / podcast] ([Intelligent Artifice](https://www.buzzsprout.com/2459973/episodes/17778937-deconstructing-ladder-s-growth-engine-urgency-fomo-identity)) |
| **BetterMe** | Weight loss | Lifestyle and emotion-led stories at volume | [Vendor / podcast] ([Intelligent Artifice](https://www.buzzsprout.com/2459973/episodes/17926007-deconstructing-betterme-s-2m-ad-engine-stories-lifestyle-emotion)) |
| **ABC Trainerize / TrueCoach / Everfit** | Coaches | Blog-led education ("how to market on Reels"), free resource bundles, comparison pages; little native short-form product creative surfaced | [Vendor] ([Trainerize](https://www.trainerize.com/blog/the-value-of-creating-instagram-reels-for-fitness-services), [TrueCoach](https://truecoach.co/?p=1982), [G2](https://www.g2.com/compare/abc-trainerize-vs-everfit-vs-truecoach)) |

## 2. What each one teaches, and what we take from it

### Cal AI: the product must be the hook

Cal AI's whole category argument fits in one shot: point a phone at food, a
number appears. Interviews and teardowns agree the integration worked because
it needed no behaviour change from the creator; it looked like their normal
content. They also document a miss: paid UFC creators who moved no downloads.

**We take:** the product shot is the hook, not the ending. ForgeForm's
equivalent one-shot demos, all real and all captured: barcode → nutrition card
(`trainee/scanner.png` → `scanned.png`), roster with adherence badges
(`console-desktop/dashboard.png`), a check-in that arrives already filled in
(`console-desktop/client-sophie.png`).
**We don't take:** the volume-of-creators model. There are no creators, no
budget for them, and no testers yet (`founder/facts.md`). Our engine is the
faceless-brand-account half of their playbook (F2 in `research.md`).

### Hevy: the user's data is the content

Hevy's stat cards (PRs, volume, muscle split) are made to be posted. Meta's
case study reports a 42% rise in shares within eight weeks of Stories sharing.

**We take:** the numbers in our captures are the content: "4 of 4 sessions",
"7 of 7 days protein on target", "−0.4 kg vs last week". They are what the
console really shows for the seeded client. Videos zoom into them rather than
around them.

### Ladder: urgency and identity, used carefully

Ladder anchors to dates ("starting January 6") and identities.

**We take:** concrete time frames that are true of the product, like "your
week, reviewed in 30 seconds", "Sunday night check-ins". Calendar anchors suit
January, so they're queued in `video-concepts.md`, not used now.
**We don't take:** body-transformation identities ("dad bod to Greek god").
We can't show a transformation we didn't see, and PRODUCT.md's first principle
is that every claim maps to shipped behaviour.

### MyFitnessPal: authority

Expert-led content gives a calorie counter credibility.

**We take:** authority from sources, not faces. Educational videos cite the
study on screen (Morton 2018 for protein), which is cheaper than a celebrity and
can't be called a paid opinion.

### Trainerize, TrueCoach, Everfit: the gap

The coach-software leaders market mostly through long-form education on their
blogs. Their short-form presence is about *teaching trainers to do Reels*, not
showing their own product in a Reel. Vendors themselves write that delivery
platforms "have zero features for finding new clients".

**We take:** the open lane. Short, native, product-first video aimed at coaches
is under-supplied. Their pain framing (WhatsApp + spreadsheets break at
10–20 clients; check-ins eat Sunday evenings) is consistent across vendors, so
it's probably close to what coaches feel; we use it, and we test it.

## 3. Positioning map

```
                     shows the real product in the first 3 s
                                     ▲
                        Cal AI ●     │
                                     │     ● ForgeForm (target)
                     Hevy ●          │
  one audience ──────────────────────┼────────────────────── two audiences
                     Ladder ●        │
                 MyFitnessPal ●      │
                         BetterMe ●  │   ● Trainerize / TrueCoach
                                     │
                     lifestyle, story or education first
```

No competitor surfaced talks to coaches *and* to the people who train alone in
the same feed. ForgeForm can, because it is literally the same app: the
client's app is the coach's data source. Brand videos say that in one line
("Coach or train solo: same app, same data").

## 4. Claims we can make that competitors can't (all verified in the repo)

| Claim | Where it's true | Who else says it |
|---|---|---|
| The check-in arrives already filled in: sessions, average calories, days on target, weight trend | `docs/trainer-weekly-check-in.md`; captured in `console-desktop/client-sophie.png` | None surfaced |
| The coach sees what the client logged, as they log it | `docs/sync-architecture.md` part four (live updates) | Trainerize/Everfit sync client data; none lead with it |
| Separate rest-day calorie and macro targets set by the coach | `docs/trainer-nutrition-targets.md`; `console-desktop/nutrition.png` | Not surfaced in competitor creative |
| Chat is end-to-end encrypted | `docs/chat-encryption.md` | Not surfaced |
| Paid trainer plans include Pro for every client | `docs/trainer-licensing.md` | Not surfaced |
| Barcode scan, 7,140 verified foods (BLS), 873 exercises in EN and DE | `store/LISTING.md` | MyFitnessPal/Cal AI lead with food logging; few with German food data |
| Over the seat limit never removes a client | `docs/trainer-licensing.md` | Not surfaced |

## 5. What we will not copy

Scripts, music, faces, brand colours, taglines and specific edits of any of
the above. Formats are shared property of the medium; executions are not.
