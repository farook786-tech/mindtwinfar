import 'package:flutter/foundation.dart' show immutable;

/// One emotion label + probability from the journal tone model.
@immutable
class JournalEmotionScore {
  final String label;
  final double score;

  const JournalEmotionScore(this.label, this.score);

  factory JournalEmotionScore.fromJson(Map<String, dynamic> json) {
    return JournalEmotionScore(
      _string(json['label'], 'neutral'),
      _clamp(_number(json['score'], 0.0), 0.0, 1.0),
    );
  }
}

/// Descriptive tone of a journal entry, estimated from the patient's words.
///
/// This is **not** a diagnosis and never escalates a crisis on its own.
/// [valence] runs from -1 (heavy) to +1 (bright); [arousal] is the "tension"
/// axis, 0 (calm) to 1 (very tense).
@immutable
class JournalTone {
  static const List<String> labels = [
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

  final String primary;
  final double confidence;
  final double valence;
  final double arousal;
  final bool mixed;
  final List<JournalEmotionScore> emotions;

  /// `ml_model`, `llm_only` or `unavailable`.
  final String source;
  final String modelVersion;
  final String? llmSentiment;

  const JournalTone({
    required this.primary,
    required this.confidence,
    required this.valence,
    required this.arousal,
    required this.mixed,
    required this.emotions,
    required this.source,
    required this.modelVersion,
    this.llmSentiment,
  });

  bool get available => source != 'unavailable';
  bool get isEmpty => !available || confidence <= 0.0;

  /// Human label. "anxious" is shown as "Tense" because patients asked for
  /// that word; the stored value stays the model's label.
  String get label {
    switch (primary) {
      case 'happy':
        return 'Happy';
      case 'hopeful':
        return 'Hopeful';
      case 'calm':
        return 'Calm';
      case 'sad':
        return 'Sad';
      case 'lonely':
        return 'Lonely';
      case 'anxious':
        return 'Tense';
      case 'angry':
        return 'Angry';
      case 'tired':
        return 'Tired';
      case 'ashamed':
        return 'Ashamed';
      case 'neutral':
      default:
        return 'Neutral';
    }
  }

  String get emoji {
    switch (primary) {
      case 'happy':
        return '😊';
      case 'hopeful':
        return '🌱';
      case 'calm':
        return '😌';
      case 'sad':
        return '😔';
      case 'lonely':
        return '🫂';
      case 'anxious':
        return '😰';
      case 'angry':
        return '😠';
      case 'tired':
        return '😴';
      case 'ashamed':
        return '😞';
      case 'neutral':
      default:
        return '😐';
    }
  }

  String get sourceLabel {
    switch (source) {
      case 'ml_model':
        return 'AI tone model';
      case 'llm_only':
        return 'Transcript estimate';
      default:
        return 'Tone unavailable';
    }
  }

  String get moodLabel {
    if (valence >= 0.35) return 'Good';
    if (valence >= 0.1) return 'Slightly good';
    if (valence <= -0.35) return 'Low';
    if (valence <= -0.1) return 'Slightly low';
    return 'Even';
  }

  String get tensionLabel {
    if (arousal >= 0.7) return 'High';
    if (arousal >= 0.45) return 'Moderate';
    if (arousal >= 0.2) return 'Low';
    return 'Very low';
  }

  /// 0–100, with 50 = even mood.
  double get moodPercent => ((valence + 1) / 2 * 100).clamp(0, 100).toDouble();

  /// 0–100 tension.
  double get tensionPercent => (arousal * 100).clamp(0, 100).toDouble();

  factory JournalTone.fromJson(Map<String, dynamic> json) {
    final rawEmotions = json['emotions'];
    final emotions = <JournalEmotionScore>[];
    if (rawEmotions is List) {
      for (final item in rawEmotions) {
        if (item is Map) {
          final score = JournalEmotionScore.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (labels.contains(score.label)) emotions.add(score);
        }
      }
    }
    emotions.sort((a, b) => b.score.compareTo(a.score));

    final rawPrimary = _string(json['primary'], 'neutral');
    final primary = labels.contains(rawPrimary) ? rawPrimary : 'neutral';
    final llm = json['llm'] is Map
        ? Map<String, dynamic>.from(json['llm'] as Map)
        : null;
    final llmSentiment = llm == null ? null : _string(llm['sentiment'], '');

    return JournalTone(
      primary: primary,
      confidence: _clamp(_number(json['confidence'], 0.0), 0.0, 1.0),
      valence: _clamp(_number(json['valence'], 0.0), -1.0, 1.0),
      arousal: _clamp(_number(json['arousal'], 0.3), 0.0, 1.0),
      mixed: json['mixed'] == true,
      emotions: emotions.take(5).toList(growable: false),
      source: _string(json['source'], 'unavailable'),
      modelVersion: _string(json['modelVersion'], ''),
      llmSentiment:
          (llmSentiment == null || llmSentiment.isEmpty) ? null : llmSentiment,
    );
  }
}

String _string(Object? value, String fallback) {
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? fallback : trimmed;
  }
  return fallback;
}

double _number(Object? value, double fallback) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

double _clamp(double value, double min, double max) {
  if (value.isNaN) return min;
  return value < min ? min : (value > max ? max : value);
}
