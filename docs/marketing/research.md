# Short-form video research: what keeps people watching

Researched 28 November 2026 for ForgeForm's short-form engine (`marketing/`).
This document is the evidence the rest of `docs/marketing/` stands on. Every
claim carries a label, because the field is full of confident numbers with no
method behind them:

| Label | Meaning |
|---|---|
| **[Platform]** | Said by TikTok, YouTube or Instagram/Meta themselves (help centre, creative guide, an executive on the record). |
| **[Study]** | A published study or survey with a stated method. Its scope is given, because most are narrower than they are quoted. |
| **[Vendor]** | A tool vendor's or agency's own data. Usually unverifiable and usually selling something. Useful as a lead, not as a benchmark. |
| **[Observed]** | A pattern seen across documented examples. Not measured. |
| **[Hypothesis]** | Something we believe and will test with ForgeForm's own numbers (`marketing/analytics/`). |

## 0. What this research could and could not do

The brief asked for at least 50 high-performing videos to be watched and
reverse-engineered. **That was not possible from this environment, and nothing
below pretends otherwise.** The session has no logged-in TikTok or Instagram
account, TikTok's Creative Center Top Ads dashboard needs one, and video
playback is not available to the research tools. What *was* possible:

- reading what the three platforms publish about ranking and creative;
- reading published teardowns of named fitness and app campaigns (Cal AI,
  Ladder, Hevy, MyFitnessPal, BetterMe, Trainerize) and agency analyses that
  name their sample sizes (RocketShip HQ's 800+ fitness creatives, Winning
  Hunter's 21-day-plus ads, Intelligent Artifice's 210+ Ladder ads);
- reading the psychology literature on curiosity and attention.

The format catalogue in §4 is therefore built from *documented* examples and
recurring formats, not from 50 videos watched frame by frame. The one step
that closes this gap is cheap and is the first task in `creative-playbook.md`
§7: an hour in the Creative Center filtered to Health & Fitness, last 30 days,
logging each top ad into `marketing/analytics/swipe-file.csv` with the same
columns §4 uses.

No view counts, engagement rates or "viral" claims about any specific video are
given here, because none could be verified.

## 1. How each platform decides who sees a video

### TikTok

