'use strict';

jest.mock('../src/middleware/auth', () => ({
  authMiddleware: (req, res, next) => next(),
}));

jest.mock('../src/services/TranscriptionService', () => {
  const actual = jest.requireActual('../src/services/TranscriptionService');
  return { ...actual, transcribeAudio: jest.fn() };
});

jest.mock('../src/services/EmotionService', () => {
  const actual = jest.requireActual('../src/services/EmotionService');
  return { ...actual, assessTone: jest.fn() };
});

const { transcribeAudio, TranscriptionError } = require('../src/services/TranscriptionService');
const { assessTone } = require('../src/services/EmotionService');
const router = require('../src/routes/journal');

function handlerFor(path) {
  const layer = router.stack.find(
    (l) => l.route && l.route.path === path && l.route.methods.post
  );
  return layer.route.stack[layer.route.stack.length - 1].handle;
}

const transcribeHandler = handlerFor('/transcribe');
const emotionHandler = handlerFor('/emotion');

function call(handler, body) {
  const res = {
    statusCode: 200,
    body: null,
    status(c) {
      this.statusCode = c;
      return this;
    },
    json(b) {
      this.body = b;
      return this;
    },
  };
  return handler({ body }, res).then(() => res);
}

const tone = {
  primary: 'sad',
  confidence: 0.72,
  valence: -0.6,
  arousal: 0.25,
  mixed: false,
  emotions: [{ label: 'sad', score: 0.72 }],
  source: 'ml_model',
  modelVersion: 'emotion-v1.0.0',
};

afterEach(() => {
  jest.clearAllMocks();
  jest.restoreAllMocks();
});

describe('POST /api/journal/transcribe', () => {
  test('returns the transcript payload with the tone estimate', async () => {
    transcribeAudio.mockResolvedValue({
      transcript: 'hello',
      language: 'en',
      sentiment: 'neutral',
      emotions: [],
      crisisRisk: 'none',
      crisisTerms: [],
      summary: '',
      audioBytes: 10,
      model: 'm',
    });
    assessTone.mockResolvedValue(tone);

    const res = await call(transcribeHandler, {
      audioBase64: 'AAAA',
      mimeType: 'audio/mp4',
    });
    expect(res.statusCode).toBe(200);
    expect(res.body).toMatchObject({
      success: true,
      transcript: 'hello',
      language: 'en',
      tone: { primary: 'sad', source: 'ml_model' },
    });
    expect(assessTone).toHaveBeenCalledWith('hello', {
      sentiment: 'neutral',
      emotions: [],
    });
  });

  test('keeps validation errors as 4xx with their code', async () => {
    transcribeAudio.mockRejectedValue(
      new TranscriptionError('audioBase64 is required.', { status: 400, code: 'invalid_audio' })
    );

    const res = await call(transcribeHandler, {});
    expect(res.statusCode).toBe(400);
    expect(res.body).toMatchObject({ success: false, code: 'invalid_audio' });
    expect(res.body.error).toMatch(/audioBase64/);
  });

  test('surfaces provider unavailability as 503', async () => {
    transcribeAudio.mockRejectedValue(
      new TranscriptionError('Transcription is not configured on this server.', {
        status: 503,
        code: 'transcription_unavailable',
      })
    );

    const res = await call(transcribeHandler, { audioBase64: 'AAAA' });
    expect(res.statusCode).toBe(503);
    expect(res.body.code).toBe('transcription_unavailable');
  });

  test('unexpected failures become a generic 500 without leaking internals', async () => {
    jest.spyOn(console, 'error').mockImplementation(() => {});
    transcribeAudio.mockRejectedValue(new Error('GEMINI_KEY=secret leaked'));

    const res = await call(transcribeHandler, { audioBase64: 'AAAA' });
    expect(res.statusCode).toBe(500);
    expect(res.body).toMatchObject({ success: false, code: 'transcription_failed' });
    expect(JSON.stringify(res.body)).not.toMatch(/secret/);
  });
});

describe('POST /api/journal/emotion', () => {
  test('returns the tone for edited or typed text', async () => {
    assessTone.mockResolvedValue(tone);

    const res = await call(emotionHandler, { text: 'I feel low today' });
    expect(res.statusCode).toBe(200);
    expect(res.body).toMatchObject({
      success: true,
      tone: { primary: 'sad', valence: -0.6 },
    });
    expect(assessTone).toHaveBeenCalledWith('I feel low today', {
      sentiment: undefined,
      emotions: undefined,
    });
  });

  test('passes the transcript model tone through for cross-checking', async () => {
    assessTone.mockResolvedValue(tone);

    await call(emotionHandler, {
      text: 'I feel low',
      sentiment: 'negative',
      emotions: ['sad'],
    });
    expect(assessTone).toHaveBeenCalledWith('I feel low', {
      sentiment: 'negative',
      emotions: ['sad'],
    });
  });

  test('requires text', async () => {
    for (const body of [{}, { text: '' }, { text: '   ' }]) {
      const res = await call(emotionHandler, body);
      expect(res.statusCode).toBe(400);
      expect(res.body.code).toBe('text_required');
    }
    expect(assessTone).not.toHaveBeenCalled();
  });

  test('rejects text over the transcript cap', async () => {
    const res = await call(emotionHandler, { text: 'a'.repeat(10001) });
    expect(res.statusCode).toBe(413);
    expect(res.body.code).toBe('text_too_long');
  });

  test('never leaks internals if tone analysis throws', async () => {
    jest.spyOn(console, 'error').mockImplementation(() => {});
    assessTone.mockRejectedValue(new Error('model path C:\\secret\\model.pkl'));

    const res = await call(emotionHandler, { text: 'hello' });
    expect(res.statusCode).toBe(500);
    expect(res.body).toMatchObject({ success: false, code: 'tone_failed' });
    expect(JSON.stringify(res.body)).not.toMatch(/secret|model.pkl/);
  });
});
