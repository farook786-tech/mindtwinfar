import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../../models/vocal_delivery.dart';
import 'vocal_features.dart';
import 'wav_decoder.dart';

/// Thresholds used for the recording-quality coaching. They travel with the
/// model asset so they can be tuned without a code change.
class VocalQualityThresholds {
  final double noisySnrDb;
  final double quietPeakDbfs;
  final double clippedRatio;
  final double silentSpeechRatio;
  final double shortSeconds;
  final double slowSyllablesPerSecond;
  final double briskSyllablesPerSecond;
  final double longPauseSeconds;

  const VocalQualityThresholds({
    this.noisySnrDb = 10.0,
    this.quietPeakDbfs = -30.0,
    this.clippedRatio = 0.001,
    this.silentSpeechRatio = 0.12,
    this.shortSeconds = 3.0,
    this.slowSyllablesPerSecond = 2.5,
    this.briskSyllablesPerSecond = 5.5,
    this.longPauseSeconds = 2.5,
  });

  factory VocalQualityThresholds.fromJson(Map<String, dynamic>? json) {
    double read(String key, double fallback) =>
        (json?[key] as num?)?.toDouble() ?? fallback;
    return VocalQualityThresholds(
      noisySnrDb: read('noisySnrDb', 10.0),
      quietPeakDbfs: read('quietPeakDbfs', -30.0),
      clippedRatio: read('clippedRatio', 0.001),
      silentSpeechRatio: read('silentSpeechRatio', 0.12),
      shortSeconds: read('shortSeconds', 3.0),
      slowSyllablesPerSecond: read('slowSyllablesPerSecond', 2.5),
      briskSyllablesPerSecond: read('briskSyllablesPerSecond', 5.5),
      longPauseSeconds: read('longPauseSeconds', 2.5),
    );
  }
}

/// A tiny multinomial logistic-regression model over [kVocalFeatureNames].
///
/// The weights are trained offline (``voice_model/train.py``) and shipped as a
/// JSON asset. Inference is a handful of multiplications, so it runs on the
/// main isolate after the heavier feature extraction finishes.
class VocalDeliveryModel {
  final String version;
  final List<String> labels;
  final List<String> featureNames;
  final List<double> mean;
  final List<double> scale;
  final List<List<double>> coefficients;
  final List<double> intercept;
  final VocalQualityThresholds thresholds;

  const VocalDeliveryModel({
    required this.version,
    required this.labels,
    required this.featureNames,
    required this.mean,
    required this.scale,
    required this.coefficients,
    required this.intercept,
    required this.thresholds,
  });

  factory VocalDeliveryModel.fromJson(Map<String, dynamic> json) {
    List<double> doubles(Object? value) {
      if (value is! List) {
        throw const FormatException('Vocal model: expected a numeric array.');
      }
      return value.map((item) {
        if (item is num) return item.toDouble();
        throw const FormatException('Vocal model: non-numeric weight.');
      }).toList(growable: false);
    }

    final rawLabels = json['labels'];
    final rawNames = json['featureNames'];
    if (rawLabels is! List || rawNames is! List) {
      throw const FormatException(
          'Vocal model: missing labels or feature names.');
    }
    final labels = rawLabels.whereType<String>().toList(growable: false);
    final featureNames = rawNames.whereType<String>().toList(growable: false);
    final mean = doubles(json['mean']);
    final scale = doubles(json['scale']);
    final intercept = doubles(json['intercept']);
    final rawCoef = json['coef'];
    if (rawCoef is! List) {
      throw const FormatException('Vocal model: missing coefficients.');
    }
    final coefficients =
        rawCoef.map((row) => doubles(row)).toList(growable: false);

    if (labels.isEmpty ||
        featureNames.length != mean.length ||
        mean.length != scale.length ||
        coefficients.length != labels.length ||
        coefficients.any((row) => row.length != mean.length) ||
        intercept.length != labels.length) {
      throw const FormatException('Vocal model: inconsistent weight shapes.');
    }

    final quality = json['quality'];
    return VocalDeliveryModel(
      version: json['model_version'] is String
          ? json['model_version'] as String
          : 'vocal-delivery-unknown',
      labels: labels,
      featureNames: featureNames,
      mean: mean,
      scale: scale,
      coefficients: coefficients,
      intercept: intercept,
      thresholds: VocalQualityThresholds.fromJson(
        quality is Map ? Map<String, dynamic>.from(quality) : null,
      ),
    );
  }

