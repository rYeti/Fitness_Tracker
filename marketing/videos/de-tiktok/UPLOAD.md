# Uploading the German shorts to TikTok

18 voiced reels, numbered in the order to post them. Each `NN-<id>.mp4` has its
description next to it in `NN-<id>.txt`; paste that text as the caption. The
silent versions are in `../de/` if you'd rather post one of those.

## Once, before the first upload

1. **Business account.** In the TikTok app: Profile → ☰ → Settings and privacy →
   Account → *Switch to Business Account*. You get analytics and a link in the
   bio. A business account can only add music from TikTok's Commercial Music
   Library, which doesn't matter here: every video brings its own sound (voice,
   effects and our licensed Eleven Music track).
2. **Bio link.** Edit profile → *Website*: `https://forgeform.de`. Every caption
   says "Link in Bio". If TikTok doesn't offer the field yet, write
   `forgeform.de` in the bio text.
3. **Keep the music licence on file.** The three tracks were generated on your
   ElevenLabs Starter plan ("Kommerzielle Lizenz für Sprache und Musik"). If
   TikTok ever flags a sound, that plan and `marketing/src/audio/music-library.json`
   are your proof.

## Every video

Easiest on a computer: **TikTok Studio** (tiktok.com → Upload). Pasting
captions and scheduling are simpler there than in the app.

1. **Upload** the `.mp4`. Upload the file itself, never a video downloaded from
   another platform (a watermark marks it unoriginal on Instagram and TikTok).
2. **Description:** paste the whole `.txt`.
3. **Cover:** pick a frame from the first second, where the hook text is.
4. **Sound:** add nothing. The video's own audio is posted as original sound.
5. **More options / Show more:**
   - **AI-generated content: on.** The voice is ElevenLabs and the music is
     Eleven Music. TikTok, Instagram and YouTube all require this label for a
     realistic AI voice. The caption's last line "Stimme: KI" says the same.
   - **Content disclosure (Disclose post content): on → "Your brand".** The
     post shows "Commercial content", not "Paid partnership". A "Werbung"
     label isn't needed on ForgeForm's own branded account.
   - Comments: on.
6. **Schedule** for the date in the list below, in the evening, at the same
   time each day (e.g. 19:00). TikTok Studio lets you schedule a few days
   ahead, so schedule in batches.

## Order

About four a week through December, alternating coaches and people training
on their own; the training and protein reels go out in the first week of
January, when interest peaks.

| # | Date | Video | For |
|---|---|---|---|
| 01 | Wed 2 Dec | weihnachtsmarkt | Trainees |
| 02 | Thu 3 Dec | konsole-funktionen | Coaches |
| 03 | Sat 5 Dec | checkin-fragen | Coaches |
| 04 | Mon 7 Dec | hybrid-blindflug | Coaches |
| 05 | Wed 9 Dec | wursttheke | Trainees |
| 06 | Thu 10 Dec | sonntag-checkins | Coaches |
| 07 | Sat 12 Dec | kalorien-fehler | Trainees |
| 08 | Mon 14 Dec | stille-kuendigung | Coaches |
| 09 | Wed 16 Dec | chats-tabellen | Coaches |
| 10 | Thu 17 Dec | protein-snacks | Trainees |
| 11 | Sat 19 Dec | onboarding-schnell | Coaches |
| 12 | Mon 21 Dec | ruhetag-ziele | Coaches |
| 13 | Wed 23 Dec | programm-bibliothek | Coaches |
| 14 | Mon 28 Dec | trainingsrueckblick | Coaches |
| 15 | Fri 1 Jan | app-funktionen | Trainees |
| 16 | Sun 3 Jan | ober-unter-plan | Trainees |
| 17 | Tue 5 Jan | protein-rechnung | Trainees |
| 18 | Thu 7 Jan | progression | Trainees |

## Replies to the two keyword videos

Two videos ask viewers to comment a word. Reply to each such comment yourself
(TikTok has no automatic replies), within a day.

**10 protein-snacks, comment "Liste":**

> Hier ist sie: Skyr 200 g (20 g Protein), Magerquark 200 g (24 g), körniger
> Frischkäse 200 g (24 g), Thunfisch im eigenen Saft 120 g (28 g), Tofu 150 g
> (24 g). Alle unter 200 kcal, Werte aus dem BLS. 💪

**16 ober-unter-plan, comment "Plan":**

> Der ganze Plan 💪
> Mo + Do Oberkörper: Bankdrücken 4 × 6–8, vorgebeugtes Rudern 4 × 8–10,
> Schulterdrücken 3 × 8–10, breiter Latzug 3 × 10–12, Schrägbankdrücken
> 3 × 10–12.
> Di + Fr Unterkörper: Kniebeuge 4 × 5–8, Rumänisches Kreuzheben 3 × 8–10,
> Split-Kniebeuge mit Kurzhanteln 3 × 10 je Bein, Wadenheben im Sitzen
> 3 × 12–15.

The video shows the five main lifts and says the full plan comes by comment;
this reply is that plan (nine exercises, named as the app's library names
them). The sets and reps are a programming suggestion: check them before the
3 January post.

## After posting

- Check each video after 48 hours and after 7 days in TikTok Studio →
  Analytics, and write the numbers into `marketing/analytics/performance.csv`
  (views, average watch time, completion, shares, saves, comments, profile
  visits). `npm run analyze` then compares them.
- What to look at first: the share of viewers who watched past the first two
  seconds (the hook) and the completion rate. A hook that loses most people
  in two seconds is the one to swap for the reel's second hook (`--h2`).
- Same files on Instagram Reels and YouTube Shorts: upload the same `.mp4`
  natively, turn on each platform's AI label, reuse the caption.