- **[Platform]** TikTok's creative best-practices guide for performance ads says
  to introduce the content proposition in the first 3 seconds; an alternative
  version of the same article frames the hook window as the first 6 seconds,
  using suspense, surprise or emotion. It recommends captions or text overlays
  for context at a reading pace of **5–10 words per second**.
  ([TikTok Ads Help: Creative best practices](https://ads.tiktok.com/help/article/creative-best-practices))
- **[Platform]** TikTok's SMB Creative Playbook and Creative Codes decks
  repeat the 3–6 second hook window and push native, vertical, sound-on creative.
  ([SMB Creative Playbook](https://www.tiktok.com/business/library/SMB_Creative_Playbook_External.pdf),
  [Creative Codes](https://www.tiktok.com/business/library/Creative_Codes_May_2023.pdf))
- **[Study, platform-commissioned]** Kantar for TikTok (US, January 2021): 88%
  of TikTok users said sound is essential to the experience. A survey of
  perception, not a measure of ad performance.
  ([TikTok × Kantar](https://ads.tiktok.com/business/en-US/blog/kantar-report-how-brands-are-making-noise-and-driving-impact-with-sound-on-tiktok))
- **[Vendor]** "3–5 creative variations per ad group" and "refresh every 2–3
  weeks" are widely repeated and attributed to TikTok; treat as guidance.

### YouTube Shorts

- **[Platform]** YouTube Studio reports **Viewed (vs. swiped away)**, the share
  of times a Short was watched rather than swiped past. YouTube publishes no
  target for it. ([YouTube Help: content performance](https://support.google.com/youtube/answer/12220281),
  [reach](https://support.google.com/youtube/answer/9314355))
- **[Platform]** YouTube has said there is no length that is favoured by the
  Shorts algorithm; the maximum went from 60 seconds to 3 minutes in October 2024.
  ([TechCrunch, Aug 2023](https://techcrunch.com/2023/08/25/youtube-demystifies-the-shorts-algorithm-views-and-answers-other-creator-questions/))
- **[Survey]** Adobe Express (June 2026): 46% of creators *believe* under 30
  seconds is ideal. A belief survey, not a performance measurement.
  ([Adobe](https://www.adobe.com/express/learn/blog/youtube-shorts-length-study))

### Instagram Reels

- **[Platform]** Adam Mosseri (January 2025) named the top three ranking signals
  for Reels: **watch time, likes and sends**. Watch time is weighed both as share
  of the video watched and as seconds watched; likes per reach matter more for
  reaching followers, sends per reach (DM shares) more for reaching non-followers.
  ([Social Media Today](https://www.socialmediatoday.com/news/instagram-shares-algorithm-insights-2025/738034/),
  [Buffer](https://buffer.com/resources/instagram-algorithms/))
- **[Vendor]** Multipliers such as "sends weigh 3–5× likes" are not Instagram's.

### What the three agree on

| Signal | TikTok | Shorts | Reels | What it means for a video |
|---|---|---|---|---|
| The opening decides distribution | 3–6 s window | Viewed vs. swiped | Watch time | The first second must already say something. |
| Share of video watched | Yes | Avg. % viewed | Relative watch time | Shorter videos that are watched through beat long ones that aren't. |
| Seconds watched | Yes | Avg. view duration | Absolute watch time | ...but a 30 s video watched to the end beats a 10 s one. Length is earned, not avoided. |
| Sharing | Shares | Shares | **Sends** (strongest for new reach) | A video should contain one thing worth sending to a specific person ("this is you"). |

## 2. Watching without sound

- **[Study]** Verizon Media & Publicis Media (2019, 5,616 US adults 18–54): 69%
  watch video with sound off *in public places*, 25% even in private; 80% said
  they are more likely to finish a video with captions.
  ([3Play Media summary](https://www.3playmedia.com/blog/verizon-media-and-publicis-media-find-viewers-want-captions/))
- Read together with Kantar's 88%: TikTok users *value* sound, and a large share
  of all mobile viewing still happens muted. **Every video must work muted and be
  better with sound.** On-screen text carries the story; sound adds energy.
- **[Vendor]** Winning Hunter's review of TikTok ads that ran 21+ days with
  rising spend: about 70% had a caption in the first frame.
  ([Winning Hunter](https://winninghunter.com/blog/scroll-stopping-hooks-tiktok-ads))

## 3. Why people keep watching: the psychology

### Curiosity is a gap, and the gap must close

- **[Study]** Loewenstein's information-gap theory: curiosity is a feeling of
  deprivation caused by a perceived gap in knowledge, strongest when the gap is
  *modest*: the viewer must feel close to the answer. Golman, Loewenstein et al.
  (2021) tested the extended framework in five experiments (n = 2,361).
  ([Golman et al., CMU](https://www.cmu.edu/dietrich/sds/docs/golman/the-demand-for__and-avoidance-of__information.pdf))
- **[Study]** Frontiers in Psychology (2024), on game ads: incomplete videos
  created a curiosity drive that raised willingness to act.
  ([Frontiers](https://www.frontiersin.org/journals/psychology/articles/10.3389/fpsyg.2024.1374649/full))
- **Translation:** open one specific question in the first second ("Is this
  meal 600 or 900 kcal?") and close it on screen before the end. A gap that
  never closes is clickbait, and both viewers and platforms punish it.

### Attention is spent on change

- **[Observed]** Viewers swipe when a frame stops giving new information.
  Fitness content that holds attention changes something on screen every
  1.5–3 seconds: a cut, a zoom, a number moving, a new line of text.
- **Cognitive load cuts the other way.** TikTok's own 5–10 words per second is a
  ceiling, not a target. One idea per screen; never ask the viewer to read
  a paragraph *and* parse a dense UI at the same time. When a UI screenshot is on
  screen, the text should point at one thing in it.

### Reward anticipation and payoff

- **[Observed]** The strongest fitness formats promise a specific reward early
  (a number, a reveal, a before/after) and pay it off *late but not last*:
  payoff at ~70–85% of runtime, then a short tail (CTA or loop), so the payoff
  isn't cut off by the swipe that follows the CTA.

### Loops

- **[Observed / Hypothesis]** A last frame that leads naturally into the first
  (same question, same visual) gets replays counted as watch time on every
  platform. Only use it where the content supports it; a forced loop reads as a
  glitch.

## 4. Format catalogue: documented examples

Each row is a format seen repeatedly in documented fitness or app marketing.
"Evidence" says where it is documented and how strong that is.

| # | Format | Typical structure | Documented in | Evidence |
|---|---|---|---|---|
| F1 | **UGC creator + app demo** | Creator talks to camera, phone screen inserted at the moment of the claim | Cal AI: 250–300+ creators, "spray and pray" UGC + "sniper" influencers; product demonstrable in under 3 s ([Virlo](https://virlo.ai/resources/cal-ai-marketing-strategy), [FunnelFox](https://blog.funnelfox.com/cal-ai-influencer-marketing/), [RevenueCat podcast](https://www.revenuecat.com/blog/growth/jake-castillo-cal-ai-sub-club-podcast-2026)) | [Vendor] / interviews. Also documents a failure: paid UFC creators produced no download spike. |
| F2 | **Faceless brand-account carousels and repurposed clips** | Text-led slideshows or app screens with music, many accounts | Cal AI spun up a dozen-plus branded TikTok accounts in Jan 2025 ([8x.social](https://www.8x.social/en/blog/cal-ai-multi-account)) | [Vendor]. This is the format a no-face engine like ours can produce. |
| F3 | **Calorie-tracker screenshot** | Food → app screen → number reveal | Named by RocketShip HQ as one of three creatives "on repeat" in fitness ([RocketShip HQ](https://www.rocketshiphq.com/?p=5615)) | [Vendor, qualitative] |
| F4 | **Before/after photo** | Two states, one cut | Same source | [Vendor, qualitative]. **Not used here:** we have no real users' photos and will not fake them. |
| F5 | **High-energy workout montage** | Fast cuts to music | Same source | [Vendor, qualitative] |
| F6 | **Creator "follow along"** | Real-time workout the viewer can do | RocketShip HQ's analysis of 800+ fitness creatives names it a top-3 format, 1.8–2.4% CTR ([RocketShip HQ](https://www.rocketshiphq.com/?p=5998)) | [Vendor] |
| F7 | **Time-bound challenge** | "Give me 6 weeks", calendar anchors ("starting January 6") | Ladder, from a teardown of 210+ ads ([Intelligent Artifice](https://www.buzzsprout.com/2459973/episodes/17778937-deconstructing-ladder-s-growth-engine-urgency-fomo-identity)) | [Vendor / podcast] |
| F8 | **Identity archetypes** | "Dad bod to Greek god", gendered creative matched to landing pages | Same teardown | [Vendor / podcast] |
| F9 | **Shareable stat card** | The app's own summary image as the post | Hevy's shareable PR/volume graphics; Meta reports a 42% rise in social shares within eight weeks of Hevy's Stories sharing ([Hevy](https://www.hevyapp.com/features/shareable/), [Meta](https://developers.facebook.com/success-stories/hevy/)) | [Platform case study] |
| F10 | **Myth vs. science** | Common belief → evidence → practical rule | Science-based creators (e.g. Jeff Nippard's myth-busting series) ([BarBend](https://barbend.com/news/jeff-nippard-5-science-backed-tips-for-hypertrophy/)) | [Observed] |
| F11 | **Native-feeling ad** | Vertical, sound-on, hook-first, edited at feed pace even when polished | Superside, 14 examples, Aug 2026 ([Superside](https://www.superside.com/blog/tiktok-ad-creative-examples)); TikTok's own guide | [Platform] + [Vendor] |
| F12 | **Screen-recorded feature walkthrough** | Record the most relevant, unique feature | DemandCurve's TikTok playbook ([DemandCurve](https://www.demandcurve.com/playbooks/tiktok-ads-best-practices)) | [Vendor] |
| F13 | **POV / relatable situation** | "POV: it's Sunday night and 14 clients haven't sent check-ins" | Widespread in coach content | [Observed] |
| F14 | **Problem → reinvention → explainer → proof → CTA** | Classic DR arc | Apptamin's 2019 review of top fitness app ads ([Apptamin](https://www.apptamin.com/blog/video-ad-creatives-fitness)) | [Vendor], old (square format era) |
| F15 | **Spreadsheet / chaos vs. one screen** | Messy current tool → clean product | Coach-software vendors describe the WhatsApp + Sheets breaking point at ~10–20 clients ([QuickCoach](https://www.quickcoach.fit/move-coaching-off-spreadsheets.html), [QuickCoach on WhatsApp](https://www.quickcoach.fit/coaching-clients-on-whatsapp.html)) | [Vendor] pain framing |

### Length

- **[Vendor]** RocketShip HQ: 21–34 s is the ideal length for fitness app install
  ads, from its own data, unpublished.
- **[Platform]** No platform rewards a length; they reward watch-through and
  seconds watched. We default to **18–30 s** and let the analytics move it.

## 5. Facts used in the educational videos

Educational videos are 40% of the plan (`creative-playbook.md` §5), so every
number they state must be defensible. These are the ones used:

| Claim on screen | Source | How it is worded, and why |
|---|---|---|
| Protein above ~1.6 g per kg per day added no further fat-free mass gain in training studies | Morton et al., *Br J Sports Med* 2018; 49 RCTs, 1,863 participants ([PubMed](https://pubmed.ncbi.nlm.nih.gov/28698222/)) | "Around 1.6 g per kg of body weight", "for most people who lift". It's a plateau for one outcome, not a universal requirement. |
| People who estimate what they eat often eat more than they think | Lichtman et al., *NEJM* 1992: a diet-resistant group (n = 10) under-reported intake by 47% ([PubMed](https://pubmed.ncbi.nlm.nih.gov/1454084/)) | Never "you under-eat by 47%". The video says "even people trying hard can be off by a lot" and cites the study. |
| Self-reported training adherence runs high | A 12-week diary vs. accelerometer validation found diaries overstated adherence by ~20% (secondary source) | Used only as "memory is generous", without a number. |

What we deliberately **don't** claim: fat loss rates, "results in X weeks", any
body-change promise. ForgeForm's positioning (PRODUCT.md) is that it shows
what was actually logged; the content follows the same rule.

## 6. The coach market's own words

Every source found for coach pain points was written by a software vendor
(Trainerize, TrueCoach, My PT Hub, QuickCoach, Hubfit). Reddit results did not
surface through search. The recurring claims, with that caveat:

- WhatsApp + spreadsheets work at a small roster and break around 10–20 clients.
- Conversations scatter across WhatsApp, Instagram DMs, email and SMS with no
  record of what was agreed.
- Manual check-ins are the largest admin drain; Sheets doesn't notify a coach of
  a new submission.
- "When a client asks to see last month's progress and you dig through three
  tabs, they notice."
- Vendors themselves concede delivery tools have no client *acquisition*
  features: no content, no DMs, no lead tracking. A gap in what coaches are told,
  not one ForgeForm fills.

These map directly onto ForgeForm features that exist (pre-filled check-ins,
one roster with adherence, chat with history, session review). See
`competitor-analysis.md`.

## 7. Sources

All accessed 28 November 2026.

- TikTok: [Creative best practices](https://ads.tiktok.com/help/article/creative-best-practices) · [SMB Creative Playbook](https://www.tiktok.com/business/library/SMB_Creative_Playbook_External.pdf) · [Creative Codes](https://www.tiktok.com/business/library/Creative_Codes_May_2023.pdf) · [Kantar sound report](https://ads.tiktok.com/business/en-US/blog/kantar-report-how-brands-are-making-noise-and-driving-impact-with-sound-on-tiktok) · [Creative Center](https://ads.tiktok.com/business/creativecenter)
- YouTube: [Content performance](https://support.google.com/youtube/answer/12220281) · [Reach](https://support.google.com/youtube/answer/9314355) · [TechCrunch on the Shorts algorithm](https://techcrunch.com/2023/08/25/youtube-demystifies-the-shorts-algorithm-views-and-answers-other-creator-questions/)
- Instagram: [Social Media Today, Mosseri 2025](https://www.socialmediatoday.com/news/instagram-shares-algorithm-insights-2025/738034/) · [Buffer](https://buffer.com/resources/instagram-algorithms/)
- Studies: [Morton 2018](https://pubmed.ncbi.nlm.nih.gov/28698222/) · [Lichtman 1992](https://pubmed.ncbi.nlm.nih.gov/1454084/) · [Golman et al. 2021](https://www.cmu.edu/dietrich/sds/docs/golman/the-demand-for__and-avoidance-of__information.pdf) · [Frontiers 2024](https://www.frontiersin.org/journals/psychology/articles/10.3389/fpsyg.2024.1374649/full) · [Verizon/Publicis 2019](https://www.3playmedia.com/blog/verizon-media-and-publicis-media-find-viewers-want-captions/)
- Campaigns and teardowns: [Cal AI, Virlo](https://virlo.ai/resources/cal-ai-marketing-strategy) · [Cal AI, FunnelFox](https://blog.funnelfox.com/cal-ai-influencer-marketing/) · [Cal AI, RevenueCat](https://www.revenuecat.com/blog/growth/jake-castillo-cal-ai-sub-club-podcast-2026) · [Cal AI accounts, 8x.social](https://www.8x.social/en/blog/cal-ai-multi-account) · [Ladder teardown](https://www.buzzsprout.com/2459973/episodes/17778937-deconstructing-ladder-s-growth-engine-urgency-fomo-identity) · [Ladder, RevenueCat](https://revenuecat.com/blog/growth/sub-club-podcast-greg-stewart-ladder-fitness-app-growth) · [Hevy shareables](https://www.hevyapp.com/features/shareable/) · [Hevy, Meta case study](https://developers.facebook.com/success-stories/hevy/) · [Hevy growth, The Bridge](https://thebridge.jp/2023/11/fitness-social-app-hevy-surpasses-millions-of-downloads-in-5-months-without-paid-promotion) · [RocketShip HQ fitness formats](https://www.rocketshiphq.com/?p=5998) · [RocketShip HQ creatives on repeat](https://www.rocketshiphq.com/?p=5615) · [Apptamin](https://www.apptamin.com/blog/video-ad-creatives-fitness) · [Superside](https://www.superside.com/blog/tiktok-ad-creative-examples) · [Winning Hunter](https://winninghunter.com/blog/scroll-stopping-hooks-tiktok-ads) · [DemandCurve](https://www.demandcurve.com/playbooks/tiktok-ads-best-practices)
- Coach software: [Trainerize on Reels](https://www.trainerize.com/blog/the-value-of-creating-instagram-reels-for-fitness-services) · [QuickCoach, spreadsheets](https://www.quickcoach.fit/move-coaching-off-spreadsheets.html) · [QuickCoach, WhatsApp](https://www.quickcoach.fit/coaching-clients-on-whatsapp.html) · [Hubfit on Sheets check-ins](https://hubfit.com/blog/6-reasons-why-excel-or-google-sheets-isn-t-ideal-for-fitness-check-ins) · [G2 comparison](https://www.g2.com/compare/abc-trainerize-vs-everfit-vs-truecoach)
