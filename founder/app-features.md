<!-- 2026-12-17 · read from the code (fittnes_tracker/lib, l10n/intl_en.arb, paywall_screen.dart) and store/LISTING.md -->

# Everything ForgeForm does

Read from the code on 2026-12-17: the trainee app, the Trainer Console, the website and the platform under them.

# Part 1: the app on its own (no coach needed)

Free unless marked **Pro** (€4.89/month or €34.99/year; a coach's paid plan includes it). Android on Google Play and the web; iPhone users use the web app.

## Training
- Workout plans as a **cycle** (split laid out on a calendar for a chosen number of weeks, extendable, reminder before the plan runs out) or **free choice** of workout each day (**Pro**). Free: one plan of your own; **Pro**: unlimited plans, plans up to a year.
- Start today's session with one tap; postpone, skip or rename sessions.
- Log weight and reps set by set with **last time's numbers** shown; set types (normal, warm-up, drop set, failure), left/right side, optional **RPE** (6–10), exercise and workout notes, supersets, swap an exercise mid-workout.
- **Rest timer** that starts after each set (can be switched off).
- **873 built-in exercises** with instructions, in English and German (start/end pictures exist in the code but no release build sets `FORGE_MEDIA_URL`, so installed apps show none: never claim them); own exercises with type (strength, cardio, flexibility, calisthenics) and muscle groups.
- Import: **FitNotes** CSV history, and exercises or workouts from CSV.
- Progress chart per exercise (weight and reps) over 7, 30 or 90 days, free.
- **Pro**: personal bests per exercise (all-time and per plan), and the exercise charts over all time or a custom range.

## Nutrition
- Food diary by meal (breakfast, lunch, dinner, snacks), each with its own total; calorie ring with remaining or over.
- **Barcode scanner** (phones) with Open Food Facts data; **7,140 verified foods** from the German Federal Food Key (BLS); search sortable by protein, calories, carbs or fat; recent foods per meal.
- Custom foods, free and unlimited. Meal templates, including a cooked batch logged by portion (free: 10 of your own, a coach's don't count; **Pro**: unlimited).
- Calorie goal set by you, or worked out from age, height, activity and goal at sign-up.
- **Pro**: vitamins and minerals (fibre, sugar, saturated fat, salt, 10 vitamins, 5 minerals) and your own tracked nutrients; **adaptive calorie target** estimated from 2+ weeks of your own weight and food logs.

## Weight and body
- Weight log with **starting weight, goal weight, progress to goal** and a **trend chart**, on the dashboard as well.
- Progress photos, private to you (and your coach, if you have one).
- **Pro**: body measurements (waist, hips, chest, upper arm, thigh, body fat) with charts; **weight & calorie correlation** chart.

## Progress
- Calorie average, days on target and calorie curve; workout frequency; current and longest streak (a rest day doesn't break it).
- Free: up to 90 days of history (7/30/90). **Pro**: all-time and custom ranges.

## Your data
- Offline-first: saved on the phone, synced when online; database encrypted on the device; hosted in Frankfurt.
- Export workouts, weight, body measurements and nutrition as CSV, or everything as JSON. Restore from the server on a new device.
- English and German, light and dark theme.

## With a coach (same app)
Join with an invite code or link. The coach sees what you log, sets your calorie and macro targets (separate rest-day targets possible), gives you your programme, pins nutrients to track, sends demo videos and a pre-filled weekly check-in; end-to-end encrypted chat with attachments. A coach on a paid plan includes Pro for you.

# Part 2: the Trainer Console (for personal trainers)

A browser workspace at `app.forgeform.de` (also reachable from the app's settings on a phone). A trainer is also a normal ForgeForm user and can switch to "My training" without signing out.

- **Dashboard**: roster as grid or table with programme, 28-day adherence and last session; KPIs for active clients, average adherence, sessions this week, check-ins to review.
- **Invite clients** with a code or a link that works in messengers (opens the app on Android, the web app elsewhere).
- **Client detail**: attendance by week, weight trend, nutrition, progress photos, body measurements (shown when the client has Pro), check-in card.
- **Messages**: end-to-end encrypted chat with photos, videos, voice notes, audio files and documents; key verification codes; profile pictures.
- **Workout Builder**: create and edit a client's workouts day by day with per-set tables; the trainer's own exercises are copied to the client.
- **Programme library**: build a programme once and assign independent copies to many clients; schedule as a cycle (weeks from a start date, extendable) or free choice; warning before a client's plan runs out.
- **Session Review**: what the client actually logged per session (sets, reps, weight, RPE, notes); completed, partial, missed or skipped.
- **Nutrition**: daily intake, calorie ring and 7-day trend per client; meals with every food; set calorie and macro targets (separate rest-day targets possible); pin vitamins and minerals to watch (Pro clients); a meal template library to send meals to clients.
- **Weekly check-in**: pick a day and a macro; the check-in arrives filled in (sessions done, average calories vs target, days on target, weight change) plus the trainer's own questions (rating 1–5, yes/no or text; a standard set or per client); inbox with review queue; reminders to the client.
- **Exercise demo videos** (paid plans): the trainer's own video and coaching cues per exercise, shown to all their clients.
- **Live updates**: the console refreshes when a client logs something.
- **Plans** (Stripe, 14-day trial with a card): Free 3 clients (no Pro), Solo 10 (€59), Pro 30 (€119), Studio 100 (€239) a month; paid plans include ForgeForm Pro for the trainer and every client. Over the limit blocks new invites, never removes clients; a lapsed plan gets 14 days' grace, then read-only, nothing deleted.

# Part 3: website and platform

- **Website `forgeform.de`** in English and German: trainer landing page (the pre-filled check-in, pricing), an `/app` page for iPhone owners (use the web app), Impressum, privacy policy, terms, withdrawal notice, and the "Verträge hier kündigen" cancellation form. No third-party requests before consent, so no cookie banner.
- **Platforms**: Android app on Google Play (English and German listing); the same app in the browser at `app.forgeform.de` for iPhone and desktop users (no barcode torch or Pro purchase in a browser, and no notifications on iPhone); Trainer Console in the browser, installable as a desktop app.
- **Accounts and privacy**: explicit, recorded consent to health-data processing; minimum age 16; email confirmation; password reset by app link; account deletion cancels subscriptions first; data export; API hosted in Frankfurt (Google Cloud europe-west3); device database encrypted; certificate pinning on phones.
- **Notifications**: chat push (written on the device, so message text never passes through Google), sync on a coach's change, plan-ending and check-in reminders.
- **Billing**: Pro through Google Play (RevenueCat), web Pro through Stripe once configured; trainer plans through Stripe with a customer portal.
