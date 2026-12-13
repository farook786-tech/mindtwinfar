const express = require('express');
const { authMiddleware } = require('../middleware/auth');
const TokenBucketMiddleware = require('../middleware/TokenBucketMiddleware');
const {
  transcribeAudio,
  TranscriptionError,
} = require('../services/TranscriptionService');
const { assessTone, MAX_TEXT_CHARS } = require('../services/EmotionService');

const router = express.Router();

// Transcription calls a paid multimodal model; cap per authenticated user.
const transcribeRateLimit = TokenBucketMiddleware({
  capacity: 30,
  windowMs: 60 * 60 * 1000,
});

// Tone analysis is cheap (local text model) but still authenticated + capped.
const toneRateLimit = TokenBucketMiddleware({
  capacity: 120,
  windowMs: 60 * 60 * 1000,
});

const EMPTY_TONE = {
  primary: 'neutral',
  confidence: 0,
  valence: 0,
  arousal: 0.3,
  mixed: false,
  emotions: [{ label: 'neutral', score: 1 }],
  source: 'unavailable',
  modelVersion: 'unavailable',
};

/**
 * POST /api/journal/transcribe
 *
 * Body: { audioBase64, mimeType, durationSeconds }
 * Response: { success, transcript, language, sentiment, emotions,
 *             crisisRisk, crisisTerms, summary, tone }
 *
 * The audio is never persisted. The patient app decides separately whether
 * to save the returned transcript locally or share it with a therapist.
 */
router.post('/transcribe', authMiddleware, transcribeRateLimit, async (req, res) => {
  try {
    const result = await transcribeAudio(req.body || {});
    const tone = await assessTone(result.transcript, {
      sentiment: result.sentiment,
      emotions: result.emotions,
    });
    return res.json({ success: true, ...result, tone });
  } catch (error) {
    const known = error instanceof TranscriptionError;
    const status = known ? error.status : 500;
    const code = known ? error.code : 'transcription_failed';

    if (status >= 500) {
      // Log the kind of failure, never the audio or the transcript.
      console.error(`[Journal] transcription failed (${code}):`, error.message);
    }

    return res.status(status).json({
      success: false,
      code,
      error:
        status >= 500 && !known
          ? 'Transcription failed. Please try again.'
          : error.message,
    });
  }
});

/**
 * POST /api/journal/emotion
 *
 * Body: { text, sentiment?, emotions? }
 * Response: { success, tone }
 *
 * Used after the patient edits a transcript (the audio is not re-uploaded) and
 * for entries that were typed by hand. Never stores the text.
 */
router.post('/emotion', authMiddleware, toneRateLimit, async (req, res) => {
  const body = req.body || {};
  const text = typeof body.text === 'string' ? body.text.trim() : '';

  if (!text) {
    return res.status(400).json({
      success: false,
      code: 'text_required',
      error: 'text is required to estimate tone.',
    });
  }
  if (text.length > MAX_TEXT_CHARS) {
    return res.status(413).json({
      success: false,
      code: 'text_too_long',
      error: `text must be at most ${MAX_TEXT_CHARS} characters.`,
    });
  }

  try {
    const tone = await assessTone(text, {
      sentiment: body.sentiment,
      emotions: body.emotions,
    });
    return res.json({ success: true, tone: tone || EMPTY_TONE });
  } catch (error) {
    // assessTone is designed not to throw; this is a last-resort guard.
    console.error('[Journal] tone analysis failed:', error.message);
    return res.status(500).json({
      success: false,
      code: 'tone_failed',
      error: 'Tone analysis failed. Please try again.',
    });
  }
});

module.exports = router;
