import 'package:flutter_test/flutter_test.dart';
import 'package:mindtwin/models/journal_tone.dart';

void main() {
  group('JournalTone.fromJson', () {
    test('normalises a model payload', () {
      final tone = JournalTone.fromJson({
        'primary': 'sad',
        'confidence': 0.66,
        'valence': -0.5,
        'arousal': 0.2,
        'mixed': false,
        'emotions': [
          {'label': 'sad', 'score': 0.66},
          {'label': 'lonely', 'score': 0.21},
        ],
        'source': 'ml_model',
        'modelVersion': 'emotion-v1.0.0',
      });

      expect(tone.primary, 'sad');
      expect(tone.label, 'Sad');
      expect(tone.emoji, '😔');
      expect(tone.confidence, closeTo(0.66, 1e-9));
      expect(tone.available, isTrue);
      expect(tone.isEmpty, isFalse);
      expect(tone.emotions.map((e) => e.label), ['sad', 'lonely']);
      expect(tone.source, 'ml_model');
      expect(tone.modelVersion, 'emotion-v1.0.0');
      expect(tone.moodLabel, 'Low');
      expect(tone.moodPercent, closeTo(25, 1e-9));
      expect(tone.tensionLabel, 'Low');
      expect(tone.tensionPercent, closeTo(20, 1e-9));
    });

    test('unknown primary falls back to neutral', () {
      final tone = JournalTone.fromJson({
        'primary': 'furious',
        'confidence': 0.4,
        'source': 'ml_model',
      });
      expect(tone.primary, 'neutral');
      expect(tone.label, 'Neutral');
      expect(tone.emoji, '😐');
    });

    test('clamps out-of-range values', () {
      final tone = JournalTone.fromJson({
        'primary': 'angry',
        'confidence': 5,
        'valence': -9,
        'arousal': 7,
        'source': 'ml_model',
      });
      expect(tone.confidence, 1.0);
      expect(tone.valence, -1.0);
      expect(tone.arousal, 1.0);
      expect(tone.moodPercent, 0.0);
      expect(tone.tensionPercent, 100.0);
      expect(tone.tensionLabel, 'High');
    });

    test('filters unknown emotion labels and caps the list at five', () {
      final tone = JournalTone.fromJson({
        'primary': 'happy',
        'emotions': [
          {'label': 'happy', 'score': 0.2},
          {'label': 'furious', 'score': 0.9},
          {'label': 'calm', 'score': 0.8},
          {'label': 'hopeful', 'score': 0.7},
          {'label': 'sad', 'score': 0.6},
          {'label': 'anxious', 'score': 0.5},
          {'label': 'tired', 'score': 0.4},
        ],
      });
      expect(tone.emotions, hasLength(5));
      expect(tone.emotions.map((e) => e.label),
          ['calm', 'hopeful', 'sad', 'anxious', 'tired']);
      expect(tone.emotions.map((e) => e.score).toList(),
          orderedEquals([0.8, 0.7, 0.6, 0.5, 0.4]));
    });

    test('unavailable tone is explicit, not guessed', () {
      final tone = JournalTone.fromJson({'source': 'unavailable'});
      expect(tone.available, isFalse);
      expect(tone.isEmpty, isTrue);
      expect(tone.sourceLabel, 'Tone unavailable');
      expect(tone.primary, 'neutral');
    });

    test('keeps the transcript model sentiment as a cross-check', () {
      final tone = JournalTone.fromJson({
        'primary': 'anxious',
        'source': 'ml_model',
        'llm': {
          'sentiment': 'negative',
          'emotions': ['tense']
        },
      });
      expect(tone.llmSentiment, 'negative');
    });

    test('mood labels cover positive, even and low', () {
      JournalTone toneWith(double valence) => JournalTone(
            primary: 'neutral',
            confidence: 0.5,
            valence: valence,
            arousal: 0.3,
            mixed: false,
            emotions: const [],
            source: 'ml_model',
            modelVersion: 'v',
          );
      expect(toneWith(0.5).moodLabel, 'Good');
      expect(toneWith(0.2).moodLabel, 'Slightly good');
      expect(toneWith(0.0).moodLabel, 'Even');
      expect(toneWith(-0.2).moodLabel, 'Slightly low');
      expect(toneWith(-0.6).moodLabel, 'Low');
    });

    test('tension labels cover calm to high', () {
      JournalTone toneWith(double arousal) => JournalTone(
            primary: 'neutral',
            confidence: 0.5,
            valence: 0.0,
            arousal: arousal,
            mixed: false,
            emotions: const [],
            source: 'ml_model',
            modelVersion: 'v',
          );
      expect(toneWith(0.1).tensionLabel, 'Very low');
      expect(toneWith(0.3).tensionLabel, 'Low');
      expect(toneWith(0.5).tensionLabel, 'Moderate');
      expect(toneWith(0.9).tensionLabel, 'High');
    });

    test('maps the anxious label to the patient-facing word “Tense”', () {
      final tone = JournalTone.fromJson({
        'primary': 'anxious',
        'confidence': 0.8,
        'arousal': 0.9,
        'source': 'ml_model',
      });
      expect(tone.label, 'Tense');
      expect(tone.primary, 'anxious');
    });
  });
}
