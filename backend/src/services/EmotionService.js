'use strict';

const axios = require('axios');

/**
 * Journal tone analysis.
 *
 * The transcript (never the audio) is sent to the local ML service, which runs
 * a TF-IDF + LogisticRegression emotion model blended with a small multilingual
 * cue lexicon. The result is descriptive, not diagnostic: a label (sad, happy,
 * tense, ...), valence (-1..1) and tension/arousal (0..1).
 *
 * If the ML service is down we fall back to the tone the multimodal transcript
 * model already returned. If that is missing too, we return an explicit
 * `unavailable` tone rather than guessing.
 */

const ML_BASE_URL = process.env.ML_SERVICE_URL || 'http://127.0.0.1:8000';
const ML_TIMEOUT_MS = Number(process.env.EMOTION_TIMEOUT_MS || 1500);
const MAX_TEXT_CHARS = 10000;

const LABELS = [
  'happy',
  'hopeful',
  'calm',
  'neutral',
  'sad',
  'lonely',
  'anxious',
  'angry',
  'tired',
  'ashamed',
];

const AXES = {
  happy: { valence: 0.85, arousal: 0.6 },
  hopeful: { valence: 0.55, arousal: 0.45 },
  calm: { valence: 0.4, arousal: 0.15 },
  neutral: { valence: 0.0, arousal: 0.3 },
  sad: { valence: -0.75, arousal: 0.25 },
  lonely: { valence: -0.7, arousal: 0.25 },
  anxious: { valence: -0.55, arousal: 0.85 },
  angry: { valence: -0.65, arousal: 0.85 },
  tired: { valence: -0.35, arousal: 0.15 },
  ashamed: { valence: -0.65, arousal: 0.4 },
};

const LLM_LABELS = {
  sad: 'sad',
  sadness: 'sad',
  unhappy: 'sad',
  depressed: 'sad',
  depression: 'sad',
  grief: 'sad',
  grieving: 'sad',
  heartbroken: 'sad',
  lonely: 'lonely',
  loneliness: 'lonely',
  alone: 'lonely',
  isolated: 'lonely',
  anxious: 'anxious',
  anxiety: 'anxious',
  nervous: 'anxious',
  nervousness: 'anxious',
  worried: 'anxious',
  worry: 'anxious',
  tense: 'anxious',
  tension: 'anxious',
  panic: 'anxious',
  panicking: 'anxious',
  fear: 'anxious',
  scared: 'anxious',
  afraid: 'anxious',
  overwhelmed: 'anxious',
  angry: 'angry',
  anger: 'angry',
  furious: 'angry',
  frustrated: 'angry',
  frustration: 'angry',
  irritated: 'angry',
  annoyed: 'angry',
  happy: 'happy',
  happiness: 'happy',
  joy: 'happy',
  joyful: 'happy',
  grateful: 'happy',
  gratitude: 'happy',
  thankful: 'happy',
  excited: 'happy',
  excitement: 'happy',
  proud: 'happy',
  relieved: 'calm',
  relief: 'calm',
  calm: 'calm',
  peaceful: 'calm',
  relaxed: 'calm',
  safe: 'calm',
  content: 'calm',
  hopeful: 'hopeful',
  hope: 'hopeful',
  optimistic: 'hopeful',
  optimism: 'hopeful',
  motivated: 'hopeful',
  encouraged: 'hopeful',
  tired: 'tired',
  exhausted: 'tired',
  exhaustion: 'tired',
  drained: 'tired',
  fatigue: 'tired',
  fatigued: 'tired',
  burned_out: 'tired',
  ashamed: 'ashamed',
  shame: 'ashamed',
  guilty: 'ashamed',
  guilt: 'ashamed',
  embarrassed: 'ashamed',
  embarrassment: 'ashamed',
  worthless: 'ashamed',
  regret: 'ashamed',
  neutral: 'neutral',
  okay: 'neutral',
};

function clamp(value, min, max) {
  return Math.min(max, Math.max(min, value));
}

function round(value, digits = 4) {
  const factor = 10 ** digits;
  return Math.round(value * factor) / factor;
}

function normalizeLabel(value) {
  return String(value || '')
    .trim()
    .toLowerCase()
    .replace(/\s+/g, '_');
}

function mapLlmEmotion(value) {
  const key = normalizeLabel(value);
  if (LLM_LABELS[key]) return LLM_LABELS[key];
  // Handle labels like "sadness/tired" or "anxious and tense".
  for (const token of key.split(/[^a-z_]+/)) {
    if (LLM_LABELS[token]) return LLM_LABELS[token];
  }
  return null;
}

function emptyTone() {
  return {
    primary: 'neutral',
    confidence: 0,
    valence: 0,
    arousal: AXES.neutral.arousal,
    mixed: false,
    emotions: [{ label: 'neutral', score: 1 }],
    source: 'unavailable',
    modelVersion: 'unavailable',
  };
}