  /// Softmax probabilities in [labels] order.
  List<double> probabilities(List<double> features) {
    if (features.length != mean.length) {
      throw FormatException(
        'Vocal model expected ${mean.length} features, got ${features.length}.',
      );
    }
    final logits = List<double>.filled(labels.length, 0.0);
    for (var c = 0; c < labels.length; c++) {
      var value = intercept[c];
      final row = coefficients[c];
      for (var i = 0; i < features.length; i++) {
        final s = scale[i];
        final normalised = (features[i] - mean[i]) / (s.abs() < 1e-9 ? 1.0 : s);
        value += row[i] * normalised;
      }
      logits[c] = value;
    }
    var maxLogit = logits.first;
    for (final value in logits) {
      if (value > maxLogit) maxLogit = value;
    }
    var sum = 0.0;
    for (var i = 0; i < logits.length; i++) {
      logits[i] = _exp(logits[i] - maxLogit);
      sum += logits[i];
    }
    if (sum <= 0) return List<double>.filled(labels.length, 1 / labels.length);
    return logits.map((value) => value / sum).toList(growable: false);
  }

  static double _exp(double value) => math.exp(value);
}

/// Top-level isolate entry point. Decodes the WAV bytes, extracts the acoustic
/// vector, and returns plain sendable data. This is platform-agnostic: on
/// mobile it runs in a background isolate via [compute], and on the web
/// [compute] executes it on the main thread (browsers have no isolates), so the
/// same on-device model works in both places without `dart:io`.
Map<String, dynamic> analyseVocalBytesInIsolate(Uint8List bytes) {
  try {
    if (bytes.length > 64 * 1024 * 1024) {
      return {'ok': false, 'error': 'too_large'};
    }
    final audio = WavDecoder.decode(bytes);
    final analysis = VocalFeatureExtractor.extract(audio.samples);
    return {
      'ok': true,
      'features': analysis.features,
      'stats': analysis.stats.toJson(),
    };
  } on WavDecodeException catch (error) {
    return {'ok': false, 'error': 'wav', 'message': error.message};
  } catch (error) {
    return {'ok': false, 'error': 'unexpected', 'message': error.toString()};
  }
}

class VocalDeliveryService {
  static const String assetPath = 'assets/models/vocal_delivery_model.json';

  final AssetBundle _bundle;
  VocalDeliveryModel? _model;
  Future<VocalDeliveryModel?>? _loading;

  VocalDeliveryService({AssetBundle? bundle, VocalDeliveryModel? model})
      : _bundle = bundle ?? rootBundle,
        _model = model;

  /// True when the model asset has been loaded.
  bool get isReady => _model != null;

  Future<VocalDeliveryModel?> loadModel() async {
    final ready = _model;
    if (ready != null) return ready;
    final inFlight = _loading;
    if (inFlight != null) return inFlight;
    final future = _load();
    _loading = future;
    try {
      return await future;
    } finally {
      _loading = null;
    }
  }

  Future<VocalDeliveryModel?> _load() async {
    try {
      final raw = await _bundle.loadString(assetPath);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final model = VocalDeliveryModel.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      _model = model;
      return model;
    } catch (error) {
      debugPrint('Vocal delivery model load failed: $error');
      return null;
    }
  }

