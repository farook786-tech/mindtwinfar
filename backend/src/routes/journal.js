const express = require('express');
const { authMiddleware } = require('../middleware/auth');
const TokenBucketMiddleware = require('../middleware/TokenBucketMiddleware');
const {
  transcribeAudio,
  TranscriptionError,
} = require('../services/TranscriptionService');

const router = express.Router();

// Transcription calls a paid multimodal model; cap per authenticated user.
const transcribeRateLimit = TokenBucketMiddleware({
  capacity: 30,
  windowMs: 60 * 60 * 1000,
});

/**
 * POST /api/journal/transcribe
 *
 * Body: { audioBase64, mimeType, durationSeconds }
 * Response: { success, transcript, language, sentiment, emotions,
 *             crisisRisk, crisisTerms, summary }
 *
 * The audio is never persisted. The patient app decides separately whether
 * to save the returned transcript locally or share it with a therapist.
 */
router.post('/transcribe', authMiddleware, transcribeRateLimit, async (req, res) => {
  try {
    const result = await transcribeAudio(req.body || {});
    return res.json({ success: true, ...result });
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

module.exports = router;
