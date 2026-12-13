import 'package:flutter_test/flutter_test.dart';
import 'package:mindtwin/services/journal_transcription_service.dart';

void main() {
  group('JournalTranscription.fromJson', () {
    test('parses a complete backend payload', () {
      final result = JournalTranscription.fromJson({
        'transcript': 'आज बहुत थक गया हूँ',
        'language': 'hi',
        'sentiment': 'negative',
        'emotions': ['tired', 'lonely', ''],
        'crisisRisk': 'low',
        'crisisTerms': ['थक गया'],
        'summary': 'A tired evening.',
      });

      expect(result.transcript, 'आज बहुत थक गया हूँ');
      expect(result.language, 'hi');
      expect(result.sentiment, 'negative');
      expect(result.emotions, ['tired', 'lonely']);
      expect(result.crisisRisk, 'low');
      expect(result.crisisTerms, ['थक गया']);
      expect(result.isHighRisk, isFalse);
      expect(result.isEmpty, isFalse);
      expect(result.sentimentScore, -1.0);
      expect(result.sentimentLabel, 'Heavy tone');
    });

    test('defaults are safe when fields are missing', () {
      final result = JournalTranscription.fromJson({'transcript': 'hi'});

      expect(result.language, 'und');
      expect(result.sentiment, 'neutral');
      expect(result.crisisRisk, 'none');
      expect(result.emotions, isEmpty);
      expect(result.crisisTerms, isEmpty);
      expect(result.isEmpty, isFalse);
      expect(result.sentimentScore, 0.0);
    });

    test('blank transcript is treated as empty speech', () {
      final result = JournalTranscription.fromJson({'transcript': '   '});
      expect(result.isEmpty, isTrue);
    });

    test('high risk is surfaced for the safety banner', () {
      final result = JournalTranscription.fromJson({
        'transcript': 'I do not want to be here anymore',
        'crisisRisk': 'high',
      });
      expect(result.isHighRisk, isTrue);
    });

    test('sentiment scores map to -1..1', () {
      double score(String sentiment) => JournalTranscription.fromJson(
          {'transcript': 'x', 'sentiment': sentiment}).sentimentScore;

      expect(score('positive'), 1.0);
      expect(score('negative'), -1.0);
      expect(score('neutral'), 0.0);
      expect(score('mixed'), 0.0);
      expect(score('unknown'), 0.0);
    });

    test('non-string and unknown list values do not crash', () {
      final result = JournalTranscription.fromJson({
        'transcript': 'x',
        'emotions': [1, null, 'ok'],
        'crisisTerms': 'not-a-list',
      });
      expect(result.emotions, ['ok']);
      expect(result.crisisTerms, isEmpty);
    });

    test('parses model tone and prefers its valence', () {
      final result = JournalTranscription.fromJson({
        'transcript': 'I feel low and tense',
        'sentiment': 'negative',
        'tone': {
          'primary': 'anxious',
          'confidence': 0.71,
          'valence': -0.4,
          'arousal': 0.82,
          'mixed': true,
          'emotions': [
            {'label': 'anxious', 'score': 0.71},
            {'label': 'sad', 'score': 0.2},
          ],
          'source': 'ml_model',
          'modelVersion': 'emotion-v1.0.0',
        },
      });

      final tone = result.tone!;
      expect(tone.primary, 'anxious');
      expect(tone.label, 'Tense');
      expect(tone.emoji, '😰');
      expect(tone.mixed, isTrue);
      expect(tone.available, isTrue);
      expect(tone.emotions.first.label, 'anxious');
      expect(tone.emotions.first.score, closeTo(0.71, 1e-9));
      expect(result.sentimentScore, closeTo(-0.4, 1e-9));
    });

    test('missing tone falls back to text sentiment', () {
      final result = JournalTranscription.fromJson({
        'transcript': 'good day',
        'sentiment': 'positive',
        'tone': null,
      });
      expect(result.tone, isNull);
      expect(result.sentimentScore, 1.0);
    });

    test('unavailable tone does not erase the text sentiment score', () {
      final result = JournalTranscription.fromJson({
        'transcript': 'bad day',
        'sentiment': 'negative',
        'tone': {
          'primary': 'neutral',
          'confidence': 0,
          'valence': 0,
          'source': 'unavailable',
        },
      });
      expect(result.tone!.available, isFalse);
      expect(result.sentimentScore, -1.0);
    });

    test('malformed tone degrades safely instead of throwing', () {
      final result = JournalTranscription.fromJson({
        'transcript': 'x',
        'tone': {
          'primary': 42,
          'confidence': 'high',
          'valence': 'not-a-number',
          'emotions': 'bad',
          'source': 7,
        },
      });

      expect(result.tone, isNotNull);
      expect(result.tone!.primary, 'neutral');
      expect(result.tone!.confidence, 0.0);
      expect(result.tone!.emotions, isEmpty);
      expect(result.tone!.available, isFalse);
      expect(result.sentimentScore, 0.0);
    });
  });
}
