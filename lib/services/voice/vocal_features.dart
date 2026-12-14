import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fftea/fftea.dart';

/// On-device acoustic feature extraction for a voice-journal recording.
///
/// This is a line-for-line port of ``voice_model/features.py``. The reference
/// implementation trains the model; this one runs on the phone. A Flutter test
/// (``test/vocal_features_test.dart``) compares both against a fixture WAV so
/// the two implementations cannot silently drift apart.
///
/// Everything here is a description of *how* something was said — pitch,
/// energy, spectral shape, pauses — plus recording-quality measurements. No
/// speaker embedding or voiceprint is computed, and nothing is uploaded.

const int kVocalSampleRate = 16000;
const int kVocalWindow = 400; // 25 ms
const int kVocalHop = 160; // 10 ms
const int kVocalNfft = 512;
const int kVocalMaxAnalysisSeconds = 120;

const int kVocalMels = 26;
const int kVocalMfcc = 13;
const double kVocalFmin = 80.0;
const double kVocalFmax = 7600.0;

const int kVocalPitchLagMin = 40; // 400 Hz
const int kVocalPitchLagMax = 200; // 80 Hz
const double kVocalVoicingFloor = 0.35;

/// Frames quieter than this are never treated as speech, so a silent
/// recording cannot be scored as if it were a calm one.
const double kVocalEnergyFloor = -7.0;

const int kVocalBins = kVocalNfft ~/ 2 + 1; // 257
const int kVocalFrameDim = 7 + kVocalMfcc;

/// Raw, human-interpretable measurements used by the quality coach.
class VocalStats {
  final double durationSeconds;
  final double speechRatio;
  final double snrDb;
  final double peakDbfs;
  final double clippingRatio;
  final double meanPitchHz;
  final double pitchStdHz;
  final double syllableRate;
  final double longestPauseSeconds;
  final int frames;

  const VocalStats({
    required this.durationSeconds,
    required this.speechRatio,
    required this.snrDb,
    required this.peakDbfs,
    required this.clippingRatio,
    required this.meanPitchHz,
    required this.pitchStdHz,
    required this.syllableRate,
    required this.longestPauseSeconds,
    required this.frames,
  });

  Map<String, dynamic> toJson() => {
        'durationSeconds': durationSeconds,
        'speechRatio': speechRatio,
        'snrDb': snrDb,
        'peakDbfs': peakDbfs,
        'clippingRatio': clippingRatio,
        'meanPitchHz': meanPitchHz,
        'pitchStdHz': pitchStdHz,
        'syllableRate': syllableRate,
        'longestPauseSeconds': longestPauseSeconds,
        'frames': frames,
      };

  factory VocalStats.fromJson(Map<String, dynamic> json) => VocalStats(
        durationSeconds: _d(json['durationSeconds']),
        speechRatio: _d(json['speechRatio']),
        snrDb: _d(json['snrDb']),
        peakDbfs: _d(json['peakDbfs']),
        clippingRatio: _d(json['clippingRatio']),
        meanPitchHz: _d(json['meanPitchHz']),
        pitchStdHz: _d(json['pitchStdHz']),
        syllableRate: _d(json['syllableRate']),
        longestPauseSeconds: _d(json['longestPauseSeconds']),
        frames: (json['frames'] as num?)?.toInt() ?? 0,
      );

  static double _d(Object? value) => (value as num?)?.toDouble() ?? 0.0;
}

class VocalAnalysis {
  /// 81-element vector in [kVocalFeatureNames] order.
  final List<double> features;
  final VocalStats stats;

  const VocalAnalysis({required this.features, required this.stats});

  /// True when there is enough voiced audio for the model to say anything
  /// useful. A silent clip is reported as silent rather than guessed at.
  bool get hasSpeech =>
      stats.speechRatio >= 0.08 && stats.durationSeconds >= 1.0;
}

