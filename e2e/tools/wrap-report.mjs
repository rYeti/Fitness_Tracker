#!/usr/bin/env node
/**
 * Turns a text-wrap run (audit-out/wrap/*.json) into two answers:
 *
 * 1. Which texts wrapped or were cut off, where, in which language and width.
 * 2. How much of the app the run actually saw: for every ARB string, whether it
 *    was rendered at least once. A run that reports no findings and a run that
 *    never reached a screen look the same in (1); (2) is what tells them apart.
 *
 * Strings used only as a tooltip or a screen-reader label are never drawn, so
 * they are counted separately rather than as gaps.
 *
 * Usage: node tools/wrap-report.mjs [--all]   (--all lists every finding,
 * including long body text and ellipsised data, which are hidden by default)
 */
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join, relative } from 'node:path';
import { execSync } from 'node:child_process';

const DIR = 'audit-out/wrap';
const LIB = '../fittnes_tracker/lib';
const ARB = { 'en-US': 'intl_en.arb', 'de-DE': 'intl_de.arb' };
const SHOW_ALL = process.argv.includes('--all');

/** Controls whose label is "button text" in the sense the check is for. */
const CONTROLS = new Set([
  'button', 'fab', 'nav-destination', 'nav-bar', 'nav-rail', 'tab', 'tab-bar',
  'segmented', 'chip', 'menu-item', 'dropdown-item', 'snackbar-action',
]);

const runs = readdirSync(DIR).filter((f) => f.endsWith('.json')).map((f) => JSON.parse(readFileSync(join(DIR, f), 'utf8')));
if (!runs.length) {
  console.error(`no results in ${DIR} — run text-wrap.spec.ts first`);
  process.exit(1);
}

// ---- findings ---------------------------------------------------------------
const findings = new Map();
for (const run of runs) {
  for (const f of run.found) {
    const control = f.controls.filter((c) => CONTROLS.has(c)).at(-1) ?? null;
    const intended = f.clipped && ['ellipsis', 'fade'].includes(f.overflow) && !control;
    if (!SHOW_ALL && (intended || (!control && f.text.length > 40))) continue;
    const key = `${f.text}\u0000${control}`;
    // A control that ellipsises on one line was told to (maxLines: 1): a label
    // holding a client's name can be any length, and cutting it is the fix.
    const verdict = f.wraps ? 'wraps' : control && f.maxLines === 1 && f.overflow === 'ellipsis' ? 'ellipsised (by design)' : 'cut off';
    const entry = findings.get(key) ?? { text: f.text, control, verdict, where: new Set(), screen: f.screen, width: f.width, needs: f.needs };
    entry.where.add(`${run.locale}@${run.width}`);
    findings.set(key, entry);
  }
}
const rows = [...findings.values()].sort((a, b) => (b.control ? 1 : 0) - (a.control ? 1 : 0) || a.text.localeCompare(b.text));

// ---- coverage ---------------------------------------------------------------
const source = execSync(`grep -rn --include=*.dart -E "\\.[a-z][A-Za-z0-9]+" ${LIB}`, {
  encoding: 'utf8', maxBuffer: 64 * 1024 * 1024,
}).split('\n').filter((l) => !l.includes('/l10n/'));

function usages(key) {
  const re = new RegExp(`\\.${key}\\b`);
  return source.filter((l) => re.test(l));
}
const NON_VISUAL = /tooltip:|semanticLabel|semanticsLabel|Semantics\(|label: .*Semantics|excludeSemantics|hintText: null/;

function matcher(value) {
  if (/\{\w+,\s*(plural|select)/.test(value)) {
    // ICU plural/select: count it seen if any branch's literal text was drawn.
    const parts = [...value.matchAll(/\{([^{}]*)\}/g)].map((m) => m[1].replace(/[{}#]/g, '').trim()).filter((p) => p.length >= 3);
    return (texts) => parts.some((p) => texts.some((t) => t.includes(p)));
  }
  if (value.includes('{')) {
    const re = new RegExp(value.replace(/[.*+?^$()|[\]\\]/g, '\\$&').replace(/\{[^}]*\}/g, '[\\s\\S]*'));
    return (texts) => texts.some((t) => re.test(t));
  }
  return (texts) => texts.some((t) => t === value || t.includes(value));
}

const coverage = {};
for (const [locale, file] of Object.entries(ARB)) {
  const arb = JSON.parse(readFileSync(join(LIB, 'l10n', file), 'utf8'));
  const texts = [...new Set(runs.filter((r) => r.locale === locale).flatMap((r) => r.rendered))];
  if (!texts.length) continue;
  const seen = [], unseen = [], nonVisual = [], unused = [];
  for (const [key, value] of Object.entries(arb)) {
    if (key.startsWith('@') || typeof value !== 'string') continue;
    const uses = usages(key);
    if (!uses.length) { unused.push(key); continue; }
    if (matcher(value)(texts)) { seen.push(key); continue; }
    if (uses.every((u) => NON_VISUAL.test(u))) { nonVisual.push(key); continue; }
    unseen.push({ key, value, files: [...new Set(uses.map((u) => relative(LIB, u.split(':')[0])))] });
  }
  coverage[locale] = { seen, unseen, nonVisual, unused };
}

// ---- output -----------------------------------------------------------------
const out = [];
out.push('# Text wrap check', '');
out.push(`${runs.length} explorations, ${runs.reduce((n, r) => n + r.taps, 0)} taps, ${runs.reduce((n, r) => n + r.visited.length, 0)} screens and dialogs.`, '');
out.push('## Wrapped or cut off', '');
out.push('| Text | Inside | Wraps / cut off | Seen at | Box / needs (px) | First seen on |', '|---|---|---|---|---|---|');
for (const r of rows) {
  out.push(`| ${r.text.replace(/\|/g, '\\|').replace(/\n/g, ' ')} | ${r.control ?? '—'} | ${r.verdict} | ${[...r.where].sort().join(', ')} | ${r.width} / ${r.needs} | ${r.screen.replace(/\|/g, '/')} |`);
}
out.push('');
out.push('## Coverage', '');
out.push('| Locale | Rendered | Never drawn (tooltip / screen reader) | Not reached | Unused keys |', '|---|---:|---:|---:|---:|');
for (const [locale, c] of Object.entries(coverage)) {
  out.push(`| ${locale} | ${c.seen.length} | ${c.nonVisual.length} | ${c.unseen.length} | ${c.unused.length} |`);
}
for (const [locale, c] of Object.entries(coverage)) {
  out.push('', `### Not reached — ${locale}`, '');
  const byFile = new Map();
  for (const u of c.unseen) for (const f of u.files) byFile.set(f, [...(byFile.get(f) ?? []), u.key]);
  for (const [f, keys] of [...byFile].sort((a, b) => b[1].length - a[1].length)) {
    out.push(`- \`${f}\` (${keys.length}): ${keys.slice(0, 12).join(', ')}${keys.length > 12 ? ', …' : ''}`);
  }
}
const unreached = runs.flatMap((r) => r.unreached.map((u) => `${r.locale}@${r.width} ${r.surface}: ${u}`));
if (unreached.length) out.push('', '## Could not open', '', ...unreached.map((u) => `- ${u}`));

writeFileSync('audit-out/wrap-report.md', out.join('\n') + '\n');
console.log(out.slice(0, 8 + rows.length + 8).join('\n'));
console.log('\nfull report: audit-out/wrap-report.md');
