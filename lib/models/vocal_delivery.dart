import 'package:flutter/foundation.dart';

/// On-device "vocal delivery" readout stored next to a voice journal.
///
/// This is deliberately separate from [JournalTone] (which reads the
/// transcript's words): it describes *how* the entry was spoken — calm,
/// animated, tense or low energy — together with recording-quality coaching.
///
/// It is computed entirely on the phone from the WAV samples. It is never
/// uploaded, never shared with a therapist and never used to escalate a crisis.
/// It is descriptive, not a diagnosis, and it is not speaker recognition.
@immutable
class VocalDeliveryResult {
  /// False when there was no usable speech, the file was unreadable, or the
  /// on-device model asset was missing.
  final bool available;

  /// Machine-readable reason when [available] is false.
  final String? reason;

  /// One of [labels].
  final String label;

  /// Top-class probability (0..1).
  final double confidence;

  /// Probability per label, summing to ~1.
  final Map<String, double> probabilities;

  /// Recording-quality measurements and coaching flags.
  final VocalQuality? quality;

  final String modelVersion;

  const VocalDeliveryResult({
    required this.available,
    required this.label,
    required this.confidence,
    required this.probabilities,
    this.reason,
    this.quality,
    this.modelVersion = '',
  });

  factory VocalDeliveryResult.unavailable(
    String reason, {
    VocalQuality? quality,
    String modelVersion = '',
  }) {
    return VocalDeliveryResult(
      available: false,
      reason: reason,
      label: 'calm',
      confidence: 0,
      probabilities: const {},
      quality: quality,
      modelVersion: modelVersion,
    );
  }

  static const List<String> labels = ['calm', 'animated', 'tense', 'low'];

  String get labelName {
    switch (label) {
      case 'animated':
        return 'Animated';
      case 'tense':
        return 'Tense';
      case 'low':
        return 'Low energy';
      case 'calm':
      default:
        return 'Calm';
    }
  }

  String get emoji {
    switch (label) {
      case 'animated':
        return '⚡';
      case 'tense':
        return '😬';
      case 'low':
        return '🌙';
      case 'calm':
      default:
        return '🧘';
    }
  }

  String get reasonText {
    switch (reason) {
      case 'no_speech':
        return 'Not enough speech in this recording to describe the delivery.';
      case 'too_short':
        return 'This recording is too short to describe the delivery.';
      case 'unsupported_format':
        return 'Delivery is only analysed for recordings saved as WAV on this phone.';
      case 'unreadable':
        return 'This recording could not be read on this phone.';
      case 'model_unavailable':
        return 'The on-device delivery model is unavailable.';
      default:
        return 'Vocal delivery is not available for this entry.';
    }
  }

  double probabilityOf(String name) => probabilities[name] ?? 0.0;

  Map<String, dynamic> toJson() => {
        'available': available,
        if (reason != null) 'reason': reason,
        'label': label,
        'confidence': confidence,
        'probabilities': probabilities,
        'modelVersion': modelVersion,
        if (quality != null) 'quality': quality!.toJson(),
      };

  factory VocalDeliveryResult.fromJson(Map<String, dynamic> json) {
    final rawProbabilities = json['probabilities'];
    final probabilities = <String, double>{};
    if (rawProbabilities is Map) {
      rawProbabilities.forEach((key, value) {
        if (key is String && value is num) {
          probabilities[key] = value.toDouble().clamp(0.0, 1.0).toDouble();
        }
      });
    }
    final rawLabel = json['label'];
    final label =
        rawLabel is String && labels.contains(rawLabel) ? rawLabel : 'calm';
    final quality = json['quality'];
    return VocalDeliveryResult(
      available: json['available'] == true,
      reason: json['reason'] is String ? json['reason'] as String : null,
      label: label,
      confidence: ((json['confidence'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 1.0)
          .toDouble(),
      probabilities: probabilities,
      quality: quality is Map
          ? VocalQuality.fromJson(Map<String, dynamic>.from(quality))
          : null,
      modelVersion:
          json['modelVersion'] is String ? json['modelVersion'] as String : '',
    );
  }
}

/// Recording-quality coaching derived from the same acoustic pass.
@immutable
class VocalQuality {
  /// 0..1 estimate of how easy the recording is to work with.
  final double clarity;

  /// Flag keys: noisy, quiet, clipped, mostly_silent, short, long_pauses.
  final List<String> flags;

  /// slow | steady | brisk — an acoustic articulation-rate proxy, not a
  /// measurement of how fast the person "really" talks.
  final String pace;

  final double snrDb;
  final double peakDbfs;
  final double clippingRatio;
  final double speechRatio;
  final double syllableRate;
  final double longestPauseSeconds;

  const VocalQuality({
    required this.clarity,
    required this.flags,
    required this.pace,
    required this.snrDb,
    required this.peakDbfs,
    required this.clippingRatio,
    required this.speechRatio,
    required this.syllableRate,
    required this.longestPauseSeconds,
  });

  bool has(String flag) => flags.contains(flag);

  int get clarityPercent => (clarity * 100).round().clamp(0, 100);

  String get clarityLabel {
    if (clarity >= 0.75) return 'Clear';
    if (clarity >= 0.45) return 'Usable';
    return 'Hard to hear';
  }

  String get paceLabel {
    switch (pace) {
      case 'slow':
        return 'Measured';
      case 'brisk':
        return 'Brisk';
      case 'steady':
      default:
        return 'Steady';
    }
  }

  Map<String, dynamic> toJson() => {
        'clarity': clarity,
        'flags': flags,
        'pace': pace,
        'snrDb': snrDb,
        'peakDbfs': peakDbfs,
        'clippingRatio': clippingRatio,
        'speechRatio': speechRatio,
        'syllableRate': syllableRate,
        'longestPauseSeconds': longestPauseSeconds,
      };

  factory VocalQuality.fromJson(Map<String, dynamic> json) {
    final rawFlags = json['flags'];
    final flags = rawFlags is List
        ? rawFlags.whereType<String>().toList(growable: false)
        : const <String>[];
    final pace = json['pace'];
    return VocalQuality(
      clarity: ((json['clarity'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 1.0)
          .toDouble(),
      flags: flags,
      pace: pace is String && const {'slow', 'steady', 'brisk'}.contains(pace)
          ? pace
          : 'steady',
      snrDb: (json['snrDb'] as num?)?.toDouble() ?? 0.0,
      peakDbfs: (json['peakDbfs'] as num?)?.toDouble() ?? 0.0,
      clippingRatio: (json['clippingRatio'] as num?)?.toDouble() ?? 0.0,
      speechRatio: (json['speechRatio'] as num?)?.toDouble() ?? 0.0,
      syllableRate: (json['syllableRate'] as num?)?.toDouble() ?? 0.0,
      longestPauseSeconds:
          (json['longestPauseSeconds'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Short, non-judgemental coaching lines for the UI.
  List<String> get tips {
    final out = <String>[];
    if (has('noisy')) {
      out.add(
          'There is background noise. A quieter room gives a clearer read.');
    }
    if (has('quiet')) {
      out.add('The recording is very quiet. Speak a little closer to the mic.');
    }
    if (has('clipped')) {
      out.add('Some parts are too loud and distorted. Move back slightly.');
    }
    if (has('mostly_silent')) {
      out.add('Most of the recording is silent.');
    }
    if (has('long_pauses')) {
      out.add(
          'There are long pauses — that is fine, just note it is a slow entry.');
    }
    if (has('short')) {
      out.add('Short entries give a less reliable delivery read.');
    }
    return out;
  }
}
