#!/usr/bin/env node
// Runs src/audio/selfcheck.ts (cache key, pronunciation tokens, alignment -> words, ducking). Part of `npm run qa`.
import { loadSrc } from './lib/audio.mjs';

const { SELF_CHECK } = await loadSrc("export { SELF_CHECK } from './audio/selfcheck';");
console.log(`audio self-check: ${SELF_CHECK}`);