/// Feature names, kept identical to the training pipeline and the asset.
const List<String> kVocalFeatureNames = [
  'log_energy_mean',
  'zcr_mean',
  'centroid_mean',
  'rolloff_mean',
  'flatness_mean',
  'flux_mean',
  'voicing_mean',
  'mfcc0_mean',
  'mfcc1_mean',
  'mfcc2_mean',
  'mfcc3_mean',
  'mfcc4_mean',
  'mfcc5_mean',
  'mfcc6_mean',
  'mfcc7_mean',
  'mfcc8_mean',
  'mfcc9_mean',
  'mfcc10_mean',
  'mfcc11_mean',
  'mfcc12_mean',
  'log_energy_std',
  'zcr_std',
  'centroid_std',
  'rolloff_std',
  'flatness_std',
  'flux_std',
  'voicing_std',
  'mfcc0_std',
  'mfcc1_std',
  'mfcc2_std',
  'mfcc3_std',
  'mfcc4_std',
  'mfcc5_std',
  'mfcc6_std',
  'mfcc7_std',
  'mfcc8_std',
  'mfcc9_std',
  'mfcc10_std',
  'mfcc11_std',
  'mfcc12_std',
  'f0_mean',
  'f0_std',
  'f0_range',
  'energy_range_db',
  'speech_ratio',
  'mean_voiced_run_s',
  'runs_per_second',
  'longest_pause_s',
  'syllable_rate',
  // Dynamics block (v1.1): movement over time, pitchedness, pitch position.
  'mfcc0_delta_abs_mean',
  'mfcc1_delta_abs_mean',
  'mfcc2_delta_abs_mean',
  'mfcc3_delta_abs_mean',
  'mfcc4_delta_abs_mean',
  'mfcc5_delta_abs_mean',
  'mfcc6_delta_abs_mean',
  'mfcc7_delta_abs_mean',
  'mfcc8_delta_abs_mean',
  'mfcc9_delta_abs_mean',
  'mfcc10_delta_abs_mean',
  'mfcc11_delta_abs_mean',
  'mfcc12_delta_abs_mean',
  'mfcc0_delta_std',
  'mfcc1_delta_std',
  'mfcc2_delta_std',
  'mfcc3_delta_std',
  'mfcc4_delta_std',
  'mfcc5_delta_std',
  'mfcc6_delta_std',
  'mfcc7_delta_std',
  'mfcc8_delta_std',
  'mfcc9_delta_std',
  'mfcc10_delta_std',
  'mfcc11_delta_std',
  'mfcc12_delta_std',
  'energy_delta_abs_mean',
  'energy_delta_std',
  'voiced_pitch_fraction',
  'f0_p10',
  'f0_p50',
  'f0_p90',
];

double _log10(double value) => math.log(value) / math.ln10;

double _hzToMel(double hz) => 2595.0 * _log10(1.0 + hz / 700.0);

double _melToHz(double mel) => 700.0 * (math.pow(10.0, mel / 2595.0) - 1.0);

Float64List _buildHann() {
  final window = Float64List(kVocalWindow);
  final denom = (kVocalWindow - 1).toDouble();
  for (var i = 0; i < kVocalWindow; i++) {
    window[i] = 0.5 - 0.5 * math.cos(2.0 * math.pi * i / denom);
  }
  return window;
}

List<Float64List> _buildMelFilterbank() {
  final melPoints = <double>[];
  final melMin = _hzToMel(kVocalFmin);
  final melMax = _hzToMel(kVocalFmax);
  final steps = kVocalMels + 1;
  for (var i = 0; i <= steps; i++) {
    melPoints.add(melMin + (melMax - melMin) * i / steps);
  }
  final bins = List<int>.generate(melPoints.length, (i) {
    final hz = _melToHz(melPoints[i]);
    final raw = ((kVocalNfft + 1) * hz / kVocalSampleRate).floor();
    return raw.clamp(0, kVocalNfft ~/ 2);
  });
  final filters = List<Float64List>.generate(
    kVocalMels,
    (_) => Float64List(kVocalBins),
  );
  for (var m = 1; m <= kVocalMels; m++) {
    final left = bins[m - 1];
    final centre = bins[m];
    final right = bins[m + 1];
    if (centre > left) {
      for (var k = left; k < centre; k++) {
        filters[m - 1][k] = (k - left) / (centre - left);
      }
    }
    if (right > centre) {
      for (var k = centre; k < right; k++) {
        filters[m - 1][k] = (right - k) / (right - centre);
      }
    }
  }
  return filters;
}

