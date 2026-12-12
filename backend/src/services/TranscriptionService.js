'use strict';

const axios = require('axios');
const {
  GEMINI_MODEL,
  GEMINI_ENDPOINT,
  isConfiguredKey,
} = require('../config/aiModels');

/**
 * Voice-journal transcription.
 *
 * The recording is uploaded once, held in memory, sent to the configured
 * multimodal model, and discarded. Nothing is written to disk or to a
 * database here: the patient decides whether the *transcript* is saved
 * (and shared with a therapist) from the app.
 */

const MAX_AUDIO_BYTES = 5 * 1024 * 1024; // ~5 minutes of AAC at 128 kbps
const MAX_DURATION_SECONDS = 5 * 60;
const MAX_TRANSCRIPT_CHARS = 10000;

const ALLOWED_MIME_TYPES = new Set([
  'audio/mp4', // .m4a / AAC in MP4 (what the app records)
  'audio/aac',
  'audio/mpeg',
  'audio/wav',
  'audio/webm',
  'audio/ogg',
  'audio/flac',
]);

const MIME_ALIASES = {
  'audio/m4a': 'audio/mp4',
  'audio/x-m4a': 'audio/mp4',
  'audio/x-aac': 'audio/aac',
  'audio/mp3': 'audio/mpeg',
  'audio/x-wav': 'audio/wav',
  'audio/wave': 'audio/wav',
};

const PROMPT = `You are the private transcription engine of a mental-health journaling app.

Task:
1. Transcribe the attached voice recording VERBATIM. Keep the speaker's own words,
   including hesitations and emotion. Do not summarise, interpret, or add advice.
2. Detect the language actually spoken. The speaker may use English, Hindi,
   Hinglish, Marathi, Bengali, Tamil, Telugu, or another language. Transcribe in
   the original language and script; never translate.
3. Return a light, non-diagnostic signal of the entry's tone and any explicit
   safety concern (self-harm, suicide, harm to others, abuse).

Rules:
- If audio is inaudible or contains no speech, return an empty transcript and
  language "und".
- crisisRisk is "high" only when there is an explicit statement of intent or
  plan; "low" for passive ideation or strong distress; otherwise "none".
- crisisTerms must quote the exact words used (empty when none).
- Never invent content that is not in the audio.`;

const RESPONSE_SCHEMA = {
  type: 'OBJECT',
  properties: {
    transcript: { type: 'STRING' },
    language: { type: 'STRING' },
    sentiment: { type: 'STRING', enum: ['positive', 'neutral', 'negative', 'mixed'] },
    emotions: { type: 'ARRAY', items: { type: 'STRING' } },
    crisisRisk: { type: 'STRING', enum: ['none', 'low', 'high'] },
    crisisTerms: { type: 'ARRAY', items: { type: 'STRING' } },
    summary: { type: 'STRING' },
  },
  required: ['transcript', 'language', 'sentiment', 'crisisRisk'],
  propertyOrdering: [
    'transcript',
    'language',
    'sentiment',
    'emotions',
    'crisisRisk',
    'crisisTerms',
    'summary',
  ],
};

class TranscriptionError extends Error {
  constructor(message, { status = 502, code = 'transcription_failed' } = {}) {
    super(message);
    this.name = 'TranscriptionError';
    this.status = status;
    this.code = code;
  }
}

function normalizeMime(raw) {
  const base = String(raw || '')
    .toLowerCase()
    .split(';')[0]
    .trim();
  return MIME_ALIASES[base] || base;
}

function sanitizeBase64(raw) {
  if (typeof raw !== 'string') return null;
  const cleaned = raw
    .replace(/^data:[^;]+;base64,/, '')
    .replace(/\s+/g, '');
  if (!cleaned) return null;
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(cleaned)) return null;
  return cleaned;
}

function decodedByteLength(base64) {
  if (!base64) return 0;
  const padding = base64.endsWith('==') ? 2 : base64.endsWith('=') ? 1 : 0;
  return Math.floor((base64.length * 3) / 4) - padding;
}

function parseModelJson(raw) {
  if (!raw) return null;
  let text = String(raw).trim();
  const fenced = text.match(/```(?:json)?\s*([\s\S]*?)```/i);
  if (fenced) text = fenced[1].trim();
  const start = text.indexOf('{');
  const end = text.lastIndexOf('}');
  if (start === -1 || end <= start) return null;
  try {
    return JSON.parse(text.slice(start, end + 1));
  } catch (_) {
    return null;
  }
}

function strings(value, limit, maxLen) {
  if (!Array.isArray(value)) return [];
  return value
    .filter((v) => typeof v === 'string')
    .map((v) => v.trim())
    .filter(Boolean)
    .map((v) => (v.length > maxLen ? v.slice(0, maxLen) : v))
    .slice(0, limit);
}

