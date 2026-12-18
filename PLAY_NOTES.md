# Play release notes

The short, user-facing blurb shown on the Google Play store listing for each
release. Newest first.

`CHANGELOG.md` is the full engineering record and has no length limit; this
file is what users actually read, so keep each section to the handful of
changes someone would notice using the app.

Two rules the release workflow enforces:

- The blurb for the next release goes under `## Unreleased`, and publishing
  renames that heading to the version it went out as. A `## <version>` section
  is therefore what those users are reading on the store right now — never edit
  one, and never add to it. A release with nothing under `## Unreleased` fails
  rather than reshipping the last blurb.
- Each section must fit **500 characters** — Play's per-locale limit. Over that
  the release fails rather than being truncated mid-sentence in front of users.

Sections are published verbatim, so write them as plain prose and bullets: no
Markdown links, headings or emphasis, none of which Play renders.

See `docs/android-release.md`.

## Unreleased

- Build or change the cycle of your own plan; switching back from Free choice resumes it.
- Set your own protein, carbs and fat goals. With Premium, separate goals for training and rest days.
- Give a planned set a target weight; the workout offers it.
- Save a logged meal as a template.
- The theme follows your phone until you choose one.
- Your trainer's changes show when you reopen the app; the console's client table fits phones.
- Larger text fits, and Back keeps what you typed.

## 1.0.2+46

- Scrolling the food search is smooth again, however many foods you've saved.
- Chat dates and days now appear in your language.

## 1.0.2+45

- The app opens faster after it has been closed for a while.
- Switching a plan to free choice no longer deletes a workout you had already started and postponed. Sets you logged stay.
- Replacing an exercise during a workout now shows that exercise's previous sets, and asks before discarding sets you've entered.

## 1.0.2+43

- Exercise instructions are now complete in English and German. "Show more" used to stop mid-sentence on most exercises.
- During a workout, your coach's video for an exercise now has a "Demo" button on the exercise card.

## 1.0.2+42

- A workout you trained after skipping it now shows as done on the Gym tab.
- Rest days are recognised whatever they're called, and a workout named "Rest Day" can be started.

## 1.0.2+41

- Changing your email address now asks for your password, and the new address only takes effect once you open the link we send to it.
- Password reset links open only in ForgeForm, or in your browser if the app isn't installed.
- Finished workouts stay on the Gym calendar after you delete or switch a plan.
- Confirm your email: a banner offers a new link if you missed the first.
- Chat now warns when a security code changes and lets you compare codes.
- New: a profile picture your coach sees.

## 1.0.2+40

- Ready for the newest Android phones, which use 16 KB memory pages.

## 1.0.2+39

- Sync now also fetches changes from the server, so a target your coach just set shows up straight away.

## 1.0.2+38

- Your coach can send you an invite link: tap it to open the app with their code already filled in.
- The Premium screen now lists the adaptive calorie target.
- Weekly check-ins can now ask the questions your coach writes: ratings, yes/no and text.

## 1.0.2+37

- Weight progress no longer shows made-up numbers before you set a goal.
- Rest days now sync.
- Food tab: your tracked nutrients now show straight away.
- If your coach sets your plan's schedule, its sessions now show on the right day.
- A plan your trainer gave you now says so. Its schedule is theirs to set, and the free plan limit no longer counts it.
- When your own plan is about to run out, the Gym tab says so and lets you extend it, and you get one reminder a week before.

## 1.0.2+36

- Registration now requires an age of 16.
- Deleting your account also cancels a trainer plan and lists everything it removes.
- Premium screen: clearer buttons, the billing period next to every price, and links to the terms and privacy policy.
- Imprint and privacy links on the sign-in screens.
- The recommended calorie target never goes below 1,200 kcal.

## 1.0.2+35

- Progress charts now show real numbers, and dates no longer overlap.
- Meal templates: tap a food to change its grams instead of removing it and searching again.
- Trainer Console on phones: the bottom bar no longer squeezes seven tabs into one row. Library, Nutrition and Check-ins are now under a new More tab.
- Privacy: asks your consent before processing health data, and before sharing it with a trainer. New Leave trainer in Settings. Changing your password signs out other devices.

## 1.0.2+34

Your trainer can set your calorie and macro targets, rest days too, send meal templates, add exercise demo videos (saved on Wi-Fi) and ask for a weekly check-in. Premium: choose your tracked nutrients; log waist, hips, chest, arm, thigh and body fat. Free: progress photos only you and your trainer see. Trainers: build a programme once, assign it to many clients.

## 1.0.2+33

Trainer Console: on phones, each day of a client's plan opens on its own screen.

Exercises are properly translated into German, and dates, numbers and labels follow your language everywhere, without cut-off text. During a workout, weight and reps fit on one screen. Fixed a new phone resetting your theme and calorie goal, settings that never synced, hard-to-read buttons in dark mode, double-logged foods and sets, and syncing in the web version.

## 1.0.2+32

Opening the app uses much less mobile data: requests share a connection instead of each opening a new one, and the Trainer Console loads once per start instead of twice.

## 1.0.2+31

If your sign-in expires, the app now takes you back to the login screen and stops trying to sync, instead of quietly failing in the background.

Food logging: amounts with a decimal comma (1,5) are read correctly, and an entry too large to save is refused with a message. Foods that could never sync now sync, so the app no longer re-downloads all your data each time you open it.

## 1.0.2+30

The Premium screen's plan names (Annual, Monthly) now follow the app language instead of always showing in English.

