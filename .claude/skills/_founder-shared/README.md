# Founder skills (vendored)

The 13 startup-strategy skills beside this folder (`validate-idea`, `product-brief`, `competitor-matrix`, `persona-gen`, `user-interviews`, `mvp-scope`, `pricing-strategy`, `go-to-market`, `landing-page`, `email-sequence`, `pitch-deck`, `fundraise-prep`, `metrics-dashboard`) come from
https://github.com/emotixco/claude-skills-founder at commit `0602cad0520e4d8cb165bb1c779d7010cfbc5b45` (v2.1.4), MIT licensed (`LICENSE`).

Upstream ships them as a plugin (`/founder:<name>`). Here they are project skills, so they are invoked as `/<name>`. Two edits were made for that:

- `${CLAUDE_PLUGIN_ROOT}/shared/conventions.md` → `.claude/skills/_founder-shared/conventions.md` (a project skill has no plugin root).
- `/founder:<name>` → `/<name>`.

The skills save their output to `founder/` at the repository root. To update, re-copy `skills/*/SKILL.md` and `shared/conventions.md` from upstream and reapply the two edits.
