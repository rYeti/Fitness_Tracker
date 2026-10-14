# Fallback fonts, served from our own origin

Flutter's web engine downloads a fallback font from `fonts.gstatic.com` at every
start (Roboto) and again for any glyph the bundled fonts lack. That hands the
visitor's IP address to Google before they have consented to anything
(`docs/legal-compliance-eu-de.md` §4). `flutter_bootstrap.js` points the engine's
`fontFallbackBaseUrl` here instead, and the folder mirrors Google's layout
(`roboto/v32/<file>.woff2`) because the engine appends that path to the base URL.

- `roboto/v32/KFOmCnqEu92Fr1Me4GZLCzYlKw.woff2` — Roboto Regular, Latin subset, the
  one file the engine always asks for. © The Roboto Project Authors, Apache License 2.0.
- A glyph outside the bundled Montserrat/Exo 2 and this file (an emoji, say) is not
  here, so it draws as a box on the web rather than being fetched from Google. To add
  one, copy the exact file the engine requests (the e2e test `contacts no third party`
  and the browser's network log name it) into the same path under this folder.
