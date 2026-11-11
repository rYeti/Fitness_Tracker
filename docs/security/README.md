# Security reviews

## OWASP review, November 2026

- **Report:** `owasp-review-2026-11.html`, published at https://claude.ai/artifact/BzRSCswxDScGvrgE92VuWs (private to the repo owner until shared).
- **Tracking issues, one per severity:** High #187 · Medium #188 · Low #189 · Info #190.
- **Reviewed:** commit `d5c5984`, against the OWASP Top 10 (2021), the API Security Top 10 (2023), MASVS v2, the Top 10 CI/CD Security Risks and ASVS 4.0.3 chapters. Static review only; see the report's "Scope, method and scales" section for what that leaves out.

### Where the findings live

The HTML file is the source of truth. The findings are the JSON inside its
`<script type="application/json" id="data">` block: one object per finding with a stable
`id` (`FF-SEC-001` …), `severity`, `confidence`, `complexity`/`effort`, `category`, `slice`,
`module`, `owasp`, `cwe`, the plain-language write-up, `evidence` (`path` + `line` + `note`),
`fixSteps`, `verify` and `status`. The page renders, filters and exports from that block and
nothing else, so there is no second copy to keep in step.

### Working on a finding

1. In the report, open the finding and use **Copy JSON**; paste it into a new session. It carries
   the repo, commit, report URL and tracking issue with it.
2. Read the doc that owns the area first (CLAUDE.md's list), then fix on a branch and run the
   finding's `verify` step.
3. Tick the finding's box in its severity issue with a link to the PR.

### Updating the report

Edit the finding's object in the JSON block (set `status` to `fixed`, correct a line number, add
a finding with the next free id), then publish the same file again to the same artifact URL
(the Artifact tool's `url` parameter from a new session). A new finding also goes into its
severity issue's checklist. Line numbers refer to commit `d5c5984`; a later fix moves them, so
re-check a cited line before quoting it.
