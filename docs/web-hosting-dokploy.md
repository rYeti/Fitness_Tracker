# Hosting the website and the web console on Dokploy

Until November 2026 ForgeForm had two static things to serve and only one of them
had a home. The marketing website in `website/` was on Netlify at
`forgefrom.netlify.app`. The web build of the app, which is how trainers reach the
Trainer Console, had no host at all: `web.yml` built it, tested it, uploaded it as
an artifact and stopped, with a comment saying the host wasn't chosen yet. Then
the domain `forgeform.de` was bought, and the decision was to serve both from a
server running [Dokploy](https://dokploy.com), a self-hosted platform that runs
Docker containers behind a Traefik proxy and fetches their certificates.

This document explains how the two sites are served now, why each piece is where
it is, and the four ways the move could have failed without a compiler, a test
or a browser saying anything.

## 1. The shape

One server, two Dokploy applications, one domain:

| Address | Dokploy app | Image built by | From |
|---|---|---|---|
| `forgeform.de` | `website` | Dokploy, from the repo | `website/Dockerfile` + `website/nginx.conf` |
| `www.forgeform.de` | same app | — | redirected to `forgeform.de` by `website/nginx.conf` |
| `app.forgeform.de` | `console` | GitHub Actions (`web.yml`) | `fittnes_tracker/Dockerfile` + `fittnes_tracker/nginx.conf`, pulled from GHCR |
| `forgefrom.netlify.app` | (stays on Netlify) | — | one redirect rule, see §5 |

The API is not part of this. It stays on Cloud Run, at its `run.app` address,
because every phone already in use has that address compiled in
(`server_config.dart:25-28`).

The two sites are separate applications on separate subdomains because they want
opposite things. The website's security policy refuses every script it didn't
ship and every outgoing request (`connect-src 'none'`); the Flutter bundle needs
WebAssembly and has to call the API. The website must answer a missing page with
a 404; the console must answer *every* unknown path with `index.html`, or a
refresh on a deep link breaks. One nginx `server` can't be both without one of
them being wrong.

## 2. Why the console image is built in CI, not on the server

`fittnes_tracker/Dockerfile` used to compile the app itself: a Flutter SDK image
as the first stage, `flutter build web`, then nginx. Nothing deployed it, so
nothing was wrong with it yet. Pointing Dokploy at it would have been the
shortest path to a running console, and it would have cost two things.

The first is that what goes live would not be what was tested. `web.yml` builds
the bundle once, runs the unit tests and then the Playwright suite against that
exact `build/web` (`e2e/tools/serve-web.mjs:30`). A Dokploy build triggered by the
same push compiles a second bundle, on another machine, whether or not the
suite passed. The two are *probably* identical. "Probably" is the word this repo's
docs keep finding behind its bugs.

The second is the server. A Flutter web build wants the SDK (a multi-gigabyte
image) and a few gigabytes of RAM for `dart2js`. On a small VPS that is minutes
of a saturated CPU, on the same machine that is serving the website and the
console while it happens.

So the image is now three lines (`fittnes_tracker/Dockerfile`): nginx, the
already-built `build/web`, and the config. `.dockerignore` lets nothing else in.
`web.yml`, on pushes to `main` and only after every test has passed, builds that
image from the bundle it just tested, pushes it to GHCR as `latest` and as the
commit's sha, and calls Dokploy's API to redeploy the `console` app, which pulls
`latest`. If the three Dokploy settings (below) are missing, the step warns and
the image still lands on GHCR, the same pattern the Android release uses for its
optional Play service account.

The website is the opposite case: no build step, a few hundred kilobytes of
files. Dokploy builds `website/Dockerfile` itself, straight from the repo, in
seconds. Moving that into CI would add machinery for nothing.

## 3. Netlify's files mean nothing to nginx

The website's security headers lived in `website/_headers`: the Content Security
Policy, `nosniff`, the referrer and permissions policies, and a year's caching on
the fonts. That file is a Netlify feature. Any other server either ignores it or,
worse, serves it as a downloadable file. Copying the folder into an nginx image
would have produced a site that looks exactly the same and sends none of those
headers.

That is the failure worth naming, because nothing reports it. The pages render.
The meta-tag CSP inside each page still works for scripts and styles, so even a
browser console stays quiet. What disappears is `frame-ancestors 'none'`, which
browsers ignore in a meta tag (`docs/website-landing-page.md` explains why it was
a header in the first place), so the site could be framed by anyone, and the
font caching, which nobody would notice for a year. A configuration file that
belongs to one host fails *silently* on another, because "not understood" and
"not present" look the same from the outside.

So every rule moved into `website/nginx.conf`, and `_headers` is deleted rather
than left behind as a file that looks like it does something. Two nginx details
decide whether those rules actually reach the browser:

- **`add_header` inside a `location` drops every `add_header` from the server
  block.** It is the trap `fittnes_tracker/nginx.conf` already documents, and the
  reason both configs choose `Cache-Control` through a `map` and have no
  `add_header` in any location. A font rule written as its own location with its
  own header would have stripped the CSP from exactly the font files.
- **Netlify's "pretty URLs" are not a web-server default.** The app links to
  `/impressum`, but the file is `impressum.html`. `try_files $uri $uri.html $uri/
  =404` serves it the way Netlify did, and still returns a real 404 for a page
  that doesn't exist. The app also links to `/privacy-policy`, while the page is
  `privacy.html`; one `rewrite` covers it.

`absolute_redirect off` is in both configs for a smaller reason. When someone asks
for `/de` without the slash, nginx redirects to `/de/`, and by default builds that
redirect from what *it* sees: plain HTTP on port 80, because Traefik terminated
TLS in front of it. A relative `Location: /de/` is right whatever the proxy does.

All of this was checked by running both configs under nginx and requesting every
path the app and the site link to; see §8.

## 4. "Keeps no record of your IP" has to be true of the logs

nginx's default log line ends with `$http_x_forwarded_for`. Behind Traefik that
header carries the visitor's real IP address, so the stock image quietly writes
every visitor's IP into the container's log, which Docker keeps. Netlify did the
equivalent in its own logs, and the privacy policy said so.

Both configs now say `access_log off`, and the privacy policy's hosting paragraph
(`website/privacy.html`, `website/de/datenschutz.html`) says the web server keeps
no access log. That sentence is only true of nginx. Traefik, in front of it, can
keep its own access log, and Dokploy's request-monitoring view is built on one.
The operator confirmed in December 2026 that Traefik's access log and Dokploy's
request monitoring are both off on the Octolabs server, and the bracketed note
was removed. Leave them off, or change the paragraph before turning them on.

The paragraph also no longer names Netlify, and it can't yet name the new host:
which company rents the server, where its data centre is, and the data processing
agreement (Art. 28 GDPR) signed with it are the operator's facts, left in brackets.
The processor table in `docs/legal-compliance-eu-de.md` has the same placeholder.
An EU host also removes the US transfer that the Netlify paragraph had to justify.

## 5. The old address has to keep working

Every app build already on a phone links to `forgefrom.netlify.app/impressum`,
`/privacy-policy` and `/terms`. Those links are legal requirements (§5 DDG,
Art. 13 GDPR) and they can't be changed in a build that has shipped.

New builds link to `forgeform.de` (`legal_links.dart:11-14`, the website link in
Settings and on the Welcome screen). The Netlify site stays alive for the old
ones, reduced to one file, `_redirects`, containing:

```
/* https://forgeform.de/:splat 301!
```

`:splat` keeps the path, so `/impressum` lands on `forgeform.de/impressum` and
`/privacy-policy` on the rewrite from §3. Delete the Netlify site only once no
build that links there is still in use, which in practice means not soon.

The order of the rollout follows from the same fact. `forgeform.de` must be
serving the legal pages **before** an app build with the new links is released;
otherwise that build's links point at nothing.

## 6. `WEB_ORIGIN` decides where Stripe sends a trainer back

The API allows browser calls only from the origins in `Cors:AllowedOrigins`,
which `deploy.yml` fills from the repository variables `WEB_ORIGIN` and
`WEB_ORIGIN_ALT` (`docs/cors-and-signalr.md`). The same list has a second job
that's easy to miss: Stripe's checkout and billing portal return the trainer to
the **first** entry (`TrainerLicenceService.cs:231-233`). So `WEB_ORIGIN` must be
`https://app.forgeform.de`. Put the console's address anywhere but first and
checkout still works, then drops the trainer on the wrong site afterwards.

## 7. A container registry is storage too

The repository is private, and on GitHub a private package's storage is counted
against the same quota as Actions artifacts. `docs/android-release.md` records
that quota filling up, after which every upload failed and every workflow went
red. Swapping a 26 MB artifact kept 3 days for a 26 MB image version kept forever,
on every push to `main`, would have reproduced it in a few weeks.

`web.yml` therefore prunes the package after each push, keeping the newest five
versions (`actions/delete-package-versions`). Five is enough to roll back by
pointing Dokploy at an older sha tag, and small enough to never matter.

## 8. What was checked, and what wasn't

Checked here, with nginx 1.24 running each config:

| Request | Website | Console |
|---|---|---|
| `/`, `/impressum`, `/privacy-policy`, `/de/`, `/de/impressum`, `/de/datenschutz`, a CSS file | 200 | — |
| `/de` | 301 to relative `/de/` | — |
| `/terms`, `/tools/README.md`, `/nginx.conf` | 404 | — |
| `Host: www.forgeform.de` | 301 to `https://forgeform.de/…` with the path | — |
| A font | `immutable` cache, CSP and `nosniff` still present | — |
| `/`, a deep link, `main.dart.js` | — | 200, `no-cache` |

Not checked: no image was built (no Docker daemon was available), nothing was run
on a real Dokploy server, and the Dokploy API call (`POST /api/application.deploy`
with an `x-api-key` header) follows Dokploy's API documentation without having
been exercised. The first push to `main` after the setup below is the real test.
Watch its last two steps.

Still missing on the site, unchanged by this move: the `/terms` page (and with it
`/terms#withdrawal`), the Impressum's real details, and the hosting provider in
the privacy policy. The trainer invite link still points at the API's `run.app`
address (`invite_client_sheet.dart:284`), which works and could later move to
`forgeform.de/join/…` behind a proxy rule.

## 9. Setting it up, once

1. **Server.** Rent a VPS from an EU provider and sign its data processing
   agreement. Install Dokploy. Give the panel its own name (for example
   `deploy.forgeform.de`) with HTTPS, then close the port the panel starts on;
   turn on two-factor sign-in. Let the firewall allow only 22, 80 and 443.
2. **DNS.** A (and AAAA) records for `forgeform.de`, `www`, `app` and the panel's
   name, all pointing at the server.
3. **`website` app.** Source: this GitHub repository, branch `main`, build path
   `/website`, build type Dockerfile with **Docker File** `Dockerfile` and
   **Docker Context Path** `website`. Dokploy reads the Dockerfile path relative to
   the build path but the context path relative to the repository root, so a
   context of `.` hands Docker the whole repository: `COPY .` would publish all of
   it, and only the missing `nginx.conf` (it is in `website/`) stopped the first
   build. Domains: `forgeform.de` and
   `www.forgeform.de`, HTTPS on, container port 80. Auto-deploy on push, limited
   to `website/**` if your Dokploy version offers watch paths.
4. **`console` app.** Source: Docker image
   `ghcr.io/ryeti/forgeform-console:latest`. The package is private, so add GHCR
   as a registry in Dokploy with a GitHub token that has only `read:packages`.
   Domain: `app.forgeform.de`, HTTPS on, port 80. Copy the app's id.
5. **GitHub settings.** Variables: `DOKPLOY_URL` (the panel's address),
   `DOKPLOY_CONSOLE_APP_ID`, and `WEB_ORIGIN=https://app.forgeform.de`. Secret:
   `DOKPLOY_API_KEY` (created in Dokploy's profile settings). After the first
   image push, check the package's settings on GitHub and make sure this
   repository has write access to it, which the prune step needs.
6. **Redeploy the API** (`deploy.yml`) so the new `WEB_ORIGIN` reaches CORS.
7. **Netlify.** Replace the old site's content with the one-line `_redirects`
   from §5.
8. **Only then** release an app build carrying the new links.

## 10. The lesson

Moving hosts looks like moving files, and the files are the easy part. What moves
with difficulty is everything the old host did *without being asked*: Netlify sent
headers from a file only it reads, resolved `/impressum` to `impressum.html`, wrote
logs the privacy policy described, and was the address shipped apps link to.
None of that is in the HTML, so none of it is copied with the HTML, and every one
of them fails as an absence: a header not sent, a log line not wanted, a link
that 404s on a phone nobody is testing.

The way to catch an absence is to list what the old host did before turning it
off, and then ask the new one for each item by name, as §8 does.

## 11. Why `forgeform.de` doesn't forward signed-in users to the app

The obvious wish once both sites were live: someone who already has an account
types `forgeform.de` and lands in the console. The site can't know they have
one. The app keeps its session in the browser storage of `app.forgeform.de`, and
a browser never shows one origin's storage to another, so the website, a
different origin, sees nothing. The website is also built to run no tracking
script and set no cookie, and its privacy policy says so.

Making it work would take a marker cookie the app sets for the whole of
`forgeform.de` after sign-in, read by the website's nginx to forward `/`. It was
rejected for two reasons. A cookie that only saves a click is probably not
"strictly necessary" under §25 TDDDG, so it would need consent, and the privacy
policy would stop being true. And a signed-in trainer who wants the pricing or
the Impressum would be bounced away from it.

What was built instead is a **Sign in** link in the landing pages' header
(`website/index.html`, `website/de/index.html`). Unlike the section links, it is
shown at every width, because a returning trainer on a phone needs it too. At
360 px the German "Anmelden", the language switch and the logo's name don't fit
in one row (the name pushed the link 13 px into the side margin), so under 400 px
the logo shows only its icon (`.brand__name` in `site.css`), with the link's
`aria-label` still naming it. Returning users who want no website at all
bookmark `app.forgeform.de`.

The same check found that every "Invite your first client" button linked to
`app.forgeform.com`, a domain ForgeForm doesn't own. A wrong domain in a link is
invisible until someone clicks it: the page renders and nothing tests where an
`href` points. The landing page was written before the domain was bought, with
a guess.

## 12. The console as a desktop app, and why there is no download yet

The question was whether to offer a desktop app. The cheapest real one already
existed: Chrome and Edge install any site with a web manifest as an app with its
own window and a taskbar icon, and it is always the version `web.yml` last
deployed. `fittnes_tracker/web/manifest.json` was there from the start. What it
named was not: its four icons (`web/icons/Icon-192.png`, `-512`, and the two
maskable ones) had never been committed, and `web/favicon.png` was still
Flutter's logo. Every request for an icon answered 404.

Nothing reported it, for three reasons worth knowing. The web build copies `web/`
as it is and doesn't check what the manifest points at. The browser doesn't
refuse: current Chrome installs a site with broken icons and draws a stand-in,
so the install "works" and only looks wrong (Chromium's own installability check
returned no errors with and without the icons, which is why this section doesn't
claim the install was blocked). And the E2E suite asserted the hosting contract,
deep links and asset 404s, but never asked for an icon.

The icons are now generated from `assets/icon/app_icon.png`, the same source
`flutter_launcher_icons.yaml` uses for Android and Windows: the plain ones are the
rounded tile with transparent corners; the maskable ones fill the square with the
tile's own colour and keep the artwork inside the central circle Android may crop
to. The manifest also lost `"orientation": "portrait-primary"`, a phone setting
that has no business on a console window. `app-boot.spec.ts` now reads the
manifest and fails on any icon that isn't served as an image; with the icons
removed it fails on `Icon-192.png` with a 404. The website's FAQ ("Do I need to
install anything?") says where Install is.

**A native download is parked, not rejected.** If trainers ask for one, the
free route on Windows is the Microsoft Store: Microsoft signs the MSIX packages it
distributes (so no "unknown publisher" warning), updates them itself, and allows
non-game apps their own payments, so Stripe-billed licences would stay as they
are. Individual developer registration was reported free in 2025; check Partner
Center before planning on it. Linux needs no signing (AppImage, or Flathub). The
costs that don't show up front: a Windows build job in CI, a test pass of every
plugin on Windows (chat encryption, secure storage, notifications), Store review,
and from then on desktop builds in the field that the API must keep serving, a
burden the always-current web app never has. The macOS app icon is still
Flutter's default (`macos/Runner/Assets.xcassets`); fix it before any Mac build.

**Making the install findable (November 2026).** The question came back as "a
download for trainers that only account holders can get". Gating the download
would protect nothing: the binary carries no secret, and every console endpoint
already checks the caller's licence and Active relationship, so the installer
without an account is a login screen. The browser install already answers it: it
installs the console, which only opens for a signed-in trainer. What was wrong
was that the only mention sat in one FAQ answer, so a trainer looking for "the
desktop app" never read that far. The *From sign-up to first check-in* section of
both language pages now ends in a short block (`aside.desktop`) saying where
Install is. It is copy and CSS only. Chrome's `beforeinstallprompt` banner in the
console was the alternative; it is code in the Flutter shell, works in neither
Safari nor Firefox, and is worth it only if trainers still miss the install.

`tools/make-de.py` had drifted from the German page: two entries still said
"iPhone or Android" after the English page changed, and six strings (the nav's
*The app* and *Sign in*, the hero's *Not a trainer?* link, the footer's *Terms*
and *Cancel contracts here*, and the FAQ's install sentence) had been translated by
hand on the German page only. Each run printed `NOT FOUND` and wrote a German page
with English in it, so nobody ran it and the drift grew. The script now
reproduces `de/index.html` exactly. Check that after any change: run it into a
scratch file and `diff` it against `de/index.html`; any difference other than
your own change is drift.

**When a native download becomes worth building.** The block ends by asking
trainers who want a downloadable app to email the operator, with the subject
*Desktop app request* filled in, so requests are counted by searching for that
subject. A request counts if it names what the browser install doesn't do for
the trainer (a missing capability, or a workplace that blocks installing from
Chrome), not just "a real app". When enough of those arrive, start with the
Microsoft Store route above, a public download with sign-in inside the app. Never
gate the download behind an account: the reasoning in "Making the install findable"
hasn't changed. Once a download exists, take this sentence off the website.

## 13. What search engines are told (December 2026)

The website was well built for a reader and nearly mute to a search engine. The
pages had titles, descriptions, one `<h1>` each and real alt text, and the legal
pages carried `noindex`. What was missing were the signals a crawler reads that
no visitor ever sees, and every one of them fails silently: a browser renders the
page the same with or without them, so nothing in the build, the E2E suite or a
look at the page could have reported the gap.

**The language links were there, and probably ignored.** Each page announced its
other language with `<link rel="alternate" hreflang>`, but with relative URLs
(`href="./"`, `href="de/"`). Google requires those URLs to be fully qualified and
drops the ones that aren't, so as far as a search engine could tell, `/` and
`/de/` were two unrelated pages, and a German searcher could be sent to the
English one. Every indexable page (`index.html`, `de/index.html`, `app.html`,
`de/app.html`) now lists both languages with absolute URLs, plus `x-default`
(the English page, for a searcher in neither language) and a `canonical`. The
canonical matters more than it looks: nginx's `try_files $uri $uri.html` serves
`/app` and `/app.html`, and `/` and `/index.html`, as the same page under two
addresses, and the canonical says which one to rank.

**`de/index.html` is generated, so the head changes went into `make-de.py`.**
Editing the German page by hand would have lasted until the next run of the
script. The table now swaps the canonical, `og:url`, `og:locale`, the share image
and the structured data's name and URL. The old relative-hreflang entry was
replaced, not left beside the new ones, because the script fails on any string
it no longer finds, which is how a stale table is noticed. `de/app.html` is
written by hand, like the legal pages.

**`robots.txt` and `sitemap.xml` didn't exist.** The robots file allows
everything and names the sitemap; the sitemap lists the four indexable pages,
each with its other language. The noindexed legal pages are deliberately left
out and deliberately *not* disallowed in `robots.txt`: a crawler that may not
fetch a page never reads its `noindex`, and can still list the bare URL from
links elsewhere.

**The console asked to be indexed by saying nothing.** `app.forgeform.de` is a
Flutter canvas: to a crawler it is a page titled "ForgeForm" with no text. Left
indexable, it competes with `forgeform.de` for a search for the brand and wins a
listing that shows nothing. `fittnes_tracker/nginx.conf` now sends
`X-Robots-Tag: noindex` on every response, set at server level beside the other
headers (§3: an `add_header` in a `location` would drop them). A header rather
than a robots.txt rule, for the reason above, and rather than a meta tag in
`web/index.html`, because it also covers every file the bundle serves.

**Links shared in a chat showed no picture.** There was no `og:image`. Messengers
and LinkedIn draw a preview from it, and a link with a picture gets the click.
`website/tools/og-image.mjs` composes four 1200 × 630 cards (console and app, in
both languages) from the hero headline and the screenshots already on the page,
in the site's own fonts, into `assets/og/`. They are JPEG because some link
scrapers still skip a WebP. The URL in `og:image` is absolute, because a scraper
reads the tag without a page to resolve it against. Rerun the script after
recapturing the screenshots or rewording a hero headline; nothing else will tell
you the card shows last season's text.

**Structured data says what the product is.** The landing pages carry a small
JSON-LD block: a `SoftwareApplication` in the `BusinessApplication` category,
running on the web, with a free `Offer` and ForgeForm as publisher. Only the free
tier is in it: the paid prices live in Stripe (`docs/trainer-licensing.md`), and
a second copy of them in a script block would drift from the pricing section
without anyone noticing. The page's CSP (`script-src 'self'`) doesn't block it:
a `type="application/ld+json"` block is data, never executed, and Chromium loads
all four pages with no console message. There is no `FAQPage` markup: since 2023
Google shows FAQ results only for government and health sites, so it would be
markup that does nothing.

**The homepage didn't say whose site it was** (December 2026, from a Rampify
scan). The block held only the `SoftwareApplication`, so nothing named the site
or the business. It is now an `@graph` of three nodes: a `WebSite` (Google takes
the name it shows above a result, "ForgeForm" instead of "forgeform.de", from
this node on the homepage), an `Organization` with the logo, and the
`SoftwareApplication` as before, whose publisher now points at the
`Organization` by `@id` instead of repeating it. The German page carries the
same `WebSite` and `Organization` with the root URL, because they describe the
domain, not a language; only the app's name and URL are translated, through the
same `make-de.py` row as before. The `SoftwareApplication` stays even though
Google draws no rich result for it without ratings: it still says what the
product is to anything else that reads the page, AI assistants included.

**The titles named the product, not the search.** Until December 2026 the landing
page's title was "ForgeForm Trainer Console: online coaching for trainers", and the
app page's "ForgeForm app: training and food in one place". Nobody searches for
"Trainer Console" or "Trainer-Konsole": that is the product's name, learnt after
finding it. A title is the strongest on-page signal and the line a searcher reads
in the results, so it now leads with the category a trainer types ("Online coaching
software for personal trainers", "Online-Coaching-Software für Personal Trainer")
and a trainee types ("workout and calorie tracker", "Kalorienzähler und
Trainingstagebuch"), with the brand after the colon as on the legal pages. The H1s
stay as they were: they are written to convert a reader who is already on the page.
The German landing title is in `make-de.py`'s table, like the rest of its head.
The app pages gained the same kind of JSON-LD block as the landing pages, a
`MobileApplication` (Android, `HealthApplication`, free, with the Play listing as
`installUrl`), free for the reason above: Pro is bought inside the app, at a price
the store sets. Neither block earns a rich result on its own (Google draws one for
an app only with ratings or reviews); it tells a crawler, and an answer engine,
what the page is about.

**The website went out uncompressed.** The console's nginx had gzip since
`docs/startup-performance.md`; the website's never did. It now compresses HTML,
CSS, JS, the icon sprite, the sitemap and `robots.txt`, with the same settings.
Page speed is a minor ranking signal, but it costs four lines.

Checked by running both configs under a local nginx: every page and the new
files answer 200, HTML/CSS/SVG come back gzipped, both sites keep their security
headers, and the console sends `X-Robots-Tag`. **Not** checked: how Google reads
any of it. That only shows once the site is registered in Google Search Console
(verify by DNS TXT record, so the pages stay free of third-party requests,
`docs/legal-compliance-eu-de.md`), the sitemap submitted, and a few days passed.
The same for Bing Webmaster Tools.

**Registered 2026-12-17.** `forgeform.de` is a *domain* property in Search
Console (it covers `www.` and `app.` too), verified by a TXT record on `@` at the
registrar, Namecheap, beside the A records that point at Dokploy; removing that
record later un-verifies the property. The sitemap is submitted. That day `/` and
`/de/app` were already on Google, and `/de/` and `/app` were not: indexing was
requested for both. Search Console showed no impressions for the 28 days before
(a domain property reports data from before it was verified, so that zero is
real), and Rampify's backlink snapshot showed no referring domains. The links
listed below are what's missing. Rampify reads Search Console through a
read-only connection. The Play listing's website field points at `/de/app`,
the first link from another site. Bing Webmaster Tools imported the property
from Search Console the same day; Rampify doesn't read Bing, so its index is
checked there.

**What this doesn't do.** These are the signals; they make the pages readable to
a search engine, not wanted by one. A single landing page can rank for roughly
one search. More traffic needs more pages people search for (one per feature, a
comparison with the tools trainers move from, guides), chosen from the queries
Search Console shows, and other sites linking here: the Play Store listing,
software directories, trainers' own sites.

The lesson is the one §10 drew from the move, seen from the other side: what a
page needs from a machine reader is never visible to a human one, so it has to
be listed and checked by name, because no rendering of the page will ever show
it missing.