  /// Analyse WAV bytes that are already in memory (a native recording file
  /// read locally, or a browser recording). Runs decoding/feature extraction
  /// off the UI isolate on mobile; audio never leaves the device and nothing is
  /// stored. Works identically on mobile and web.
  Future<VocalDeliveryResult> analyseBytes(Uint8List bytes) async {
    if (bytes.isEmpty) {
      return VocalDeliveryResult.unavailable('unreadable');
    }
    final model = await loadModel();
    if (model == null) {
      return VocalDeliveryResult.unavailable('model_unavailable');
    }

    Map<String, dynamic>? raw;
    try {
      raw = await compute(analyseVocalBytesInIsolate, bytes);
    } catch (error) {
      debugPrint('Vocal delivery analysis failed: $error');
    }
    if (raw == null || raw['ok'] != true) {
      return VocalDeliveryResult.unavailable(
        'unreadable',
        modelVersion: model.version,
      );
    }

    final rawFeatures = raw['features'];
    final rawStats = raw['stats'];
    if (rawFeatures is! List || rawStats is! Map) {
      return VocalDeliveryResult.unavailable(
        'unreadable',
        modelVersion: model.version,
      );
    }
    final features = rawFeatures
        .map((value) => (value as num).toDouble())
        .toList(growable: false);
    final analysis = VocalAnalysis(
      features: features,
      stats: VocalStats.fromJson(Map<String, dynamic>.from(rawStats)),
    );
    return infer(analysis, model);
  }

  /// Pure inference used by [analyseBytes] and by tests. Never throws for a
  /// valid model + feature vector; degrades to an "unavailable" result.
  static VocalDeliveryResult infer(
    VocalAnalysis analysis,
    VocalDeliveryModel model,
  ) {
    final stats = analysis.stats;
    final quality = _quality(stats, model.thresholds);

    if (stats.durationSeconds < 1.0) {
      return VocalDeliveryResult.unavailable(
        'too_short',
        quality: quality,
        modelVersion: model.version,
      );
    }
    if (stats.speechRatio < 0.08) {
      return VocalDeliveryResult.unavailable(
        'no_speech',
        quality: quality,
        modelVersion: model.version,
      );
    }

    final probabilities = model.probabilities(analysis.features);
    var best = 0;
    for (var i = 1; i < probabilities.length; i++) {
      if (probabilities[i] > probabilities[best]) best = i;
    }
    final byLabel = <String, double>{
      for (var i = 0; i < model.labels.length; i++)
        model.labels[i]: probabilities[i],
    };

    return VocalDeliveryResult(
      available: true,
      label: model.labels[best],
      confidence: probabilities[best].clamp(0.0, 1.0).toDouble(),
      probabilities: byLabel,
      quality: quality,
      modelVersion: model.version,
    );
  }

  /// Synchronous helper (used by tests and by callers that already decoded).
  static VocalAnalysis analyseSamples(Float64List samples) =>
      VocalFeatureExtractor.extract(samples);

  static VocalQuality _quality(
    VocalStats stats,
    VocalQualityThresholds thresholds,
  ) {
    final flags = <String>[];
    final mostlySilent = stats.speechRatio < thresholds.silentSpeechRatio;
    if (mostlySilent) flags.add('mostly_silent');
    if (!mostlySilent &&
        stats.speechRatio >= 0.05 &&
        stats.snrDb < thresholds.noisySnrDb) {
      flags.add('noisy');
    }
    if (stats.peakDbfs < thresholds.quietPeakDbfs) flags.add('quiet');
    if (stats.clippingRatio > thresholds.clippedRatio) flags.add('clipped');
    if (stats.durationSeconds < thresholds.shortSeconds) flags.add('short');
    if (stats.longestPauseSeconds > thresholds.longPauseSeconds) {
      flags.add('long_pauses');
    }

    var clarity = ((stats.snrDb - 6.0) / 24.0).clamp(0.0, 1.0).toDouble();
    final clipPenalty =
        (stats.clippingRatio * 200.0).clamp(0.0, 0.5).toDouble();
    clarity *= 1.0 - clipPenalty;
    if (stats.speechRatio < 0.25) clarity *= 0.7;
    clarity = clarity.clamp(0.0, 1.0).toDouble();

    final pace = stats.syllableRate < thresholds.slowSyllablesPerSecond
        ? 'slow'
        : stats.syllableRate > thresholds.briskSyllablesPerSecond
            ? 'brisk'
            : 'steady';

    return VocalQuality(
      clarity: clarity,
      flags: List<String>.unmodifiable(flags),
      pace: pace,
      snrDb: stats.snrDb,
      peakDbfs: stats.peakDbfs,
      clippingRatio: stats.clippingRatio,
      speechRatio: stats.speechRatio,
      syllableRate: stats.syllableRate,
      longestPauseSeconds: stats.longestPauseSeconds,
    );
  }
}
