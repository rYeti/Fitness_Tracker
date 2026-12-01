import { z } from 'zod';
import library from './music-library.json';

/**
 * The one audio config every video carries (docs/marketing/video-engine.md §16). Defaults apply
 * to a video that says nothing; a video overrides any field in its own data (`audio` on the reel
 * or the video); Remotion Studio shows the result as the composition's editable props, so the
 * owner can switch voice, music, subtitles and effects without touching the animation.
 */
export const MUSIC_CATEGORIES = ['cinematic', 'motivational', 'energetic', 'electronic', 'hip-hop', 'ambient', 'corporate-technology'] as const;
export const VOICE_PROFILES = ['premium-male', 'energetic-female', 'conversational'] as const;
export type VoiceProfile = (typeof VOICE_PROFILES)[number];
export type MusicCategory = (typeof MUSIC_CATEGORIES)[number];

export type MusicTrack = {
  id: string; name: string; category: MusicCategory; file: string; seconds: number;
  /** Where it came from: a URL, "ElevenLabs Music API (<model>)", or "own synthesis (scripts/make-audio.mjs)". */
  source: string;
  /** The licence text, or its name and where it is kept. */
  licence: string;
  /** The page that states the licence (required for generated music: the exact terms page). */
  licenceUrl?: string;
  /** True only once someone has read the licence and it allows commercial use for this account. */
  commercialUse: boolean;
  /** A credit the licence requires; qa.mjs checks the video's upload text carries it. */
  attribution?: string;
  /** False keeps a track out of automatic selection (it is only ever picked by id). */
  autoSelect?: boolean;
  note?: string;
};
export const MUSIC_LIBRARY = library as MusicTrack[];

export const audioSchema = z.object({
  language: z.enum(['de-DE', 'en-GB']),
  voiceoverEnabled: z.boolean(),
  voiceProfile: z.enum(VOICE_PROFILES),
  subtitlesEnabled: z.boolean(),
  /** word: the spoken word lights up; sentence: the whole line, no highlight. */
  subtitleMode: z.enum(['word', 'sentence']),
  musicEnabled: z.boolean(),
  musicCategory: z.enum(MUSIC_CATEGORIES),
  /** 'auto' picks from the category; anything else is a track id from music-library.json. */
  musicTrack: z.enum(['auto', ...MUSIC_LIBRARY.map((t) => t.id)] as [string, ...string[]]),
  musicVolume: z.number().min(0).max(1),
  audioDucking: z.boolean(),
  soundEffectsEnabled: z.boolean(),
});
export type AudioConfig = z.infer<typeof audioSchema>;

export const AUDIO_DEFAULTS: AudioConfig = {
  language: 'de-DE',
  voiceoverEnabled: true,
  voiceProfile: 'premium-male',
  subtitlesEnabled: true,
  subtitleMode: 'word',
  musicEnabled: true,
  musicCategory: 'cinematic',
  musicTrack: 'auto',
  musicVolume: 0.35, // a -16 LUFS track at 0.35 sits ~9 dB under a -16 LUFS voice, ~19 dB while ducked
  audioDucking: true,
  soundEffectsEnabled: true,
};

export const resolveAudio = (override?: Partial<AudioConfig>): AudioConfig => ({ ...AUDIO_DEFAULTS, ...override });

/** The narration language ('de' | 'en') a config asks for. */
export const langOf = (c: AudioConfig) => (c.language === 'de-DE' ? 'de' : 'en') as 'de' | 'en';

/** The track a config plays: its id when one is chosen, else the first licensed track of its category. */
export function pickTrack(c: AudioConfig): MusicTrack | undefined {
  if (c.musicTrack !== 'auto') return MUSIC_LIBRARY.find((t) => t.id === c.musicTrack);
  return MUSIC_LIBRARY.filter((t) => t.category === c.musicCategory && t.commercialUse && t.autoSelect !== false)
    .sort((a, b) => a.id.localeCompare(b.id))[0];
}

/** Why a track may not be used, or null. The same rule for Studio, render and qa.mjs. */
export function trackProblem(c: AudioConfig, track = pickTrack(c)): string | null {
  if (!c.musicEnabled) return null;
  if (!track) return c.musicTrack === 'auto' ? `no licensed track in the "${c.musicCategory}" category` : `unknown track "${c.musicTrack}"`;
  if (!track.licence.trim()) return `track "${track.id}" has no licence`;
  if (!track.commercialUse) return `track "${track.id}" is not cleared for commercial use${track.note ? ` (${track.note})` : ''}`;
  return null;
}

/**
 * The three voices, used the same way in every campaign. `voiceId` is the owner's pick from the
 * ElevenLabs voice library per language (German, picked 30 Nov 2026 from the library's previews: David – Charming and
 * Soft, Lea – Genuine and Soothing, Felix – Direct and Clear): empty means not chosen yet, and make-voice.mjs refuses to
 * generate rather than guess. Settings are ElevenLabs' voice_settings (0–1, speed around 1.0).
 */
export const VOICES: Record<VoiceProfile, {
  label: string; voiceId: { de: string; en: string };
  settings: { stability: number; similarity_boost: number; style: number; use_speaker_boost: boolean; speed: number };
}> = {
  'premium-male': { label: 'Premium-Sprecher, ruhig, tief', voiceId: { de: 'kaGxVtjLwllv1bi2GFag', en: '' },
    settings: { stability: 0.6, similarity_boost: 0.8, style: 0.15, use_speaker_boost: true, speed: 0.95 } },
  'energetic-female': { label: 'Energische Sprecherin, schnell, hell', voiceId: { de: 'M39iqBUcu1jyiwM5PfSy', en: '' },
    settings: { stability: 0.35, similarity_boost: 0.75, style: 0.45, use_speaker_boost: true, speed: 1.08 } },
  conversational: { label: 'Natürlich, wie im Gespräch', voiceId: { de: 'MbbPUteESkJWr4IAaW35', en: '' },
    settings: { stability: 0.5, similarity_boost: 0.75, style: 0.25, use_speaker_boost: true, speed: 1.0 } },
};

// eleven_v3: the owner heard eleven_multilingual_v2 (the endpoint's default) as "robotic and monotone" and picked v3
// from an A/B of the same lines (1 Dec 2026). v3 returns a character alignment for German too (checked on the A/B).
// Only `stability` is sent with v3, as in the clip he picked (speech.ts settingsOf); the other settings apply to v2.
export const TTS_MODEL = 'eleven_v3';
export const TTS_FORMAT = 'mp3_44100_128';