/// Flat (kVocalMfcc x kVocalMels) orthonormal DCT-II matrix.
Float64List _buildDct() {
  final out = Float64List(kVocalMfcc * kVocalMels);
  for (var k = 0; k < kVocalMfcc; k++) {
    final scale =
        k == 0 ? math.sqrt(1.0 / kVocalMels) : math.sqrt(2.0 / kVocalMels);
    for (var n = 0; n < kVocalMels; n++) {
      out[k * kVocalMels + n] =
          scale * math.cos(math.pi * k * (2 * n + 1) / (2 * kVocalMels));
    }
  }
  return out;
}

final Float64List _hann = _buildHann();
final List<Float64List> _melFilters = _buildMelFilterbank();
final Float64List _dct = _buildDct();
final FFT _fft = FFT(kVocalNfft);

/// Percentile with the same definition as ``numpy.percentile(method='linear')``.
double voicePercentile(Float64List values, double p) {
  if (values.isEmpty) return 0.0;
  final ordered = Float64List.fromList(values)..sort();
  if (ordered.length == 1) return ordered[0];
  final pos = (p / 100.0) * (ordered.length - 1);
  final lo = pos.floor();
  final hi = math.min(lo + 1, ordered.length - 1);
  final frac = pos - lo;
  return ordered[lo] * (1.0 - frac) + ordered[hi] * frac;
}

class VocalFeatureExtractor {
  const VocalFeatureExtractor._();

