# Retention framework: production rules

The research in `research.md` turned into rules a video either passes or
fails. `marketing/scripts/qa.mjs` checks the mechanical ones against every
video's config before render; the rest are the human QA checklist in
`creative-playbook.md` §6. Each rule names the evidence it comes from.

## The timeline every video is cut to

```
 0.0s        0.5s          3s                    ~70–85%            end
  │ FRAME ONE │  HOOK LANDS  │   BODY: one beat     │  PAYOFF lands     │ CTA / loop
  │ already   │  question or │   every 1.5–3 s,     │  the number, the  │ ≤ 3 s, or the
  │ moving,   │  claim fully │   each beat adds a   │  reveal, the      │ last frame
  │ text on   │  readable    │   fact or a visual   │  answer           │ leads into the
  │ screen    │              │   change             │                   │ first
```

## Rules

### Opening (0–3 s)

| # | Rule | Why | Checked by |
|---|---|---|---|
| O1 | Frame 0 already has the hook text and motion. No logo, no fade from black, no title card. | TikTok: proposition in the first 3 s [Platform]; ~70% of long-running ads had a caption in frame one [Vendor] | `qa.mjs`: the first scene is a hook scene and starts at frame 0 |
| O2 | The hook is readable in ≤ 1.5 s: at most 9 words, one line of emphasis. | 5–10 words/s ceiling [Platform] | `qa.mjs`: hook word count |
| O3 | The hook opens one specific question or makes one specific claim; never "Hey guys" or "In this video". | Information gap must be modest and concrete [Study] | Human |
| O4 | Something real from the app is on screen by 3 s in product videos. | Cal AI: product demonstrable in < 3 s [Vendor]; native app demos [Vendor] | `qa.mjs`: an app scene starts before frame 90 when `format` is a product format |

### Body

| # | Rule | Why | Checked by |
|---|---|---|---|
| B1 | Visual change every 1.5–3 s: cut, push-in, number tick, new caption. No still frame over 3 s. | Attention is spent on change [Observed] | `qa.mjs`: no scene longer than 4.5 s without internal motion (every scene component animates its content) |
| B2 | One idea per screen. When a screenshot is up, the text points at one thing in it. | Cognitive load [Observed] | Human |
| B3 | Caption pace ≤ 3 words/s averaged over a scene; ≤ 10 words on screen at once. | 5–10 words/s is the *ceiling* while also watching UI [Platform] | `qa.mjs`: words per scene vs. duration |
| B4 | Every screenshot is genuine and unedited; zooms and crops only. | PRODUCT.md principle 1; trust | Human, against `screenshots/INVENTORY.md` |
| B6 | It looks like a post: captures full-screen, platform-style text boxes, hard cuts, no mockups or designed backgrounds. | Viewers swipe what looks like an ad [Observed]; owner's review | Built into the components (`creative-playbook.md` §3) |
| B5 | Text sits inside the safe zone: 150 px clear at top, 380 px at bottom, 120 px on the right (platform UI). | Platform overlays cover captions | Components lay out inside `SAFE` (`src/theme.ts`) |

### Payoff and end

| # | Rule | Why | Checked by |
|---|---|---|---|
| P1 | The question opened in the hook is answered on screen before the CTA. | A gap that never closes is clickbait [Study] | Human |
| P2 | Payoff at 70–85% of runtime; the closing line after it, ≤ 3 s. | The swipe after an ending must not cut off the payoff [Observed] | `qa.mjs`: CTA scene ≤ 3.5 s and last |
| P3 | No outro, no logo end card, no store chip. The closing line is the account talking (a question, a save or send prompt); the link and store go in the upload description. | An ad-looking ending is swiped and earns no follow (owner's review, 28 Nov 2026); watch-through counts [Platform] | `qa.mjs` refuses store wording in the closing line and a German video without `post` |
| P4 | Loop videos end on a frame that leads into frame 0. | Replays add watch time [Observed] | Human |

### Sound

| # | Rule | Why | Checked by |
|---|---|---|---|
| S1 | Works muted: the story is in the text. | 69% watch muted in public [Study] | Human, watching muted |
| S2 | Better with sound: a beat under every video, hits on cuts and number reveals. | 88% say sound is essential on TikTok [Platform-commissioned] | Each video has a `music` track; SFX on reveals |
| S3 | On TikTok and Reels, the platform's trending audio can replace ours at upload. Ours is royalty-free, generated in `scripts/make-audio.mjs`. | Native sound [Platform] | — |

### Honesty

| # | Rule | Why |
|---|---|---|
| H1 | No fabricated testimonials, users, counts, reviews or results. | PRODUCT.md "Evidence on hand"; `founder/facts.md` |
| H2 | No transformation or weight-loss promise. | We can't show one we didn't see |
| H3 | A number on screen is either from the captured app (the seeded demo account: say "demo data" in the caption where it could be read as a real result) or from a cited study. | Trust; EU consumer law on misleading claims |
| H4 | Premium features are named as Pro where they appear. | `store/LISTING.md` practice |

## Pacing is not always fast

Fast cuts suit the montage and the feature showcase. They wreck the
educational video, where the viewer has to read a number and understand it.
Three tempos are defined in `src/theme.ts` and chosen per video:

| Tempo | Beat | Used for |
|---|---|---|
| `punchy` | ~1.5 s | Feature montage, brand |
| `steady` | ~2.5 s | Product demos, problem → solution |
| `calm` | ~3.5 s | Education, myth vs. science |
