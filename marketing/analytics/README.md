# Performance tracking

No social account is connected to this repo, so nothing is fetched: numbers are
copied from TikTok Studio, Instagram Insights and YouTube Studio into
`performance.csv` by hand (or pasted from their CSV exports into these columns).
`npm run analyze` then reads them. Until there are rows, it says so; until a
group has 3 posts with 1,000+ views, it says "not enough data" instead of naming
a winner (`creative-playbook.md` §7).

## `performance.csv`: one row per post per measurement

Measure each post twice, at **48 hours** and **7 days**; the analyser keeps the
latest measurement of each post.

| Column | Where it comes from |
|---|---|
| `video_id` | `de-<id>` or `en-<id>` as in `out/videos/` (e.g. `de-checkin-autofill`) |
| `hook_variant` | 1, 2 or 3: which hook of the config (2 and 3 are the `--h2`/`--h3` renders) |
| `platform` | `tiktok`, `instagram`, `youtube` |
| `published_at`, `measured_at` | `YYYY-MM-DD` |
| `duration_s`, `audience`, `category`, `style` | From the config (`npm run qa` prints them) |
| `views` | Platform views |
| `viewed_vs_swiped_pct` | Shorts: "Viewed (vs. swiped away)". TikTok: 3-second views ÷ views × 100. Reels: leave empty unless you have a 3-second figure |
| `avg_watch_s` | Average watch time / view duration |
| `avg_pct_viewed` | Shorts: average percentage viewed. Others: avg_watch_s ÷ duration_s × 100 |
| `completion_pct` | TikTok: "watched full video". Others: from retention graph at the end |
| `rewatches` | Where shown; else empty |
| `likes`, `comments`, `shares`, `saves` | Shares on Instagram are **sends** (DM shares), the strongest signal for new reach |
| `profile_visits`, `link_clicks` | Profile/channel visits, bio-link clicks |
| `installs`, `signups` | See attribution below |
| `notes` | Anything that explains an outlier (boosted, posted at 3 am, trending sound used) |

Empty means unknown, never zero.

## Attribution: installs and sign-ups

Platforms don't report app installs for organic posts. Two cheap ways to get a
signal, without adding any tracker to the app or the website (which would need
consent under `docs/legal-compliance-eu-de.md`):

- **Google Play campaign links.** Use a different `utm_source`/`utm_campaign` in
  each platform's bio link
  (`https://play.google.com/store/apps/details?id=com.forgeform.app&referrer=utm_source%3Dtiktok%26utm_campaign%3Dde-organic`);
  Play Console's acquisition report counts installs per campaign.
- **Trainer sign-ups by day.** For trainer videos, compare daily trainer
  registrations (the API's `TrainerLicences` rows) against posting days. It's a
  correlation, so write it in `notes`, not in `signups`, unless a link was used.

## `swipe-file.csv`: competitor and inspiration log

The research step this session couldn't do (`docs/marketing/research.md` §0):
log high-performing videos from TikTok's Creative Center and the feeds, one row
each, with what you observed. Only facts you can see go in; "why it works" is
your hypothesis and says so.

## `example-performance.csv`

Made-up rows, prefixed `EXAMPLE-`, to show the format and to try the analyser:
`node analytics/analyze.mjs analytics/example-performance.csv`. Never copy them
into `performance.csv`.