  /// [samples] are mono, 16 kHz, in [-1, 1].
  static VocalAnalysis extract(Float64List samples) {
    final maxSamples = kVocalSampleRate * kVocalMaxAnalysisSeconds;
    final usableLength = math.min(samples.length, maxSamples);

    final frameCount = usableLength < kVocalWindow
        ? 1
        : 1 + (usableLength - kVocalWindow) ~/ kVocalHop;

    final matrix = List<Float64List>.generate(
      frameCount,
      (_) => Float64List(kVocalFrameDim),
    );
    final logEnergy = Float64List(frameCount);
    final f0Track = Float64List(frameCount);

    final windowed = Float64List(kVocalNfft);
    final spectrum = Float64x2List(kVocalNfft);
    final inverse = Float64x2List(kVocalNfft);
    final power = Float64List(kVocalBins);
    final magnitude = Float64List(kVocalBins);
    final previousMagnitude = Float64List(kVocalBins);
    final mel = Float64List(kVocalMels);
    final frame = Float64List(kVocalWindow);

    for (var t = 0; t < frameCount; t++) {
      final start = t * kVocalHop;
      var energy = 0.0;
      var signChanges = 0;
      for (var i = 0; i < kVocalWindow; i++) {
        final sample = start + i < samples.length ? samples[start + i] : 0.0;
        frame[i] = sample;
        energy += sample * sample;
        if (i > 0 && sample.isNegative != frame[i - 1].isNegative) {
          signChanges++;
        }
        windowed[i] = sample * _hann[i];
      }
      for (var i = kVocalWindow; i < kVocalNfft; i++) {
        windowed[i] = 0.0;
      }
      energy /= kVocalWindow;
      final le = _log10(energy + 1e-10);
      logEnergy[t] = le;

      for (var i = 0; i < kVocalNfft; i++) {
        spectrum[i] = Float64x2(windowed[i], 0.0);
      }
      _fft.inPlaceFft(spectrum);

      var magSum = 0.0;
      var centroid = 0.0;
      var totalPower = 0.0;
      var logPowerSum = 0.0;
      for (var k = 0; k < kVocalBins; k++) {
        final re = spectrum[k].x;
        final im = spectrum[k].y;
        final p = re * re + im * im;
        power[k] = p;
        final m = math.sqrt(p);
        magnitude[k] = m;
        magSum += m;
        centroid += m * k * kVocalSampleRate / kVocalNfft;
        totalPower += p;
        if (k >= 1) logPowerSum += math.log(p + 1e-12);
      }
      magSum += 1e-12;
      centroid /= magSum;

      var cumulative = 0.0;
      final target = 0.85 * (totalPower + 1e-12);
      var rolloffBin = kVocalBins - 1;
      for (var k = 0; k < kVocalBins; k++) {
        cumulative += power[k];
        if (cumulative >= target) {
          rolloffBin = k;
          break;
        }
      }
      final rolloff = rolloffBin *
          (kVocalSampleRate / kVocalNfft) /
          (kVocalSampleRate / 2.0);

      final meanPower = (totalPower - power[0]) / (kVocalBins - 1) + 1e-12;
      final flatness = math.exp(logPowerSum / (kVocalBins - 1)) / meanPower;

      var flux = 0.0;
      if (t > 0) {
        var delta = 0.0;
        var currentSum = 0.0;
        for (var k = 0; k < kVocalBins; k++) {
          final d = magnitude[k] - previousMagnitude[k];
          delta += d * d;
          currentSum += magnitude[k];
        }
        flux = math.sqrt(delta) / (currentSum + 1e-12);
      }
      previousMagnitude.setAll(0, magnitude);

      // Autocorrelation via the same spectrum: cheap pitch estimate.
      for (var k = 0; k < kVocalBins; k++) {
        inverse[k] = Float64x2(power[k], 0.0);
      }
      for (var k = 1; k < kVocalNfft ~/ 2; k++) {
        inverse[kVocalNfft - k] = Float64x2(power[k], 0.0);
      }
      final autocorr = _fft.realInverseFft(inverse);
      final ac0 = autocorr[0] + 1e-12;
      var bestLag = kVocalPitchLagMin;
      var bestRatio = -1.0;
      for (var lag = kVocalPitchLagMin; lag <= kVocalPitchLagMax; lag++) {
        final ratio = autocorr[lag] / ac0;
        if (ratio > bestRatio) {
          bestRatio = ratio;
          bestLag = lag;
        }
      }
      final voicing = bestRatio.clamp(0.0, 1.0).toDouble();
      f0Track[t] =
          voicing >= kVocalVoicingFloor ? kVocalSampleRate / bestLag : 0.0;

      for (var m = 0; m < kVocalMels; m++) {
        final filter = _melFilters[m];
        var sum = 0.0;
        for (var k = 0; k < kVocalBins; k++) {
          sum += power[k] * filter[k];
        }
        mel[m] = math.log(sum + 1e-10);
      }
      final row = matrix[t];
      row[0] = le;
      row[1] = signChanges / (kVocalWindow - 1);
      row[2] = centroid;
      row[3] = rolloff;
      row[4] = flatness;
      row[5] = flux;
      row[6] = voicing;
      for (var j = 0; j < kVocalMfcc; j++) {
        var sum = 0.0;
        final offset = j * kVocalMels;
        for (var m = 0; m < kVocalMels; m++) {
          sum += mel[m] * _dct[offset + m];
        }
        row[7 + j] = sum;
      }
    }

    return _aggregate(matrix, logEnergy, f0Track, samples, usableLength);
  }