function normalizeResult(parsed) {
  const transcript =
    typeof parsed.transcript === 'string'
      ? parsed.transcript.trim().slice(0, MAX_TRANSCRIPT_CHARS)
      : '';
  const language =
    typeof parsed.language === 'string' && parsed.language.trim()
      ? parsed.language.trim().slice(0, 40)
      : 'und';
  const sentiment = ['positive', 'neutral', 'negative', 'mixed'].includes(parsed.sentiment)
    ? parsed.sentiment
    : 'neutral';
  const crisisRisk = ['none', 'low', 'high'].includes(parsed.crisisRisk)
    ? parsed.crisisRisk
    : 'none';
  const summary =
    typeof parsed.summary === 'string' ? parsed.summary.trim().slice(0, 400) : '';

  return {
    transcript,
    language,
    sentiment,
    emotions: strings(parsed.emotions, 6, 40),
    crisisRisk,
    crisisTerms: strings(parsed.crisisTerms, 10, 80),
    summary,
  };
}

/**
 * @param {object} payload { audioBase64, mimeType, durationSeconds }
 * @param {object} options injectable for tests: httpClient, apiKey, model, endpoint
 */
async function transcribeAudio(payload = {}, options = {}) {
  const {
    httpClient = axios,
    apiKey = process.env.GEMINI_API_KEY,
    model = GEMINI_MODEL,
    endpoint = GEMINI_ENDPOINT,
  } = options;

  const audioBase64 = sanitizeBase64(payload.audioBase64);
  if (!audioBase64) {
    throw new TranscriptionError('audioBase64 is required.', {
      status: 400,
      code: 'invalid_audio',
    });
  }

  const mimeType = normalizeMime(payload.mimeType || 'audio/mp4');
  if (!ALLOWED_MIME_TYPES.has(mimeType)) {
    throw new TranscriptionError('Unsupported audio format.', {
      status: 415,
      code: 'unsupported_audio_type',
    });
  }

  const audioBytes = decodedByteLength(audioBase64);
  if (audioBytes > MAX_AUDIO_BYTES) {
    throw new TranscriptionError('Recording is too long to transcribe (max 5 minutes).', {
      status: 413,
      code: 'audio_too_large',
    });
  }

  const durationSeconds = Number(payload.durationSeconds || 0);
  if (Number.isFinite(durationSeconds) && durationSeconds > MAX_DURATION_SECONDS) {
    throw new TranscriptionError('Recording is too long to transcribe (max 5 minutes).', {
      status: 413,
      code: 'audio_too_long',
    });
  }

  if (!isConfiguredKey(apiKey)) {
    throw new TranscriptionError(
      'Transcription is not configured on this server.',
      { status: 503, code: 'transcription_unavailable' }
    );
  }

  const body = {
    contents: [
      {
        role: 'user',
        parts: [
          { text: PROMPT },
          { inlineData: { mimeType, data: audioBase64 } },
        ],
      },
    ],
    generationConfig: {
      temperature: 0.1,
      maxOutputTokens: 4096,
      responseMimeType: 'application/json',
      responseSchema: RESPONSE_SCHEMA,
    },
  };

  let response;
  try {
    response = await httpClient.post(`${endpoint}/${model}:generateContent`, body, {
      headers: { 'x-goog-api-key': apiKey },
      timeout: 60000,
      maxBodyLength: Infinity,
      maxContentLength: Infinity,
    });
  } catch (error) {
    const status = error?.response?.status;
    if (status === 400 || status === 422) {
      throw new TranscriptionError(
        'This recording could not be understood. Please try again or type a note.',
        { status: 422, code: 'audio_unreadable' }
      );
    }
    if (status === 401 || status === 403) {
      throw new TranscriptionError('Transcription is not available right now.', {
        status: 503,
        code: 'transcription_unavailable',
      });
    }
    if (status === 429) {
      throw new TranscriptionError('Transcription is busy. Please try again shortly.', {
        status: 503,
        code: 'transcription_busy',
      });
    }
    throw new TranscriptionError('Transcription service is unreachable.', {
      status: 502,
      code: 'transcription_upstream',
    });
  }

  const raw = Array.isArray(response?.data?.candidates?.[0]?.content?.parts)
    ? response.data.candidates[0].content.parts.map((p) => p?.text || '').join('')
    : '';
  const parsed = parseModelJson(raw);
  if (!parsed || typeof parsed.transcript !== 'string') {
    throw new TranscriptionError('Transcription failed. Please try again.', {
      status: 502,
      code: 'transcription_invalid',
    });
  }

  return {
    ...normalizeResult(parsed),
    audioBytes,
    model,
  };
}

module.exports = {
  transcribeAudio,
  TranscriptionError,
  MAX_AUDIO_BYTES,
  MAX_DURATION_SECONDS,
  ALLOWED_MIME_TYPES,
  parseModelJson,
  decodedByteLength,
};
