# Web delivery, website & releases — spec

Prefix `OPS` · Status: as-built 2026-11-22 · Code: `.github/workflows/{api,deploy,web,android-release}.yml`, `.github/scripts/`, `.github/dependabot.yml`, `FitTracker.Api/Dockerfile`, `fittnes_tracker/{Dockerfile,nginx.conf,web/index.html,web/flutter_bootstrap.js}`, `website/`, `e2e/`, `CHANGELOG.md`, `PLAY_NOTES*.md`

## 1. Purpose
How each surface reaches users: the API on Cloud Run, the web console on Dokploy at
`app.forgeform.de`, the website at `forgeform.de`, and the Android app on Google Play — with the
checks that must pass first.

## 2. Scope
In: build and deploy workflows, the web bundle's build flags and CSP, both nginx configs, the
website, the E2E suite as a release gate, the Android release process, supply-chain rules.
Out: what the CSP protects (`LEGAL`), app behaviour (feature specs).

## 3. Domain model
- Workflows: `api.yml` (build/test API), `deploy.yml` (API → Cloud Run on push to `main`),
  `web.yml` (build/test web bundle on push and PR; on `main` pack the tested bundle into nginx,
  push to GHCR, deploy to Dokploy), `android-release.yml` (`v*` tag or manual → Play internal).
- Versions: `pubspec.yaml` `name+N` — the name is the owner's, `+N` is CI's.

## 4. Requirements

**Web console**
- OPS-R1 The console image SHALL be built from the bundle the E2E suite just tested; the server
  SHALL never build Flutter.
- OPS-R2 The web build SHALL use JS (not `--wasm`) and `--no-web-resources-cdn`; review builds
  point at a local API with `--dart-define=FORGE_API_URL=`.
- OPS-R3 `fittnes_tracker/nginx.conf` SHALL rewrite unknown paths to `/index.html` and send the
  security headers; every header SHALL be set in a `map`, never an `add_header` inside a
  `location`.
- OPS-R4 The CSP SHALL have no `'unsafe-inline'` script; each inline script SHALL be allowed by its
  hash in both the meta tag and the header (upgrading `purchases_flutter` changes one hash);
  deployment hosts live only in the nginx header, whose `connect-src` keeps `blob:`.
- OPS-R5 `e2e/tools/serve-web.mjs` SHALL send nginx's own header, so the browser suite tests the
  production policy; `app-boot.spec.ts` SHALL fail on any request to another host (`LEGAL-R6`) and
  check the manifest icons are served.
- OPS-R6 Neither nginx SHALL write an access log.
- OPS-R7 The GHCR package SHALL be pruned to five versions.
- OPS-R8 `forgefrom.netlify.app` SHALL stay up as a path-keeping redirect (shipped apps link to it).
- OPS-R9 `forgeform.de` SHALL never forward signed-in users; returning users get a Sign in link.
- OPS-R10 The desktop console SHALL be the browser install (PWA); a native download is parked until
  trainers ask.

**Website**
- OPS-R11 The website SHALL be static, self-hosted fonts and images, in English and German, with
  Impressum and privacy links on every page (`LEGAL-R13`), and the cancellation form
  (`LEGAL-R8`).
- OPS-R12 Every claim on the website SHALL map to shipped behaviour; no testimonials, logos or
  usage numbers SHALL be fabricated.

**API**
- OPS-R13 The API SHALL run as `$APP_UID` in its container.
- OPS-R14 Secrets SHALL reach `deploy.yml`'s script only through `env:` and the `secret` helper;
  multi-value settings are passed as indexed keys or base64 (gcloud splits on commas).
- OPS-R15 `WEB_ORIGIN` SHALL be the console's address (`LIC-R15`).

**Supply chain**
- OPS-R16 Every action `uses:` SHALL be pinned to a commit SHA; Dependabot SHALL open security PRs
  only and bump the SHAs.
- OPS-R17 Advisory checks SHALL be a job's last step and SHALL never gate a deploy.
- OPS-R18 The release job SHALL run no third-party action (Play upload via `play-publish.sh`,
  Flutter via `install-flutter.sh`); build daemons SHALL be stopped before publishing.

**Android release**
- OPS-R19 The build number SHALL be CI's: one above the highest `play/*` tag, committed back; `+N`
  SHALL never be hand-edited. A `v*` tag SHALL match the version name.
- OPS-R20 Notes SHALL go under `## Unreleased` in `CHANGELOG.md`, `PLAY_NOTES.md` and
  `PLAY_NOTES.de.md`; publishing renames the heading, and a `## <version>` section SHALL never be
  edited. Each Play section SHALL be ≤500 characters; a missing German section SHALL fail the
  release (preflight).
- OPS-R21 A tag SHALL publish to the internal track only.
- OPS-R22 The bundle SHALL be attached to the run only when Play doesn't have it, for 7 days.
- OPS-R23 An `if: always()` summary SHALL report from earlier steps' `outcome`, never intent.
- OPS-R24 A Play error after "Committing the Edit" may have shipped: check the Console before
  re-running.
- OPS-R25 Gradle SHALL be sized in `~/.gradle/gradle.properties` (3 GB heap, Kotlin 1.5 GB), never
  by editing the project's `-Xmx8G`; the build step has a 45-minute limit; a free-disk step SHALL
  never remove the Android SDK, Java or Flutter.
- OPS-R26 Secrets: `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`, optional
  `PLAY_SERVICE_ACCOUNT_JSON`.

## 5. Invariants
- OPS-I1 A versionCode was reused across three runs and two days of notes went into a published
  section (`docs/android-release.md`).
- OPS-I2 A private package shares the artifact quota; it once failed every workflow
  (`docs/web-hosting-dokploy.md` §7).
- OPS-I3 The summary once said "Published" after a failed build (CLAUDE.md).

## 6. Interfaces
GitHub Actions workflows above; Dokploy apps `app.forgeform.de` and `forgeform.de`; Cloud Run
service; Play Console internal track.

## 7. Non-functional
- Runner: ~7 GB RAM, ~14 GB free disk (private repo).
- Tests: `docs/testing-guidelines.md` — nothing in `tests/` gated on an env var CI doesn't set.

## 8. Acceptance criteria
- Given a missing `PLAY_NOTES.de.md` Unreleased section, preflight fails before install (OPS-R20).
- Given a CSP hash mismatch after a plugin upgrade, `app-boot.spec.ts` fails (OPS-R4, OPS-R5).
- Given a failed Play upload, the bundle is attached and the summary says so (OPS-R22, OPS-R23).

## 9. Open questions
- Q-OPS-1 iOS: no App Store release pipeline exists (`docs/iphone-web-app.md` "while there is no App
  Store app"). Is one planned, and when? (See `Q-PUSH-1`.)
- Q-OPS-2 `PRODUCT.md` lists the website's domain as undecided, but `docs/web-hosting-dokploy.md`
  serves `forgeform.de`. Is `forgeform.de` final?

## 10. Sources
`docs/web-hosting-dokploy.md`, `docs/android-release.md`, `docs/e2e-playwright.md`,
`docs/security-low-findings-infra.md`, `docs/security-medium-findings.md`,
`docs/legal-compliance-eu-de.md`, `docs/website-landing-page.md`, `PRODUCT.md`.