  static VocalAnalysis _aggregate(
    List<Float64List> matrix,
    Float64List logEnergy,
    Float64List f0Track,
    Float64List samples,
    int usableLength,
  ) {
    final n = matrix.length;
    final duration = math.max(
        n * kVocalHop / kVocalSampleRate, kVocalWindow / kVocalSampleRate);

    final threshold = voicePercentile(logEnergy, 95) - 2.5;
    final voiced = List<bool>.generate(
      n,
      (i) => logEnergy[i] > threshold && logEnergy[i] > kVocalEnergyFloor,
    );
    var voicedCount = 0;
    for (final value in voiced) {
      if (value) voicedCount++;
    }
    final speechRatio = n == 0 ? 0.0 : voicedCount / n;

    final mask = voicedCount >= 3 ? voiced : List<bool>.filled(n, true);

    final means = Float64List(kVocalFrameDim);
    final stds = Float64List(kVocalFrameDim);
    var maskCount = 0;
    for (var t = 0; t < n; t++) {
      if (!mask[t]) continue;
      maskCount++;
      for (var d = 0; d < kVocalFrameDim; d++) {
        means[d] += matrix[t][d];
      }
    }
    if (maskCount > 0) {
      for (var d = 0; d < kVocalFrameDim; d++) {
        means[d] /= maskCount;
      }
    }
    for (var t = 0; t < n; t++) {
      if (!mask[t]) continue;
      for (var d = 0; d < kVocalFrameDim; d++) {
        final delta = matrix[t][d] - means[d];
        stds[d] += delta * delta;
      }
    }
    if (maskCount > 0) {
      for (var d = 0; d < kVocalFrameDim; d++) {
        stds[d] = math.sqrt(stds[d] / maskCount);
      }
    }

    final pitch = <double>[];
    for (var t = 0; t < n; t++) {
      if (voiced[t] && matrix[t][6] >= kVocalVoicingFloor && f0Track[t] > 0) {
        pitch.add(f0Track[t]);
      }
    }
    double f0Mean = 0.0;
    double f0Std = 0.0;
    double f0Range = 0.0;
    if (pitch.isNotEmpty) {
      final values = Float64List.fromList(pitch);
      var sum = 0.0;
      for (final value in values) {
        sum += value;
      }
      f0Mean = sum / values.length;
      var variance = 0.0;
      for (final value in values) {
        final delta = value - f0Mean;
        variance += delta * delta;
      }
      f0Std = math.sqrt(variance / values.length);
      f0Range = voicePercentile(values, 90) - voicePercentile(values, 10);
    }

    final energyRange = 10.0 *
        (voicePercentile(logEnergy, 90) - voicePercentile(logEnergy, 10));

    final trueRuns = <int>[];
    final falseRuns = <int>[];
    if (n > 0) {
      var current = voiced[0];
      var length = 1;
      for (var i = 1; i < n; i++) {
        if (voiced[i] == current) {
          length++;
        } else {
          (current ? trueRuns : falseRuns).add(length);
          current = voiced[i];
          length = 1;
        }
      }
      (current ? trueRuns : falseRuns).add(length);
    }

    final frameSeconds = kVocalHop / kVocalSampleRate;
    var meanRun = 0.0;
    if (trueRuns.isNotEmpty) {
      var sum = 0;
      for (final run in trueRuns) {
        sum += run;
      }
      meanRun = sum / trueRuns.length * frameSeconds;
    }
    final runsPerSecond = duration > 0 ? trueRuns.length / duration : 0.0;
    var longestPause = 0.0;
    if (falseRuns.isNotEmpty) {
      var longest = 0;
      for (final run in falseRuns) {
        if (run > longest) longest = run;
      }
      longestPause = longest * frameSeconds;
    }
    final syllableRate = _syllableRate(logEnergy, threshold);

    final noiseDb = 10.0 * voicePercentile(logEnergy, 10);
    final speechDb = 10.0 * voicePercentile(logEnergy, 90);
    final snr = speechRatio < 0.05
        ? 0.0
        : (speechDb - noiseDb).clamp(0.0, 60.0).toDouble();

    var peak = 0.0;
    var clipped = 0;
    for (var i = 0; i < usableLength; i++) {
      final value = samples[i].abs();
      if (value > peak) peak = value;
      if (value >= 32760.0 / 32768.0) clipped++;
    }
    final peakDbfs = peak > 1e-6 ? 20.0 * _log10(peak) : -120.0;
    final clippingRatio = usableLength == 0 ? 0.0 : clipped / usableLength;

    // Dynamics: frame-to-frame movement of the MFCCs and energy, plus how much
    // of the clip is genuinely pitched. Computed over the same voiced mask as
    // the means/stds so silence cannot dominate the summary.
    final deltaAbs = Float64List(kVocalMfcc);
    final deltaMean = Float64List(kVocalMfcc);
    final deltaStd = Float64List(kVocalMfcc);
    var deltaCount = 0;
    var energyAbs = 0.0;
    var energyMean = 0.0;
    for (var t = 0; t < n; t++) {
      if (!mask[t]) continue;
      deltaCount++;
      final row = matrix[t];
      for (var j = 0; j < kVocalMfcc; j++) {
        final delta = t == 0 ? 0.0 : row[7 + j] - matrix[t - 1][7 + j];
        deltaAbs[j] += delta.abs();
        deltaMean[j] += delta;
      }
      final energyDelta = t == 0 ? 0.0 : logEnergy[t] - logEnergy[t - 1];
      energyAbs += energyDelta.abs();
      energyMean += energyDelta;
    }
    if (deltaCount > 0) {
      for (var j = 0; j < kVocalMfcc; j++) {
        deltaAbs[j] /= deltaCount;
        deltaMean[j] /= deltaCount;
      }
      energyAbs /= deltaCount;
      energyMean /= deltaCount;
    }
    var energyStd = 0.0;
    for (var t = 0; t < n; t++) {
      if (!mask[t]) continue;
      final row = matrix[t];
      for (var j = 0; j < kVocalMfcc; j++) {
        final delta = (t == 0 ? 0.0 : row[7 + j] - matrix[t - 1][7 + j]) -
            deltaMean[j];
        deltaStd[j] += delta * delta;
      }
      final energyDelta =
          (t == 0 ? 0.0 : logEnergy[t] - logEnergy[t - 1]) - energyMean;
      energyStd += energyDelta * energyDelta;
    }
    if (deltaCount > 0) {
      for (var j = 0; j < kVocalMfcc; j++) {
        deltaStd[j] = math.sqrt(deltaStd[j] / deltaCount);
      }
      energyStd = math.sqrt(energyStd / deltaCount);
    }

    final pitchFraction = n == 0 ? 0.0 : pitch.length / n;
    var pitchP10 = 0.0;
    var pitchP50 = 0.0;
    var pitchP90 = 0.0;
    if (pitch.isNotEmpty) {
      final pitchValues = Float64List.fromList(pitch);
      pitchP10 = voicePercentile(pitchValues, 10);
      pitchP50 = voicePercentile(pitchValues, 50);
      pitchP90 = voicePercentile(pitchValues, 90);
    }

    final features = <double>[
      ...means,
      ...stds,
      f0Mean,
      f0Std,
      f0Range,
      energyRange,
      speechRatio,
      meanRun,
      runsPerSecond,
      longestPause,
      syllableRate,
      ...deltaAbs,
      ...deltaStd,
      energyAbs,
      energyStd,
      pitchFraction,
      pitchP10,
      pitchP50,
      pitchP90,
    ];

    return VocalAnalysis(
      features: features,
      stats: VocalStats(
        durationSeconds: usableLength / kVocalSampleRate,
        speechRatio: speechRatio,
        snrDb: snr,
        peakDbfs: peakDbfs,
        clippingRatio: clippingRatio,
        meanPitchHz: f0Mean,
        pitchStdHz: f0Std,
        syllableRate: syllableRate,
        longestPauseSeconds: longestPause,
        frames: n,
      ),
    );
  }

  static double _syllableRate(Float64List logEnergy, double threshold) {
    final n = logEnergy.length;
    if (n < 3) return 0.0;
    final smooth = Float64List(n);
    for (var i = 0; i < n; i++) {
      final lo = math.max(0, i - 2);
      final hi = math.min(n, i + 3);
      var sum = 0.0;
      for (var j = lo; j < hi; j++) {
        sum += logEnergy[j];
      }
      smooth[i] = sum / (hi - lo);
    }
    var peaks = 0;
    var lastPeak = -1000000000;
    for (var i = 2; i < n - 2; i++) {
      final value = smooth[i];
      if (value < threshold + 1.0) continue;
      if (value < smooth[i - 1] || value < smooth[i + 1]) continue;
      final lo = math.max(0, i - 5);
      final hi = math.min(n, i + 6);
      var localMin = smooth[lo];
      for (var j = lo; j < hi; j++) {
        if (smooth[j] < localMin) localMin = smooth[j];
      }
      if (value - localMin < 1.0) continue;
      if (i - lastPeak < 10) continue;
      peaks++;
      lastPeak = i;
    }
    final speechSeconds = math.max(0.5, n * kVocalHop / kVocalSampleRate);
    return peaks / speechSeconds;
  }
}
