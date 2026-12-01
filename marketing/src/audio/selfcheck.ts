// Assert-based self-check for the audio logic nothing else exercises without an API key:
// the cache key, the pronunciation tokens, alignment -> words, and the ducking envelope.
// Run by `npm run qa` (scripts/selfcheck.mjs); throws on the first failure.
import { DUCK, duckGain, FADE, musicGain } from './mix';
import { ALIASES, alignmentProblem, cacheKey, fnv1a64, requestOf, spokenOf, tokensOf, wordsFromAlignment } from './speech';

const ok = (cond: unknown, what: string) => { if (!cond) throw new Error(`self-check failed: ${what}`); };
const near = (a: number, b: number) => Math.abs(a - b) < 1e-9;

// cache key: FNV-1a 64 against its published test vectors, and sensitive to every request field
ok(fnv1a64('') === 'cbf29ce484222325', 'fnv1a64("")');
ok(fnv1a64('a') === 'af63dc4c8601ec8c', 'fnv1a64("a")');
const settings = { stability: 0.5, similarity_boost: 0.75, style: 0, use_speaker_boost: true, speed: 1 };
const key = cacheKey(requestOf('Hallo Welt', 'voice1', settings));
ok(key === cacheKey(requestOf('Hallo Welt', 'voice1', { ...settings })), 'same request, same key');
ok(key !== cacheKey(requestOf('Hallo Welt', 'voice1', { ...settings, stability: 0.4 })), 'a sent setting changes the key');
ok(key !== cacheKey(requestOf('Hallo Welt', 'voice2', settings)), 'voice changes the key');
ok(key !== cacheKey(requestOf('Hallo  Welt', 'voice1', settings)), 'text changes the key');

// pronunciation: one spoken token per written token, punctuation kept, emphasis read from *…*
for (const lang of ['de', 'en'] as const) for (const [w, a] of Object.entries(ALIASES[lang])) ok(!/\s/.test(a), `alias for ${w} is one token`);
const toks = tokensOf('Skyr, 200 g: *20 g* Protein. ForgeForm!', 'de');
ok(spokenOf(toks) === 'Skühr, 200 Gramm: 20 Gramm Protein. Fordsch-Form!', `spoken text: ${spokenOf(toks)}`);
ok(toks.map((t) => t.text).join(' ') === 'Skyr, 200 g: 20 g Protein. ForgeForm!', 'written text keeps the word, drops the marks');
ok(toks.map((t) => t.emphasis).join() === 'false,false,false,true,true,false,false', 'emphasis flags');

// alignment -> words: runs of non-whitespace, first start to last end, then checked against the line
const chars = (s: string, step = 0.1) => ({ characters: [...s], character_start_times_seconds: [...s].map((_, i) => i * step), character_end_times_seconds: [...s].map((_, i) => (i + 1) * step) });
const words = wordsFromAlignment(chars('Hallo  Welt.'));
ok(words.length === 2 && words[0][0] === 'Hallo' && words[1][0] === 'Welt.', 'two words, double space skipped');
ok(near(words[0][1], 0) && near(words[0][2], 0.5) && near(words[1][1], 0.7) && near(words[1][2], 1.2), 'word times from first start to last end');
const line = tokensOf('Hallo Welt.', 'de');
ok(alignmentProblem(words, line, 1.3) === null, 'a matching alignment passes');
ok(alignmentProblem(words.slice(0, 1), line, 1.3) !== null, 'a missing word fails');
ok(alignmentProblem(words, line, 0.8) !== null, 'a word after the end of the file fails');
ok(alignmentProblem([words[1], words[0]], tokensOf('Welt. Hallo', 'de'), 1.3) !== null, 'words running backwards fail');

// ducking: full level away from speech, `depth` under it, ramps either side, the deepest dip wins
const voice: [number, number][] = [[30, 60], [65, 90]];
ok(duckGain(0, voice) === 1 && duckGain(200, voice) === 1, 'no dip away from speech');
ok(near(duckGain(45, voice), DUCK.depth), 'dipped during a line');
ok(near(duckGain(30 - DUCK.attack / 2, voice), DUCK.depth + (1 - DUCK.depth) / 2), 'halfway down mid-attack');
ok(near(duckGain(62, voice), DUCK.depth + (1 - DUCK.depth) * Math.min(2 / DUCK.release, 3 / DUCK.attack)), 'a short gap between lines stays low (the deeper ramp wins)');
ok(near(duckGain(90 + DUCK.release, voice), 1), 'back to full after the release');
ok(musicGain(0, 300, 0.5, null) === 0 && near(musicGain(FADE.in, 300, 0.5, null), 0.5) && musicGain(300, 300, 0.5, null) === 0, 'fades in and out');
ok(near(musicGain(45, 300, 0.5, voice), 0.5 * DUCK.depth), 'volume x duck');

export const SELF_CHECK = 'ok';
