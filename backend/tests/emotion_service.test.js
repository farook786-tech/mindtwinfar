'use strict';

const {
  LABELS,
  analyzeEmotion,
  assessTone,
  normalizeModelTone,
  toneFromLlm,
  mapLlmEmotion,
} = require('../src/services/EmotionService');

function fakeClient(impl) {
  return { post: jest.fn(impl) };
}

const modelPayload = {
  primary: 'sad',
  confidence: 0.72,
  valence: -0.6,
  arousal: 0.23,
  mixed: false,
  emotions: [
    { label: 'sad', score: 0.72 },
    { label: 'lonely', score: 0.18 },
    { label: 'not-a-label', score: 0.5 },
    { label: 'sad', score: 0.4 },
  ],
  model_version: 'emotion-v1.0.0',
};

afterEach(() => {
  jest.restoreAllMocks();
});

describe('analyzeEmotion', () => {
  test('calls the local model and normalises its output', async () => {
    const client = fakeClient(async () => ({ data: modelPayload }));

    const result = await analyzeEmotion('I feel low', {
      httpClient: client,
      baseUrl: 'http://ml.test',
      timeoutMs: 900,
    });

    expect(client.post).toHaveBeenCalledTimes(1);
    const [url, body, config] = client.post.mock.calls[0];
    expect(url).toBe('http://ml.test/emotion');
    expect(body).toEqual({ text: 'I feel low' });
    expect(config.timeout).toBe(900);
    expect(result).toMatchObject({
      primary: 'sad',
      confidence: 0.72,
      valence: -0.6,
      arousal: 0.23,
      source: 'ml_model',
      modelVersion: 'emotion-v1.0.0',
    });
    expect(result.emotions).toEqual([
      { label: 'sad', score: 0.72 },
      { label: 'lonely', score: 0.18 },
    ]);
  });

  test('returns null for empty text without calling the service', async () => {
    const client = fakeClient(async () => ({ data: modelPayload }));
    expect(await analyzeEmotion('   ', { httpClient: client })).toBeNull();
    expect(client.post).not.toHaveBeenCalled();
  });

  test('returns null when the service is down or returns garbage', async () => {
    jest.spyOn(console, 'warn').mockImplementation(() => {});
    const down = fakeClient(async () => {
      throw new Error('ECONNREFUSED');
    });
    expect(await analyzeEmotion('hello', { httpClient: down })).toBeNull();

    const garbage = fakeClient(async () => ({ data: { primary: 'furious' } }));
    expect(await analyzeEmotion('hello', { httpClient: garbage })).toBeNull();
  });

  test('clamps out-of-range values and caps the label list', () => {
    const result = normalizeModelTone({
      primary: 'ANXIOUS',
      confidence: 4,
      valence: -9,
      arousal: 7,
      mixed: 1,
      emotions: Array.from({ length: 9 }, (_, i) => ({
        label: LABELS[i],
        score: i / 10,
      })),
      model_version: 'v',
    });
    expect(result.confidence).toBe(1);
    expect(result.valence).toBe(-1);
    expect(result.arousal).toBe(1);
    expect(result.mixed).toBe(true);
    expect(result.emotions).toHaveLength(5);
  });
});

describe('assessTone', () => {
  test('prefers the trained model and keeps the transcript model tone as a cross-check', async () => {
    const client = fakeClient(async () => ({ data: modelPayload }));
    const result = await assessTone(
      'I feel low',
      { sentiment: 'negative', emotions: ['sad', 'tired'] },
      { httpClient: client }
    );

    expect(result).toMatchObject({ primary: 'sad', source: 'ml_model' });
    expect(result.llm).toEqual({ sentiment: 'negative', emotions: ['sad', 'tired'] });
  });

  test('falls back to the transcript model tone when the ML service is down', async () => {
    const client = fakeClient(async () => {
      throw new Error('down');
    });
    const result = await assessTone(
      'I feel tense',
      { sentiment: 'negative', emotions: ['tension', 'overwhelmed'] },
      { httpClient: client }
    );

    expect(result).toMatchObject({
      primary: 'anxious',
      source: 'llm_only',
      modelVersion: 'unavailable',
    });
    expect(result.arousal).toBeGreaterThan(0.5);
    expect(result.valence).toBeLessThan(0);
  });

  test('falls back from sentiment when no emotion word is usable', async () => {
    const client = fakeClient(async () => {
      throw new Error('down');
    });
    const positive = await assessTone(
      'good day',
      { sentiment: 'positive', emotions: ['something-else'] },
      { httpClient: client }
    );
    const negative = await assessTone(
      'bad day',
      { sentiment: 'negative', emotions: [] },
      { httpClient: client }
    );
    const mixed = await assessTone(
      'strange day',
      { sentiment: 'mixed', emotions: [] },
      { httpClient: client }
    );

    expect(positive.primary).toBe('happy');
    expect(negative.primary).toBe('sad');
    expect(mixed.primary).toBe('neutral');
    expect(mixed.mixed).toBe(true);
  });

  test('is explicit when no signal is available', async () => {
    const client = fakeClient(async () => {
      throw new Error('down');
    });
    const result = await assessTone('hello', {}, { httpClient: client });
    expect(result).toMatchObject({
      primary: 'neutral',
      source: 'unavailable',
      confidence: 0,
    });
  });

  test('returns null for an empty transcript', async () => {
    expect(await assessTone('   ', {})).toBeNull();
  });
});

describe('toneFromLlm / mapLlmEmotion', () => {
  test('maps common transcript-model labels', () => {
    expect(mapLlmEmotion('sadness')).toBe('sad');
    expect(mapLlmEmotion('anxiety')).toBe('anxious');
    expect(mapLlmEmotion('exhausted')).toBe('tired');
    expect(mapLlmEmotion('guilt')).toBe('ashamed');
    expect(mapLlmEmotion('not-a-real-emotion')).toBeNull();
  });

  test('keeps valence and arousal inside their ranges', () => {
    const result = toneFromLlm({ sentiment: 'negative', emotions: ['angry'] });
    expect(result.primary).toBe('angry');
    expect(result.valence).toBeGreaterThanOrEqual(-1);
    expect(result.valence).toBeLessThan(0);
    expect(result.arousal).toBeGreaterThan(0.5);
    expect(result.source).toBe('llm_only');
  });
});
