# Fonts

Self-hosted so the page contacts no third party before consent (`docs/legal-compliance-eu-de.md`).

- `Montserrat-Bold.woff2`, `Montserrat-SemiBold.woff2`: Montserrat by Julieta Ulanovsky et al., SIL Open Font License 1.1.
- `Exo2-Regular.woff2`, `Exo2-Medium.woff2`, `Exo2-SemiBold.woff2`: Exo 2 by Natanael Gama, SIL Open Font License 1.1.

Origin: the app's own copies in `fittnes_tracker/assets/fonts/`, converted to WOFF2 and subset to Latin, Latin-1 (German umlauts and ß), general punctuation, € and the minus sign with `pyftsubset` (fontTools). Add a range to the subset command before using a character outside it.
