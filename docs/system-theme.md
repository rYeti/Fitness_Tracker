# The theme follows the system until the user chooses (#258)

Four of the agent testers had their phones in dark mode, and ForgeForm stayed
light: only its app bar and navigation bar are dark, and those are charcoal in
both themes. Nothing was broken. The app had been built so: the Settings switch
could say "light" or "dark" and nothing else, the settings row started at
`light`, and `MaterialApp` was handed `ThemeMode.light` or `ThemeMode.dark`,
never `ThemeMode.system`, which Flutter has supported all along.

This document explains the third value that was added, why it is spelled the
way it is on both sides of the API, what a shipped build does when it meets
it, and why users who already have a row were left as they are.

## 1. What was actually wrong

A stored default is a value. Once `theme_mode` held `light` for someone who
had never opened Settings, the app had no way to tell that person apart from
someone who had chosen light on purpose, so it could not follow the system for
the first without overriding the second.

Nothing flagged it because a default is always valid. Every test runs with the
platform brightness set to light, where "follow the system" and "light" draw
the same pixels, and the switch, being a switch, could not even express the
missing state. The fix is to give "nobody chose" a name of its own.

## 2. The value: `system`, the same string everywhere

| Where | Before | After |
| --- | --- | --- |
| Device column (`food_tables.dart`) | `withDefault('light')` | `clientDefault(() => 'system')` |
| Device reader | `== 'dark' ? dark : light`, in three places | `UserSettingsLimits.themeModeOf`, one place; anything it doesn't know is `system` |
| Push body (`UserSettingsLimits.requestBody`) | `dark`, else `light` | `themeModeOf(...).name` |
| Pull (`_pullUserSettings`) | takes `light`/`dark`, leaves anything else out | takes any value `themeModeOf` knows |
| API validation (`UserSettingsRequestDto`) | `^(light\|dark)$` | `^(system\|light\|dark)$` |
| API model default (`UserSettings`) | `"light"` | `"system"` |
| Settings screen | a switch, "Dark mode" | a dropdown: System default, Light mode, Dark mode |

The stored strings are exactly Flutter's `ThemeMode.name`, so the device
parses them with `ThemeMode.values.asNameMap()` and writes them with `.name`.
There is no mapping table to keep in step with the enum, and the wire format is
the enum's own spelling.

`themeModeOf` lives in `UserSettingsLimits`, beside the request body, because
the set of theme values is one of the API's ranges, and that file is where
`docs/mobile-data-usage.md` keeps them. An unknown value reads as `system`,
not `light`: a value this build doesn't recognise is not a choice it can honour,
and following the system is the honest fallback.

### Why a client default, not a SQL one

Changing `withDefault('light')` to `withDefault('system')` would only change the
`CREATE TABLE` of a new install. An install made before keeps `DEFAULT 'light'`
in its schema for good, since SQLite cannot alter a column default without
rebuilding the table. On such a phone, signing out (which deletes the settings
row) and signing up as someone new would insert a row with `light` again. A
`clientDefault` is applied by drift in Dart on every insert, whatever the DDL
says, so no schema version and no table rebuild were needed. The generated
column in `app_database.g.dart` was changed by hand to match what
`build_runner` emits for it (`clientDefault: () => 'system'`), which avoided the
analyzer upgrade that `build_runner` needs on this toolchain
(`docs/trainer-body-measurements.md` §10).

## 3. What a shipped build does with `system`

The settings PUT replaces the whole row and is sent by every build that has
shipped (`docs/adr/0001-settings-goals-travel-as-one-object.md`), so a new
value has to be checked against the old readers before it is sent.

- **A build since schema 46 pulling `system`.** Its pull takes only `light` and
  `dark` and leaves anything else out of the write, so the row keeps the theme
  it had and the other fields still arrive. The write is under
  `AppDatabase.untracked` and marked synced, so it does not dirty the row and
  no push follows. That is the loop `docs/test-phone-findings-2026-10.md` §8.1
  closed, where a pull's own write woke a push that reset the account's theme;
  it stays closed.
- **A build before schema 46.** Its pull never read the theme at all.
- **Any build reading its own row.** Every reader compared with `'dark'`, so
  even a `system` that somehow got stored would show light, never crash.
- **A shipped build pushing.** It sends `light` or `dark`, whatever its row
  holds, and only when its row is dirty, that is, when its user changed a
  setting on that phone. The server takes it over the account's `system`, and
  the new build pulls it. That is the whole-row PUT doing what it does for
  every field; the user can pick System default again.

### The order things reach production

The API must accept `system` before any build sends it. A 400 on the settings
PUT does not lose anything, but the row stays dirty and is retried, and while
it is dirty the pull holds back the server's settings. The API deploys to Cloud
Run on every push to `main`. The web bundle deploys from the same push through
another workflow, so for a few minutes a browser could send `system` to an API
that refuses it; the scheduler retries the row, and the first retry after the
deploy goes through. Phones get the
change only from a Play release, long after.

### The server's default

The API's `UserSettings.ThemeMode` now starts at `"system"`. The one place the
server makes a settings row without the user sending it is a trainer setting
nutrition targets for a client who has never saved settings
(`UserSettingsRepository.SetTrainerTargetsAsync`). With `"light"` there, the
client's phone would pull it into a clean row and be switched to light by
their trainer. It is a C# initializer, not a column default, so it needs no
migration and no model change. The request DTO's default was left at `"light"`:
it applies only to a body without the field, and no build sends one.

## 4. Existing users were left alone

A user who already has a row holds `light` or `dark`. `dark` was certainly a
choice. `light` may have been one, or may be the old default, and nothing
recorded which: the theme is sent on every settings push, so the server has
seen `light` either way, and the row's sync status says only that some field
changed. A migration that turned every `light` into `system` would override the
people who chose light, silently, on any phone whose system is set to dark.
They were left as they are. Anyone who wants the new behaviour picks
System default in Settings.

## 5. Languages

The issue also noted that Spanish and Turkish phones got English. That is the
intended fallback: `resolveAppLocale` (`locale_provider.dart`) walks the
device's preferred languages and, when none is English or German, takes the
first supported locale, which is English. Nothing changed.

## 6. The screen

The switch became a dropdown laid out like Language directly below it, title
above and choice under it, for the reason that row gives: a trailing control
takes its widest item's width first and leaves the title too little at large
text sizes. The items reuse `lightMode` and `darkMode` (now "Light mode" and
"Dark mode", in sentence case like the rest), and two strings are new, `theme`
("Theme", "Design") and `themeSystem` ("System default", "Systemstandard").
`ThemeProvider.toggleTheme` became `setThemeMode`.

## 7. The test

`test/sync/settings_sync_test.dart`, "a theme nobody chose follows the system,
here and on the server", makes a settings row through something other than the
theme setting, pushes it, and checks that the row reads as `ThemeMode.system`
and was sent as `system`; then it pulls `system` into a clean row and checks it
was kept rather than dropped as unknown. Before this change the first assertion
would have read `light`. `user_settings_limits_test.dart` now expects an
unknown stored value to be sent as `system`.

## 8. The lesson

When a field can be "not chosen yet", give that state a value of its own
before anything is stored. A plausible default written into the column becomes
indistinguishable from a decision the moment it is saved, and no later change
can tell the two apart again. And when an enum crosses an API that older builds
also read and write whole, add the value in the order that keeps every reader
safe: the server accepts it first, the old readers already ignore what they
don't know (check that they do), and only then does a build send it.
