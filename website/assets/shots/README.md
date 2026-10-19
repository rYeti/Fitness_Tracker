# Screenshots

Every image here is a screenshot of the real ForgeForm app, not a mockup.
`website/tools/README.md` has the steps to take them again, and
`docs/website-landing-page.md` §3 explains the choices.

| | |
|---|---|
| Source | The Flutter web build of `fittnes_tracker/` (`flutter build web --release --no-web-resources-cdn`), run against a local API |
| Data | `website/tools/demo-seed.mjs` on an empty database, then `website/tools/chat.mjs`. The trainer, Nina Brandt, and her clients are invented |
| Captured by | `website/tools/capture.mjs`, Chromium at 2x, time zone `Europe/Berlin` |
| Captured on | 16 October 2026; the seed's dates are relative to that day |
| Languages | `en/` with the browser locale `en-GB`, `de/` with `de-DE` |
| Themes | `light/` and `dark/`, set with the app's own Dark Mode switch on each device |
| Format | WebP; crops as listed in `CROPS` in `capture.mjs` |

| File | Screen | Account | Viewport (CSS px) |
|---|---|---|---|
| `checkin.webp` | Client Detail, Lena Hoffmann's weekly check-in | Nina | 720 × 980 |
| `client-trends.webp` | Client Detail, adherence, weight and weight trend | Nina | 720 × 980, scrolled |
| `dashboard.webp` | Console dashboard | Nina | 1280 × 800 |
| `session-review.webp` | Session Review, Upper A on 10 Oct | Nina | 1280 × 800 |
| `nutrition.webp` | Nutrition, Lena's day | Nina | 1280 × 800 |
| `chat.webp` | Messages, the thread with Lena | Nina | 1280 × 800 |
| `programmes.webp` | Programme library, Upper / Lower, 4 days | Nina | 1280 × 800 |
| `client-app.webp` | Trainee app dashboard, the calorie card | Lena | 390 × 844 |

The example data is in English in both languages: the German screenshots show
the German app with Lena's English note and chat messages.
