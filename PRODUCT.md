# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Stack

Static HTML/CSS for the marketing website: one self-contained folder, no build step, served by nginx on Dokploy at forgeform.de. Fonts and images are self-hosted. The apps themselves are Flutter (mobile, desktop, web) with an ASP.NET Core API; nothing about the website changes that.

## Users

- **Primary, for the website: personal trainers and online coaches** who run a roster of clients and today stitch the week together from messaging apps, spreadsheets and the client's own tracking apps. They evaluate the product on a laptop or phone, usually between sessions or in the evening.
- **Secondary: their clients (trainees)**, who use the ForgeForm app on iPhone or Android to log workouts, meals, weight and check-ins. On the website they matter as the people a trainer will invite.

## Product Purpose

ForgeForm is a fitness tracker for trainees plus the **Trainer Console**, a browser-based workspace where a trainer manages every client: chat, workout and programme building, session review, nutrition targets and monitoring, weekly check-ins, progress photos and measurements. Success for the website is a trainer creating an account and inviting their first client.

## Positioning

The trainer sees what the client actually logged, not what they report later: the client's own app is the data source, so check-ins arrive with sessions, average calories, days on target and weight trend already filled in, and changes appear on the trainer's screen as the client logs them. Paid trainer plans include ForgeForm Pro for every client the trainer coaches.

## Operating Context

- Trainer: desktop or laptop browser (the console is delivered as a web app), also usable on a phone.
- Client: the ForgeForm app on iPhone or Android, in English or German.
- A trainer invites a client with an invite code; the client enters it in the app. Access lasts only while the relationship is active.
- Weekly rhythm: training sessions, meals logged daily, a weekly check-in the trainer reviews.

## Capabilities and Constraints

- Trainer Console features: roster dashboard with KPIs, client detail, end-to-end encrypted chat with photo, video, voice-note and document attachments, workout builder, programme library (build once, assign independent copies), session review (sets, weight, reps, RPE, notes), nutrition targets with separate rest-day targets, a meal template library, weekly pre-filled check-ins with an inbox, progress photos, body measurements, the trainer's own exercise demo videos.
- Plans (prices may change, set in Stripe): Free 3 clients; Solo 10 clients at 59; Pro 30 clients at 119; Studio 200 clients at 239. Currency and billing period not yet stated by the owner (the repo prices in euros). The code currently gives Studio 100 seats; the owner said 200.
- Paid plans include ForgeForm Pro for the trainer and every active client. Free includes no Pro. Paid plans start with a 14-day trial that requires a card. Over the seat limit blocks new invites and never removes clients. A lapsed plan has 14 days of grace, then goes read-only; nothing is deleted.
- Languages: the website ships in English and German, matching the app.
- Legal (EU/Germany, see `docs/legal-compliance-eu-de.md`): the website needs an Impressum (§5 DDG) and a privacy policy linked from every page; the page must not contact a third party (fonts, CDNs, analytics, image hosts) before consent, which is what keeps it free of a cookie banner. Operator name and address for the Impressum are not yet provided.
- Undecided: the website's domain, currency and billing period, the operator's legal identity.

## Brand Commitments

Binding, carried over from the app so the website and console read as one product:
- Name: ForgeForm (product), Trainer Console (the trainer surface).
- Accent: Forge Orange `#FF6B3E`; charcoal `#333`; app neutrals as defined in `CLAUDE.md`'s design tokens. White text on orange uses `ForgeColors.forgeOrangeFill`, never raw `#FF6B3E` (contrast).
- Type: Montserrat (headings, numbers) and Exo 2 (UI and body), self-hosted from `fittnes_tracker/assets/fonts/`.
- App icon: `fittnes_tracker/assets/icon/app_icon.png`.
- Voice: short, direct, trainer-facing. "Assign to client", not consumer-marketing copy.

## Evidence on Hand

- Landing page copy: `founder/landing-page.md`.
- Real product UI exists (Flutter app and console) and can be captured as screenshots from a running build; no screenshots are committed yet.
- **No usage numbers, no testers, no testimonials, no customer logos.** Proof slots stay labeled placeholders; never fabricate any of them.

## Product Principles

1. Show what the product really does; every claim on the website maps to shipped behaviour.
2. The trainer's time is the product: lead with work removed, not features added.
3. Clients' data is the trainer's responsibility; privacy is stated plainly and backed by how the system works.
4. Nothing is ever taken away from a client for something the trainer did (limits block new invites, lapses go read-only).

## Accessibility & Inclusion

WCAG 2.1 AA in both light and dark themes; Forge Orange on light backgrounds is a known contrast risk and is checked. Both languages are first-class: labels must fit in German at 360 px wide without a smaller font. Reduced-motion preferences are honoured. The German market's legal requirements (Impressum, privacy, no pre-consent third-party requests) are part of the definition of done.
