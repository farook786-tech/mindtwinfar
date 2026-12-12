'use strict';

jest.mock('../src/middleware/auth', () => ({
  authMiddleware: (req, res, next) => next(),
}));

jest.mock('../src/services/TranscriptionService', () => {
  const actual = jest.requireActual('../src/services/TranscriptionService');
  return { ...actual, transcribeAudio: jest.fn() };
});

const { transcribeAudio, TranscriptionError } = require('../src/services/TranscriptionService');
const router = require('../src/routes/journal');

const layer = router.stack.find(
  (l) => l.route && l.route.path === '/transcribe' && l.route.methods.post
);
const handler = layer.route.stack[layer.route.stack.length - 1].handle;

function call(body) {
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

afterEach(() => jest.clearAllMocks());

describe('POST /api/journal/transcribe', () => {
  test('returns the transcript payload', async () => {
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

    const res = await call({ audioBase64: 'AAAA', mimeType: 'audio/mp4' });
    expect(res.statusCode).toBe(200);
    expect(res.body).toMatchObject({ success: true, transcript: 'hello', language: 'en' });
  });

  test('keeps validation errors as 4xx with their code', async () => {
    transcribeAudio.mockRejectedValue(
      new TranscriptionError('audioBase64 is required.', { status: 400, code: 'invalid_audio' })
    );

    const res = await call({});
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

    const res = await call({ audioBase64: 'AAAA' });
    expect(res.statusCode).toBe(503);
    expect(res.body.code).toBe('transcription_unavailable');
  });

  test('unexpected failures become a generic 500 without leaking internals', async () => {
    jest.spyOn(console, 'error').mockImplementation(() => {});
    transcribeAudio.mockRejectedValue(new Error('GEMINI_KEY=secret leaked'));

    const res = await call({ audioBase64: 'AAAA' });
    expect(res.statusCode).toBe(500);
    expect(res.body).toMatchObject({ success: false, code: 'transcription_failed' });
    expect(JSON.stringify(res.body)).not.toMatch(/secret/);
  });
});