function toneFromLlm(llm = {}) {
  const labels = [];
  for (const raw of Array.isArray(llm.emotions) ? llm.emotions : []) {
    const label = mapLlmEmotion(raw);
    if (label && !labels.includes(label)) labels.push(label);
  }

  const sentiment = String(llm.sentiment || '').toLowerCase();
  let primary = labels[0] || null;
  if (!primary) {
    if (sentiment === 'positive') primary = 'happy';
    else if (sentiment === 'negative') primary = 'sad';
    else primary = 'neutral';
  }

  const axis = AXES[primary] || AXES.neutral;
  const positive = ['happy', 'hopeful', 'calm'].includes(primary);
  let valence = axis.valence;
  if (sentiment === 'positive' && valence < 0) valence = 0.4;
  if (sentiment === 'negative' && valence > 0) valence = -0.4;

  const emotions = (labels.length ? labels : [primary]).slice(0, 5).map((label, index) => ({
    label,
    score: round(Math.max(0.2, 0.5 - index * 0.08)),
  }));

  return {
    primary,
    confidence: 0.4,
    valence: round(clamp(valence, -1, 1)),
    arousal: round(clamp(axis.arousal, 0, 1)),
    mixed: sentiment === 'mixed' || (positive && sentiment === 'negative'),
    emotions,
    source: 'llm_only',
    modelVersion: 'unavailable',
  };
}

function normalizeModelTone(payload) {
  if (!payload || typeof payload !== 'object') return null;
  const primary = normalizeLabel(payload.primary);
  if (!LABELS.includes(primary)) return null;

  const seen = new Set();
  const emotions = [];
  for (const item of Array.isArray(payload.emotions) ? payload.emotions : []) {
    const label = normalizeLabel(item && item.label);
    const score = Number(item && item.score);
    if (!LABELS.includes(label) || !Number.isFinite(score)) continue;
    if (seen.has(label)) continue;
    seen.add(label);
    emotions.push({ label, score: round(clamp(score, 0, 1)) });
  }
  emotions.sort((a, b) => b.score - a.score);
  if (!emotions.length) {
    emotions.push({ label: primary, score: round(clamp(Number(payload.confidence), 0, 1)) });
  }

  const confidence = Number.isFinite(Number(payload.confidence))
    ? Number(payload.confidence)
    : emotions[0].score;

  return {
    primary,
    confidence: round(clamp(confidence, 0, 1)),
    valence: round(clamp(Number(payload.valence) || 0, -1, 1)),
    arousal: round(clamp(Number(payload.arousal) || 0, 0, 1)),
    mixed: Boolean(payload.mixed),
    emotions: emotions.slice(0, 5),
    source: 'ml_model',
    modelVersion: String(payload.model_version || 'unavailable'),
  };
}

/**
 * Calls the ML service. Returns null on any failure; callers decide the
 * fallback. The transcript is never logged.
 */
async function analyzeEmotion(text, options = {}) {
  const {
    httpClient = axios,
    baseUrl = ML_BASE_URL,
    timeoutMs = ML_TIMEOUT_MS,
  } = options;

  const body = { text: String(text || '').slice(0, MAX_TEXT_CHARS) };
  if (!body.text.trim()) return null;

  try {
    const response = await httpClient.post(`${baseUrl}/emotion`, body, {
      timeout: Number.isFinite(timeoutMs) ? timeoutMs : ML_TIMEOUT_MS,
    });
    return normalizeModelTone(response && response.data);
  } catch (error) {
    const status = error && error.response && error.response.status;
    console.warn(
      `[Emotion] ML service unavailable${status ? ` (${status})` : ''}; using transcript tone.`
    );
    return null;
  }
}

/**
 * Produces the `tone` object returned by the journal endpoints.
 *
 * @param {string} text transcript / typed note
 * @param {{sentiment?: string, emotions?: string[]}} llm tone from the
 *        multimodal transcription model (optional)
 */
async function assessTone(text, llm = {}, options = {}) {
  const clean = String(text || '').trim();
  if (!clean) return null;

  const modelTone = await analyzeEmotion(clean, options);
  const llmSummary = {
    sentiment: typeof llm.sentiment === 'string' ? llm.sentiment : null,
    emotions: Array.isArray(llm.emotions) ? llm.emotions.filter((e) => typeof e === 'string').slice(0, 6) : [],
  };

  if (modelTone) {
    return { ...modelTone, llm: llmSummary };
  }
  if (llmSummary.sentiment || llmSummary.emotions.length) {
    return { ...toneFromLlm(llmSummary), llm: llmSummary };
  }
  return { ...emptyTone(), llm: llmSummary };
}

module.exports = {
  LABELS,
  AXES,
  MAX_TEXT_CHARS,
  analyzeEmotion,
  assessTone,
  normalizeModelTone,
  toneFromLlm,
  mapLlmEmotion,
  emptyTone,
};
