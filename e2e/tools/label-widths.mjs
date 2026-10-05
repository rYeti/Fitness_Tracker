#!/usr/bin/env node
/**
 * Every control label in the app, measured, whether or not a run reached it.
 *
 * text-wrap.spec.ts finds wrapping where it can tap its way to. Some screens
 * it cannot reach (a finished workout, a file import, an unsynced sign-out),
 * and wrap-report.mjs lists those as "not reached". This is the other half:
 * it takes every ARB string the source uses inside a button, tab, chip,
 * segment, menu item or nav destination, measures it in both languages with
 * the app's own font at the button label style (Exo 2 SemiBold 14), and lists
 * the ones too wide for the room such a control gets on a 360px phone:
 *
 *   full   > 280px  wraps even as a full-width button (360 - 2x16 page - 2x24 button padding)
 *   shared > 112px  wraps when it shares a row with one other button (dialog actions, paired buttons)
 *
 * It does not know a label's layout; the output is a review list, each line
 * with the file and line that draws it.
 *
 * Usage: node tools/label-widths.mjs
 */
import { chromium } from '@playwright/test';
import { readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { join, relative } from 'node:path';

const LIB = '../fittnes_tracker/lib';
const FONT = '../fittnes_tracker/assets/fonts/Exo2-SemiBold.ttf';
const ARB = { en: 'intl_en.arb', de: 'intl_de.arb' };
const FULL = 280;
const SHARED = 112;

// A usage counts as a control label when one of these opens within the eight
// lines above it (icon buttons have no visible label and are left out), and the line itself is not a tooltip or semantics label.
const CONTROL = /\b((?:Filled|Outlined|Text|Elevated)Button(?:\.icon|\.tonal)?|FloatingActionButton\.extended|ButtonSegment|Tab|\w*Chip|PopupMenuItem|MenuItemButton|DropdownMenuItem|SnackBarAction|NavigationDestination|ForgeNavDestination|_\w*[Bb]utton)\(/;
const NOT_A_LABEL = /tooltip:|semanticLabel|semanticsLabel|Semantics\(/;

function dartFiles(dir) {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) return name === 'l10n' ? [] : dartFiles(path);
    return name.endsWith('.dart') && !name.endsWith('.g.dart') ? [path] : [];
  });
}

const en = JSON.parse(readFileSync(join(LIB, 'l10n', ARB.en), 'utf8'));
const de = JSON.parse(readFileSync(join(LIB, 'l10n', ARB.de), 'utf8'));
const keys = Object.keys(en).filter((k) => !k.startsWith('@') && typeof en[k] === 'string');
const byKey = new Map();
for (const file of dartFiles(LIB)) {
  const lines = readFileSync(file, 'utf8').split('\n');
  lines.forEach((line, i) => {
    for (const m of line.matchAll(/\.([a-z][A-Za-z0-9]*)\b/g)) {
      const key = m[1];
      if (!(key in en) || NOT_A_LABEL.test(line)) continue;
      const context = lines.slice(Math.max(0, i - 8), i + 1).join('\n');
      if (/\b(IconButton|PopupMenuButton)\(/.test(lines.slice(Math.max(0, i - 3), i + 1).join('\n'))) continue;
      if (!CONTROL.test(context)) continue;
      const kind = context.match(CONTROL)[1];
      const at = `${relative(LIB, file)}:${i + 1}`;
      byKey.set(key, [...(byKey.get(key) ?? []), { at, kind }]);
    }
  });
}

// Placeholders get a realistic stand-in, so "Assign to {name}" is measured
// with a name in it rather than with the braces.
const fill = (s) => s.replace(/\{(\w+)[^}]*\}/g, (_, p) => (/name|client/i.test(p) ? 'Robert Meyer' : '12'));

const browser = await chromium.launch({ executablePath: process.env.PLAYWRIGHT_CHROMIUM_PATH || undefined });
const page = await browser.newPage();
const font = readFileSync(FONT).toString('base64');
const labels = [...byKey.keys()].flatMap((key) => [
  { key, lang: 'en', text: fill(en[key]) },
  ...(typeof de[key] === 'string' ? [{ key, lang: 'de', text: fill(de[key]) }] : []),
]);
const widths = await page.evaluate(async ({ font, labels }) => {
  const face = new FontFace('Exo2SB', `url(data:font/ttf;base64,${font})`);
  document.fonts.add(await face.load());
  const ctx = document.createElement('canvas').getContext('2d');
  ctx.font = '14px Exo2SB';
  return labels.map((l) => Math.ceil(ctx.measureText(l.text).width));
}, { font, labels });
await browser.close();

// Labels a text-wrap run saw on screen were checked there, against their real
// box; this list is for the rest.
const rendered = { en: new Set(), de: new Set() };
try {
  for (const f of readdirSync('audit-out/wrap').filter((f) => f.endsWith('.json'))) {
    const run = JSON.parse(readFileSync(join('audit-out/wrap', f), 'utf8'));
    for (const t of run.rendered) rendered[run.locale.slice(0, 2)].add(t);
  }
} catch {}
const seenOnScreen = (l) => [...rendered[l.lang]].some((t) => t.includes(l.text));

const rows = labels.map((l, i) => ({ ...l, width: widths[i], uses: byKey.get(l.key) }))
  .filter((r) => r.width > SHARED && !seenOnScreen(r))
  .sort((a, b) => b.width - a.width);

const out = ['# Control labels wider than a shared button on a 360px phone', '',
  `${byKey.size} keys are used as control labels. ${rows.length} label/language pairs are over ${SHARED}px and were never seen on screen by a text-wrap run.`, '',
  '| px | Fits | Lang | Key | Text | Drawn by |', '|---:|---|---|---|---|---|'];
for (const r of rows) {
  const fits = r.width > FULL ? '**no — even full width**' : 'full width only';
  out.push(`| ${r.width} | ${fits} | ${r.lang} | ${r.key} | ${r.text} | ${r.uses.map((u) => `${u.kind} ${u.at}`).join('<br>')} |`);
}
writeFileSync('audit-out/label-widths.md', out.join('\n') + '\n');
console.log(out.join('\n'));
