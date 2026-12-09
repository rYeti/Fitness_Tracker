# Website tools

The landing page's screenshots are taken from the real Trainer Console and the
real trainee app, running locally against a seeded API. These scripts rebuild
them. `docs/website-landing-page.md` §3 explains why each step is the way it is.

Everything here is local: a throwaway Postgres database, local signing keys,
demo accounts whose password is in `console.mjs`. None of it is a production
value.

## Recapturing the screenshots

1. **A fresh database.** Postgres on `127.0.0.1:5432`, an empty database named
   `forgeform`, user `postgres` without a password. The seed does not
   de-duplicate, so drop and recreate the database before each run. Delete
   `website/tools/.profiles/` at the same time: the browser profiles hold
   sessions and chat keys for the old accounts.

2. **The API.** `website/tools/run-api.sh` builds the API if needed and runs it
   on `http://127.0.0.1:5080`, allowing the web bundle's origin. Migrations run
   at startup.

3. **The web bundle, pointed at that API** (`docs/e2e-playwright.md`):

   ```sh
   cd fittnes_tracker
   flutter build web --release --no-web-resources-cdn \
     --dart-define=FORGE_API_URL=http://127.0.0.1:5080
   cd ../e2e && node tools/serve-web.mjs --port 4173
   ```

4. **The demo week.** `node website/tools/demo-seed.mjs`. It registers the
   trainer and five clients, logs two weeks for them through the API and has
   three of them submit check-ins. The auth endpoints allow five requests a
   minute, so it waits and retries when refused; a run takes a few minutes.

5. **The conversation.** `node website/tools/chat.mjs`. Lena writes from the
   trainee app and Nina replies from the console, in the browser profiles the
   capture uses next, so the messages can be decrypted there.

6. **The screenshots.** `node website/tools/capture.mjs`. It writes
   `website/assets/shots/<en|de>/<light|dark>/<view>.webp`, 32 files, and takes
   about half an hour.

7. **Look at them,** in both languages and both themes, then check the
   check-in's rings still sit on its figures (`.ring[data-ring]` in
   `site.css`) and that the alt texts in `index.html` still describe what the
   images show. The seed's dates follow the day it runs.

## The link-preview images

`node website/tools/og-image.mjs` writes `website/assets/og/`, the four 1200 × 630
cards the pages name in `og:image`, from the hero headlines and the light
screenshots. Rerun it after recapturing the screenshots or rewording a headline
(the headlines are copied into the script). `docs/web-hosting-dokploy.md` §13.

## The German page

`de/index.html` is generated. After any change to `index.html`:

```sh
cd website && python3 -I tools/make-de.py index.html de/index.html
```

It exits with an error, and names the string, when a sentence in its table is
no longer on the English page. A new English sentence is not in the table at
all, so add its translation there too.
