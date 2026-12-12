'use strict';

jest.mock('../src/middleware/auth', () => ({
  authMiddleware: (req, res, next) => next(),
}));

const {
  transcribeAudio,
  TranscriptionError,
  parseModelJson,
  MAX_AUDIO_BYTES,
} = require('../src/services/TranscriptionService');

const AUDIO_BASE64 = Buffer.from('not-real-audio-but-long-enough').toString('base64');

function fakeClient(impl) {
  return { post: jest.fn(impl) };
}

function geminiReply(payload) {
  return {
    data: {
      candidates: [
        {
          content: {
            parts: [
              {
                text:
                  typeof payload === 'string'
                    ? payload
                    : JSON.stringify(payload),
              },
            ],
          },
        },
      ],
    },
  };
}

const fullResult = {
  transcript: 'आज बहुत थक गया हूँ',
  language: 'hi',
  sentiment: 'negative',
  emotions: ['tired', 'lonely'],
  crisisRisk: 'low',
  crisisTerms: ['थक गया'],
  summary: 'A tired evening.',
};

describe('TranscriptionService.transcribeAudio', () => {
  test('returns a normalized transcript and sends audio inline exactly once', async () => {
    const client = fakeClient(async () => geminiReply(fullResult));

    const result = await transcribeAudio(
      { audioBase64: AUDIO_BASE64, mimeType: 'audio/mp4', durationSeconds: 12 },
      { httpClient: client, apiKey: 'test-key', model: 'test-model', endpoint: 'https://gemini.test' }
    );

    expect(result).toMatchObject({
      transcript: fullResult.transcript,
      language: 'hi',
      sentiment: 'negative',
      crisisRisk: 'low',
      emotions: ['tired', 'lonely'],
      crisisTerms: ['थक गया'],
      model: 'test-model',
    });
    expect(client.post).toHaveBeenCalledTimes(1);
    const [url, body, config] = client.post.mock.calls[0];
    expect(url).toBe('https://gemini.test/test-model:generateContent');
    expect(config.headers['x-goog-api-key']).toBe('test-key');
    expect(body.contents[0].parts[1].inlineData).toEqual({
      mimeType: 'audio/mp4',
      data: AUDIO_BASE64,
    });
    expect(body.generationConfig.responseMimeType).toBe('application/json');
  });

  test('accepts an m4a alias and a data-URL prefix', async () => {
    const client = fakeClient(async () => geminiReply(fullResult));
    await transcribeAudio(
      {
        audioBase64: `data:audio/m4a;base64,${AUDIO_BASE64}`,
        mimeType: 'audio/m4a',
      },
      { httpClient: client, apiKey: 'k', model: 'm', endpoint: 'https://x' }
    );
    expect(client.post.mock.calls[0][1].contents[0].parts[1].inlineData.mimeType).toBe('audio/mp4');
  });

  test('rejects missing or non-base64 audio with 400', async () => {
    for (const payload of [{}, { audioBase64: '' }, { audioBase64: 'not base64!!' }]) {
      await expect(transcribeAudio(payload, { apiKey: 'k' })).rejects.toMatchObject({
        status: 400,
        code: 'invalid_audio',
      });
    }
  });

  test('rejects unsupported formats with 415', async () => {
    await expect(
      transcribeAudio(
        { audioBase64: AUDIO_BASE64, mimeType: 'application/pdf' },
        { apiKey: 'k' }
      )
    ).rejects.toMatchObject({ status: 415, code: 'unsupported_audio_type' });
  });

  test('rejects oversized recordings with 413', async () => {
    const huge = 'A'.repeat(Math.ceil((MAX_AUDIO_BYTES + 16) * 4 / 3));
    await expect(
      transcribeAudio({ audioBase64: huge, mimeType: 'audio/mp4' }, { apiKey: 'k' })
    ).rejects.toMatchObject({ status: 413, code: 'audio_too_large' });
  });

  test('fails closed with 503 when no provider key is configured', async () => {
    const client = fakeClient(async () => geminiReply(fullResult));
    await expect(
      transcribeAudio({ audioBase64: AUDIO_BASE64 }, { httpClient: client, apiKey: '' })
    ).rejects.toMatchObject({ status: 503, code: 'transcription_unavailable' });
    expect(client.post).not.toHaveBeenCalled();
  });

  test('maps upstream failures to user-safe errors', async () => {
    const cases = [
      [{ response: { status: 400 } }, 422, 'audio_unreadable'],
      [{ response: { status: 403 } }, 503, 'transcription_unavailable'],
      [{ response: { status: 429 } }, 503, 'transcription_busy'],
      [{ response: { status: 500 } }, 502, 'transcription_upstream'],
      [new Error('socket hang up'), 502, 'transcription_upstream'],
    ];

    for (const [thrown, status, code] of cases) {
      const client = fakeClient(async () => {
        throw thrown;
      });
      await expect(
        transcribeAudio(
          { audioBase64: AUDIO_BASE64, mimeType: 'audio/mp4' },
          { httpClient: client, apiKey: 'k' }
        )
      ).rejects.toMatchObject({ status, code });
    }
  });

  test('rejects a response that cannot be parsed as a transcript', async () => {
    const client = fakeClient(async () => geminiReply('I could not hear anything.'));
    await expect(
      transcribeAudio({ audioBase64: AUDIO_BASE64 }, { httpClient: client, apiKey: 'k' })
    ).rejects.toMatchObject({ status: 502, code: 'transcription_invalid' });
  });

  test('parses fenced JSON and clamps unknown enums to safe defaults', async () => {
    const client = fakeClient(async () =>
      geminiReply(
        '```json\n' +
          JSON.stringify({
            transcript: 'hello there',
            language: '',
            sentiment: 'furious',
            crisisRisk: 'severe',
            emotions: 'not-a-list',
          }) +
          '\n```'
      )
    );
    const result = await transcribeAudio(
      { audioBase64: AUDIO_BASE64 },
      { httpClient: client, apiKey: 'k' }
    );
    expect(result.transcript).toBe('hello there');
    expect(result.language).toBe('und');
    expect(result.sentiment).toBe('neutral');
    expect(result.crisisRisk).toBe('none');
    expect(result.emotions).toEqual([]);
  });
});

describe('parseModelJson', () => {
  test('returns null for non-JSON output', () => {
    expect(parseModelJson('sorry')).toBeNull();
    expect(parseModelJson('')).toBeNull();
  });

  test('extracts a JSON object embedded in prose', () => {
    expect(parseModelJson('Here: {"transcript":"x"} done')).toEqual({ transcript: 'x' });
  });

  test('TranscriptionError is identifiable', () => {
    const err = new TranscriptionError('nope', { status: 418, code: 'teapot' });
    expect(err).toBeInstanceOf(Error);
    expect(err.status).toBe(418);
    expect(err.code).toBe('teapot');
  });
});
