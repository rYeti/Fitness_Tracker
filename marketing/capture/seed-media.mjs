#!/usr/bin/env node
/**
 * Adds the stock media the photo and demo-video reels need, after seed-trainer.mjs:
 * three progress photos for Sophie and one demo video on Nina's Romanian deadlift.
 * The files are Pexels stock (stock/SOURCES.md): photos without people (the owner chose
 * that over photos of anyone), a clip with the lifter's face out of frame.
 *
 * Needs the API's local attachment storage (reset-local.sh turns it on) and ffmpeg/ffprobe.
 *   node seed-media.mjs [--api http://127.0.0.1:5080]
 */
import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { readFileSync, statSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { TRAINER } from './seed-trainer.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const API = (args.includes('--api') ? args[args.indexOf('--api') + 1] : 'http://127.0.0.1:5080').replace(/\/$/, '');

async function call(path, { method = 'GET', body, token } = {}) {
  const res = await fetch(`${API}${path}`, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await res.text();
  if (!res.ok) throw new Error(`${method} ${path} -> ${res.status} ${text.slice(0, 300)}`);
  return text ? JSON.parse(text) : null;
}
const login = async (username) => (await call('/api/auth/login', { method: 'POST', body: { username, password: TRAINER.password } })).token;
async function put(url, bytes, contentType) {
  const res = await fetch(url, { method: 'PUT', headers: { 'Content-Type': contentType }, body: bytes });
  if (!res.ok) throw new Error(`PUT ${url} -> ${res.status} ${(await res.text()).slice(0, 200)}`);
}

// Sophie's progress photos: the day her plan started, a month in, and today.
const sophie = await login('sophie.keller');
const days = [-49, -21, 0].map((d) => new Date(Date.now() + d * 86_400_000));
const photos = ['photo-11513151.jpg', 'photo-16513597.jpg', 'photo-9545907.jpg'];
for (const [i, file] of photos.entries()) {
  const path = resolve(here, 'stock', file);
  const thumb = execFileSync('ffmpeg', ['-v', 'error', '-i', path, '-vf', 'scale=400:-1', '-q:v', '5', '-f', 'mjpeg', '-'], { maxBuffer: 1 << 24 });
  const photoId = randomUUID();
  const urls = await call('/api/ProgressPhoto/upload', { method: 'POST', token: sophie, body: { photoId } });
  await put(urls.uploadUrl, readFileSync(path), 'image/jpeg');
  await put(urls.thumbUploadUrl, thumb, 'image/jpeg');
  await call('/api/ProgressPhoto', { method: 'POST', token: sophie, body: { id: photoId, takenAt: days[i].toISOString() } });
  console.log(`  photo ${file} (${days[i].toISOString().slice(0, 10)})`);
}

// Nina's demo video on her own Romanian deadlift (the exercise her programme and the clients' plans use).
const nina = await login(TRAINER.username);
const exercises = await call('/api/TrainerConsole/programmes/exercises', { token: nina });
const rdl = (Array.isArray(exercises) ? exercises : exercises.exercises ?? []).find((e) => /^Rumänisches Kreuzheben$|^Romanian Deadlift$/.test(e.name ?? e.nameDe ?? ''));
if (!rdl) throw new Error('no Romanian deadlift among Nina\'s exercises');
const video = resolve(here, 'stock', 'video-5319754.mp4');
const [w, h, secs] = execFileSync('ffprobe', ['-v', 'error', '-select_streams', 'v:0', '-show_entries', 'stream=width,height:format=duration', '-of', 'csv=p=0:s=,', video])
  .toString().trim().split(/[\n,]/).filter(Boolean).map(Number);
const mediaId = randomUUID();
const mint = await call('/api/exercise-media', { method: 'POST', token: nina, body: {
  id: mediaId, exerciseId: rdl.id ?? rdl.Id, byteLength: statSync(video).size, contentType: 'video/mp4',
  durationMs: Math.round(secs * 1000), width: w, height: h, cues: 'Hüfte nach hinten, Rücken gerade, Stange nah am Bein.' } });
await put(mint.uploadUrl, readFileSync(video), mint.contentType);
await call(`/api/exercise-media/${mediaId}/confirm`, { method: 'POST', token: nina });
console.log(`  demo video on ${rdl.name ?? rdl.nameDe} (${w}×${h}, ${secs.toFixed(1)} s)`);
console.log('Done.');
