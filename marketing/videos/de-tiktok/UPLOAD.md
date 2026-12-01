# Uploading the German shorts to TikTok

20 voiced reels, numbered in the order to post them. For each video:

| File | What it is |
|---|---|
| `NN-<id>.mp4` | The video |
| `NN-<id>.txt` | The description: paste it as the caption |
| `NN-<id>.kommentar.txt` | Your first comment: post it right after publishing and pin it |

The silent versions are in `../de/` if you'd rather post one of those (they
need no AI label).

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
   are your proof. The stock photos and the demo clip are Pexels
   (`marketing/capture/stock/SOURCES.md`).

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
7. **After it's live:** post the `.kommentar.txt` text as the first comment and
   pin it (long-press the comment → *Pin*). It repeats the video's question,
   which gives people something easy to answer.

## Order and pinned comments

| # | Date | Video | For | Pin this comment |
|---|---|---|---|---|
| 01 | Wed 2 Dec | weihnachtsmarkt | Trainees | Was hättest du geschätzt? Schreib deine Reihenfolge 👇 |
| 02 | Thu 3 Dec | konsole-funktionen | Coaches | Welche Funktion fehlt dir noch? 👇 |
| 03 | Sat 5 Dec | checkin-fragen | Coaches | Welche Frage stellst du jeden Check-in? 👇 |
| 04 | Mon 7 Dec | hybrid-blindflug | Coaches | Wie viele Tage die Woche siehst du deine Kunden wirklich? 👇 |
| 05 | Wed 9 Dec | wursttheke | Trainees | Was liegt bei dir aufs Brot? 👇 |
| 06 | Thu 10 Dec | sonntag-checkins | Coaches | Wie lange sitzt du sonntags an Check-ins? 👇 |
| 07 | Sat 12 Dec | kalorien-fehler | Trainees | Welcher war es bei dir: 1, 2 oder 3? 👇 |
| 08 | Mon 14 Dec | stille-kuendigung | Coaches | Woran merkst du, dass ein Kunde abspringt? 👇 |
| 09 | Wed 16 Dec | chats-tabellen | Coaches | Wie viele Apps nutzt du gerade fürs Coaching? 👇 |
| 10 | Thu 17 Dec | protein-snacks | Trainees | Kommentier LISTE und du bekommst die Einkaufsliste 👇 |
| 11 | Sat 19 Dec | onboarding-schnell | Coaches | Was nervt dich beim Onboarding am meisten? 👇 |
| 12 | Mon 21 Dec | ruhetag-ziele | Coaches | Ein Kalorienziel oder zwei: Wie machst du das? 👇 |
| 13 | Wed 23 Dec | programm-bibliothek | Coaches | Wie viele Pläne baust du jede Woche neu? 👇 |
| 14 | Mon 28 Dec | trainingsrueckblick | Coaches | Woran siehst du, ob ein Kunde Fortschritte macht? 👇 |
| 15 | Wed 30 Dec | fotos-galerie | Coaches | Wo landen die Fotos deiner Kunden gerade? 👇 |
| 16 | Fri 1 Jan | app-funktionen | Trainees | Welche Funktion nutzt du am meisten? 👇 |
| 17 | Sun 3 Jan | ober-unter-plan | Trainees | Kommentier PLAN und du bekommst den ganzen Plan 👇 |
| 18 | Tue 5 Jan | protein-rechnung | Trainees | Quelle: Morton et al. 2018, Meta-Analyse aus 49 Studien. Speicher dir das 👇 |
| 19 | Thu 7 Jan | progression | Trainees | Schick das deinem Trainingspartner 💪 |
| 20 | Sat 9 Jan | demo-videos | Coaches | Welche Übung erklärst du am häufigsten? 👇 |

## Answering comments

Reply within a day; replies early on help a video most. TikTok has no automatic
replies, so these are yours to paste.

### The two keyword videos

**10 protein-snacks, someone comments "Liste":**

> Hier ist sie: Skyr 200 g (20 g Protein), Magerquark 200 g (24 g), körniger
> Frischkäse 200 g (24 g), Thunfisch im eigenen Saft 120 g (28 g), Tofu 150 g
> (24 g). Alle unter 200 kcal, Werte aus dem Bundeslebensmittelschlüssel. 💪

**17 ober-unter-plan, someone comments "Plan":**

> Der ganze Plan 💪
> Mo + Do Oberkörper: Bankdrücken 4 × 6–8, vorgebeugtes Rudern 4 × 8–10,
> Schulterdrücken 3 × 8–10, breiter Latzug 3 × 10–12, Schrägbankdrücken
> 3 × 10–12.
> Di + Fr Unterkörper: Kniebeuge 4 × 5–8, Rumänisches Kreuzheben 3 × 8–10,
> Split-Kniebeuge mit Kurzhanteln 3 × 10 je Bein, Wadenheben im Sitzen
> 3 × 12–15.

The video shows the five main lifts and says the full plan comes by comment;
this reply is that plan. The sets and reps of the four added exercises are a
programming suggestion: check them before 3 January.

### Questions you'll probably get

| Comment | Reply |
|---|---|
| Welche App ist das? | Das ist ForgeForm 🙂 Link in der Bio. |
| Gibt's das fürs iPhone? | Eine App-Store-App gibt es noch nicht. Auf dem iPhone läuft ForgeForm im Browser unter app.forgeform.de. |
| Was kostet das? | Starten kannst du kostenlos. Pro und die Trainer-Tarife findest du auf forgeform.de. |
| Woher sind die Zahlen? (food videos) | Aus dem Bundeslebensmittelschlüssel (BLS 4.0) des Max Rubner-Instituts, genau so, wie die App sie anzeigt. |
| Bratwurst mit Brötchen? (01) | Der Wert ist ohne Brötchen (Rostbratwurst, 100 g). Das Brötchen trägst du in der App einfach dazu ein. |
| Ist das eine KI-Stimme? | Ja, die Stimme ist KI. Die Screens sind echte Aufnahmen aus der App. |
| Ist das DSGVO-konform? / Wo liegen die Daten? | Alles dazu steht in unserer Datenschutzerklärung auf forgeform.de. |
| Gibt's Demo-Videos auch im kostenlosen Tarif? (20) | Demo-Videos gibt es in den bezahlten Trainer-Tarifen. |
| Answers to the pinned question | Like them and reply briefly in your own words; a real reply beats a template here. |

Things never to say in a reply, because they aren't true or can't be proven:
that progress photos or anything but chat is encrypted ("Ende-zu-Ende" is only
true of chat), that data is "in Deutschland gehostet" (not checked for photo
storage), any amount of weight someone will lose, or a user count.

## After posting

- Check each video after 48 hours and after 7 days in TikTok Studio →
  Analytics, and write the numbers into `marketing/analytics/performance.csv`
  (views, average watch time, completion, shares, saves, comments, profile
  visits). `npm run analyze` then compares them.
- What to look at first: the share of viewers who watched past the first two
  seconds (the hook) and the completion rate. A hook that loses most people
  in two seconds is the one to swap for the reel's second hook (`--h2`).
- Same files on Instagram Reels and YouTube Shorts: upload the same `.mp4`
  natively, turn on each platform's AI label, reuse the caption and comment.
