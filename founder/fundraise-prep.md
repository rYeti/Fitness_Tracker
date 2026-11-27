<!-- /fundraise-prep · 2026-11-27 · input: rerun with the current repo (main at 1840bf1) and a second Playwright check of both clients (founder/feature-check.md) -->

# Fundraise prep: ForgeForm

Assumption: you haven't said you want to raise, or how much. This answers "should ForgeForm raise, and when?"
Assumption: a German business. The API runs in Frankfurt and the legal work targets German law. The operator is a Kleinunternehmer for VAT (decided 12 Nov); the legal form for a round is not decided (`docs/legal-compliance-eu-de.md` §3).
Assumption: one founder.

## 1. Readiness

| Dimension | Score | What investors want | The gap |
|---|---|---|---|
| Traction | 1 | Pre-seed: early users and engagement | 0 trainers, 0 store ratings, 0 revenue |
| Team | 2 | Full-time, technical plus commercial | Strong solo builder; marketing reach unknown |
| Market | 3 | Venture-sized | Solo fitness apps are a large market, but dominated by incumbents (YAZIO about 2M weekly users in Germany, [Sensor Tower](https://sensortower.com/blog/2025-q2-unified-top-5-health%20and%20fitness-revenue-de-600af518241bc16eb8dce802)). DACH trainer software is solid but small. The PT count is unknown ([Statista](https://de.statista.com/statistik/daten/studie/664704/umfrage/personal-trainer-in-deutschland-nach-ort-der-dienstleistung)) |
| Product | 4 | Working MVP | Two products shipped and hosted; October's defects fixed and verified in a second browser check (`founder/feature-check.md`). Missing iOS and a public listing; one new blocker (W1: the web app can't keep its data), which is also the iPhone route |
| Unit economics | 2 | Rough CAC and LTV | Margins about 97% (estimate); CAC and retention unknown |
| Story | 3 | 30 seconds that make someone care | "One app for training and nutrition; your coach can join in the same app" is clear, but unproven |

**Verdict: too early.** The two-sided story is the most fundable part: solo users as a free funnel, and trainers as the paying B2B layer that also brings users. But it is unproven on both sides.

Raise only if, by about March 2027:
- 50 activated trainers;
- 15 or more paying trainers;
- 1,000 or more solo users with 30% week-2 logging;
- 50 or more Pro subscribers;
- 30 or more store ratings at 4.4 or higher.

Until then, a bootstrapped path is realistic. Break-even on infrastructure is 2 trainers. A founder salary needs about 39 trainers (`founder/pricing-strategy.md`).

## 2. Round size and terms (if the numbers appear)

- **Amount:** 300,000 to 600,000 EUR (estimate), for 18 months:
  - founder salary;
  - one growth hire (trainer partnerships and store growth);
  - iOS and Health Connect;
  - paid acquisition once retention is known.
- **Instrument:**
  - German angels commonly use a convertible loan (*Wandeldarlehen*): a valuation cap, a discount and interest.
  - General knowledge, not sourced here. Confirm with a German startup lawyer.
- **Valuation:** no recent DACH pre-seed data was checked this session (Not found). Pull a current Dealroom or Carta report first.
- **Runway:** 18 months.
- **Dilution:** commonly cited at 10% to 20% for pre-seed (estimate, not sourced).
- **Check first:** German public founder grants and programmes. Eligibility depends on your situation; not checked.

## 3. Investor targeting

**Profile:**
- pre-seed angels and small funds;
- tickets of 25,000 to 150,000 EUR;
- consumer health and fitness, or vertical SaaS;
- DACH;
- hands-on with consumer growth or the fitness industry.

**Tiers:**

| Tier | Size | Who |
|---|---|---|
| 1 | 10 | Angels who built or ran a fitness app, gym software or a PT business in DACH |
| 2 | 20 | DACH pre-seed funds and angel networks in health, consumer or vertical SaaS |
| 3 | 20 | Regional angel clubs |

**Example funds:** none named. The skill allows only funds I can link to a recent investment at this stage and in this sector, and none were searched this session.

**Where to find them:**
- Crunchbase, Dealroom, OpenVC;
- business-angel networks;
- founders of DACH fitness apps on LinkedIn.

**Warm intros:** ask founding trainers' gyms and certification schools, and founders of tools you use, for one intro each, with a forwardable one-paragraph blurb.

## 4. Materials

| Material | Priority | Status |
|---|---|---|
| Pitch deck | Must | Outline in `founder/pitch-deck.md` |
| One-pager | Must | Not started |
| 24-month model (two revenue lines: licences and Pro) | Should | Not started |
| Data room | Should | Not started |
| Demo (app and console) | Must | Live at `app.forgeform.de`. Demo it on Android or after W1 is fixed: a fresh browser shows an empty app today |
| References (2 to 3 trainers, store reviews) | Nice | None yet |
| Cap table | Must | Waits on the legal form |

## 5. Timeline (only after the numbers)

| Weeks | Work |
|---|---|
| 1 to 2 | Materials, target list of 50, intro requests |
| 3 to 4 | Tier 3 meetings as practice |
| 5 to 6 | Tier 2 |
| 7 to 8 | Tier 1 |
| 9 to 10 | Diligence |
| 11 to 12 | Terms and close |

## 6. Mistakes to avoid

| Mistake | Why | Instead |
|---|---|---|
| Raising before any user | Building feels like progress | Prove both sides first |
| Pitching two products as two markets | It sounds bigger | Pitch one loop: solo users feed trainers, trainers feed users |
| Top-down market numbers | Big and easy | Bottom-up per side, with sources |
| Spending on solo installs before retention | Installs look like growth | Spend only after 30% week-2 logging and 20+ ratings |
| Hiding the iOS gap | It sounds bad | Say it, with a date, and show the web route working |