Trainer Console: the grid/list switch on the Dashboard now works on phones. The list view shows each client on one compact row.

Which workout plan is set as active now syncs across your devices, instead of staying local to the one you set it on.

## 1.0.2+29

Trainer Console: the Attendance by week chart now lines up on phones. Week labels no longer wrap onto two lines or push their bar out of line.

Sync is more reliable: no more duplicates, edits no longer revert, things you delete stay deleted, and data from your other devices keeps arriving. Workouts you log now reach your coach within seconds instead of hours later, and your coach's changes arrive when you open the app. Deleting a plan keeps the workouts you already trained.

## 1.0.2+28

Your workout's exercise order now syncs and stays put instead of snapping back to the old one next time the app opens.

If you train with a coach, your exercise notes now reach them, as do the RPE, warm-up and left/right side you log per set. Older ones are sent on the next sync.

The Premium screen offers the free trial up front again and shows what the plan costs once it ends.

Fixed sets showing up twice in a workout, and logged sets reaching your coach several times over.

## 1.0.2+27

The personal best shown while you train now covers your whole training plan instead of just the session in front of you. Standing in Upper A, you see the heaviest set you have hit on that exercise anywhere in the block - Upper B and Lower A included - and it still updates live as you type, so you can watch yourself beat it. Workouts that are not part of a plan show your best across every time you have done that workout.

## 1.0.2+26

No changes since the last release. Internal maintenance re-publish.

## 1.0.2+25

Fixed chat opening a thread scrolled to the wrong spot instead of showing your newest messages.

Tap a photo or video in chat to open it full screen, with zoom and pan. Tap a file to open it in whichever app you use for that kind of file — or, if none, you'll now be told instead of nothing happening.

## 1.0.2+24

Premium: personal bests. Each exercise now shows the heaviest set you have ever done for it, plus your best set of the session, and on every card in Progress. Warmups and unfinished sessions never count.

Fixed chat attachments failing to upload, and messages becoming unreadable on a second device.

Vitamins and minerals no longer go missing from foods re-added from Recently Added or in meal templates.

Premium now also unlocks for subscribers whose purchase was not being matched.

## 1.0.2+23

If you don't have a trainer and have Premium, you can now choose which nutrients you track yourself — previously only a trainer could set this for you. If a change can't be saved, the app now tells you why instead of quietly undoing it.

## 1.0.2+22

Fixed the app becoming unavailable on some devices without a microphone or camera. No user-facing changes otherwise.

## 1.0.2+21

You can now send photos, videos, voice notes, audio files and documents in chat, all end-to-end encrypted, with video playing right in the chat on every device. Added vitamin and mineral tracking, with data for thousands of German foods — trainers can pin the nutrients that matter for a client and track them against daily targets. Trainers can also delete a client's whole workout plan, not just one day. Plus fixes to vitamin amounts, workout deletes, and meal templates.

## 1.0.2+20

Fixed a bug where chat messages sent from the Trainer Console could get stuck and never actually reach a client — most noticeably when messaging more than one client, or messaging a client who hadn't opened chat before. Messages should now always get through.

## 1.0.2+18

Fixed a bug where the Trainer Console could still show duplicate or already-deleted exercises and sets in a client's workout. Also made the exercise editor easier to use on a phone screen: the exercise list is no longer pushed off the bottom by other fields, and removing a set no longer occasionally shows the wrong value on a remaining one.

## 1.0.2+17

Trainers can now build and edit your workouts right from the Trainer Console — exercises, sets and reps — and notes your coach leaves on an exercise now show up in your workout screen. Also fixed a bug where the console could show a client duplicate meals, sessions, or exercises.

## 1.0.2+16

Fixed a bug where reinstalling the app or signing in on a new device could
leave gaps in your training and nutrition history: sets logged against an
exercise you had since swapped out of a workout, and meals that once
included a food you later deleted, would not come back. That history now
comes back correctly.

## 1.0.2+15

Your chat messages are now end-to-end encrypted. Messages are scrambled on your
device and can only be read by you and the person you are talking to — not by
our servers, and not by anyone with a copy of the database. Notifications still
show a preview, because your own phone unscrambles it.

There is no backup of your key, so if you reinstall or sign in on a new device,
older messages cannot be unscrambled there.

The food search now shows the foods you eat at that meal first.

## 1.0.2+14

The Trainer Console now opens far faster: it no longer reads a client's whole training history to draw the dashboard, and it loads only the section you are looking at. Your client list appears as soon as it is ready.

## 1.0.2+13

Trainer accounts now open the Trainer Console when you sign in or register,
instead of the tracker's dashboard. Your own training is still there under
"My training".

Trainer Console fixes:

- The Nutrition tab no longer lists every meal twice. Calorie totals are
  unchanged.
- Snacks now show the snack icon and sit between lunch and dinner.

## 1.0.2+12

Trainer Console fixes:

- Session Review no longer lists sessions from plans a client has moved off, or
  exercises that were removed from a workout, and set counts are no longer
  inflated. Adherence figures are correct again.
- The Nutrition tab loads again for every client, and shows the right day for
  clients outside UTC.
- Tap a meal to see every food in it with its own weight, calories and macros.

## 1.0.2+11

Fixes for meal templates:

- Meal Templates no longer crash when you open them.
- Snack templates now appear in the Food tab after you log them.
- Gram portions work again on templates that had been synced.

Templates affected by any of these are repaired automatically the next time
they load — nothing to redo by hand.
