#!/usr/bin/env node
/**
 * Reads analytics/performance.csv (one row per video × hook variant × platform × measurement)
 * and says what is working, in the order of creative-playbook.md §7: hook, body, share-worthiness,
 * curiosity about the app, conversion. It never names a winner on too little data.
 *
 * The numbers are typed in (or exported) from TikTok, Instagram and YouTube Studio by hand:
 * no account is connected to this repo, so nothing here is fetched.
 *
 * Usage: node analytics/analyze.mjs [file.csv]     (npm run analyze)
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const MIN_VIDEOS = 3;
export const MIN_VIEWS = 1000;

/** RFC 4180-ish: quoted fields may hold commas and doubled quotes. */
export function parseCsv(text) {
  const rows = [];
  let row = [], field = '', quoted = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) {
      if (c === '"' && text[i + 1] === '"') { field += '"'; i++; } else if (c === '"') quoted = false; else field += c;
    } else if (c === '"') quoted = true;
    else if (c === ',') { row.push(field); field = ''; }
    else if (c === '\n' || c === '\r') {
      if (c === '\r' && text[i + 1] === '\n') i++;
      row.push(field); field = '';
      if (row.some((v) => v !== '')) rows.push(row);
      row = [];
    } else field += c;
  }
  row.push(field);
  if (row.some((v) => v !== '')) rows.push(row);
  const [head, ...body] = rows;
  return body.map((r) => Object.fromEntries(head.map((h, i) => [h.trim(), (r[i] ?? '').trim()])));
}

const num = (v) => (v === '' || v === undefined ? null : Number(v));
const per1k = (n, views) => (n === null || !views ? null : (n / views) * 1000);

/** Only the latest measurement of each post counts (a 7-day read supersedes the 48-hour one). */
export function latest(rows) {
  const byPost = new Map();
  for (const r of rows) {
    const key = `${r.video_id}|${r.hook_variant}|${r.platform}|${r.published_at}`;
    const prev = byPost.get(key);
    if (!prev || r.measured_at > prev.measured_at) byPost.set(key, r);
  }
  return [...byPost.values()];
}

/** Means of each metric per group, with the group's evidence size. */
export function summarise(rows, groupBy) {
  const groups = new Map();
  for (const r of rows) {
    const k = typeof groupBy === 'function' ? groupBy(r) : r[groupBy];
    if (!groups.has(k)) groups.set(k, []);
    groups.get(k).push(r);
  }
  const mean = (xs) => { const v = xs.filter((x) => x !== null && !Number.isNaN(x)); return v.length ? v.reduce((a, b) => a + b, 0) / v.length : null; };
  return [...groups.entries()].map(([key, rs]) => {
    const enough = rs.filter((r) => num(r.views) >= MIN_VIEWS);
    return {
      key, posts: rs.length, qualified: enough.length, views: rs.reduce((a, r) => a + (num(r.views) ?? 0), 0),
      enough: enough.length >= MIN_VIDEOS,
      hold: mean(enough.map((r) => num(r.viewed_vs_swiped_pct))),
      pctViewed: mean(enough.map((r) => num(r.avg_pct_viewed))),
      watchS: mean(enough.map((r) => num(r.avg_watch_s))),
      sendsSaves: mean(enough.map((r) => per1k((num(r.shares) ?? 0) + (num(r.saves) ?? 0), num(r.views)))),
      curiosity: mean(enough.map((r) => per1k((num(r.profile_visits) ?? 0) + (num(r.link_clicks) ?? 0), num(r.views)))),
      conversions: mean(enough.map((r) => per1k((num(r.installs) ?? 0) + (num(r.signups) ?? 0), num(r.views)))),
    };
  });
}

const fmt = (v, d = 1) => (v === null ? '—' : v.toFixed(d));

function report(rows) {
  const posts = latest(rows);
  console.log(`${posts.length} posts (latest measurement of each), ${rows.length} rows read.\n`);
  const sections = [
    ['Hook variant', (r) => `${r.video_id} #${r.hook_variant}`],
    ['Category (content mix)', 'category'], ['Audience', 'audience'], ['Style', 'style'], ['Platform', 'platform'],
    ['Length', (r) => { const d = num(r.duration_s); return d === null ? 'unknown' : d < 18 ? '< 18 s' : d < 25 ? '18–25 s' : '25 s +'; }],
  ];
  for (const [title, by] of sections) {
    const s = summarise(posts, by).sort((a, b) => (b.curiosity ?? -1) - (a.curiosity ?? -1));
    console.log(`── ${title}`);
    console.log('  group                          posts  views    hold%  viewed%  watch s  sends+saves/1k  visits+clicks/1k  conv/1k');
    for (const g of s) {
      const flag = g.enough ? '' : `  (not enough data: ${g.qualified}/${MIN_VIDEOS} posts with ${MIN_VIEWS}+ views)`;
      console.log(`  ${String(g.key).padEnd(30).slice(0, 30)} ${String(g.posts).padStart(5)} ${String(g.views).padStart(7)}  ${fmt(g.hold).padStart(6)}  ${fmt(g.pctViewed).padStart(7)}  ${fmt(g.watchS).padStart(7)}  ${fmt(g.sendsSaves).padStart(14)}  ${fmt(g.curiosity).padStart(16)}  ${fmt(g.conversions, 2).padStart(7)}${flag}`);
    }
    const ranked = s.filter((g) => g.enough);
    if (ranked.length >= 2) console.log(`  → leads on curiosity about the app: ${ranked[0].key}. Next experiment: two new concepts in that ${title.toLowerCase()}.`);
    console.log('');
  }
}

// Self-check of the parser and the "not enough data" rule, run before every report.
{
  const rows = parseCsv('a,b,views\n"x, y",2,10\nz,"he said ""hi""",2000\n');
  assert.deepEqual(rows[0], { a: 'x, y', b: '2', views: '10' });
  assert.equal(rows[1].b, 'he said "hi"');
  const g = summarise(rows.map((r) => ({ ...r, category: 'c' })), 'category')[0];
  assert.equal(g.enough, false);
  assert.equal(latest([{ video_id: 'v', hook_variant: '1', platform: 'p', published_at: 'd', measured_at: '1' }, { video_id: 'v', hook_variant: '1', platform: 'p', published_at: 'd', measured_at: '2' }])[0].measured_at, '2');
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const file = resolve(process.argv[2] ?? resolve(dirname(fileURLToPath(import.meta.url)), 'performance.csv'));
  const rows = parseCsv(readFileSync(file, 'utf8'));
  if (!rows.length) { console.log(`${file} has no rows yet. Add a row per post at 48 h and 7 days (see analytics/README.md).`); process.exit(0); }
  report(rows);
}
