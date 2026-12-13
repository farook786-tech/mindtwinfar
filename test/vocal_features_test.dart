import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindtwin/models/vocal_delivery.dart';
import 'package:mindtwin/services/voice/vocal_delivery_service.dart';
import 'package:mindtwin/services/voice/vocal_features.dart';
import 'package:mindtwin/services/voice/wav_decoder.dart';

/// The Dart feature extractor must match the Python training pipeline exactly,
/// otherwise a model trained offline would see different numbers on the phone.
///
/// ``voice_model/make_parity_fixture.py`` writes both files from the synthetic
/// signal, so this test is deterministic and carries no dataset licence.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('vocal feature parity with voice_model/features.py', () {
    late Map<String, dynamic> reference;

    setUpAll(() {
      final raw =
          File('test/fixtures/vocal_parity_features.json').readAsStringSync();
      reference = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    });

    test('feature names match the trained model asset', () {
      final asset = jsonDecode(
        File('assets/models/vocal_delivery_model.json').readAsStringSync(),
      ) as Map;
      final names = (asset['featureNames'] as List).cast<String>();
      expect(names, kVocalFeatureNames);
      expect(names.length, 49);
    });

    test('extracts the same 49 features as the Python pipeline', () {
      final bytes = File('test/fixtures/vocal_parity.wav').readAsBytesSync();
      final audio = WavDecoder.decode(bytes);
      expect(audio.sampleRate, kVocalSampleRate);
      expect(audio.originalDurationSeconds, closeTo(3.4, 1e-9));

      final analysis = VocalFeatureExtractor.extract(audio.samples);
      final expected = (reference['features'] as List).cast<num>();
      expect(analysis.features.length, expected.length);

      for (var i = 0; i < expected.length; i++) {
        final want = expected[i].toDouble();
        final got = analysis.features[i];
        final tolerance = 1e-4 + 1e-4 * want.abs();
        expect(
          got,
          closeTo(want, tolerance),
          reason: 'feature $i (${kVocalFeatureNames[i]}) '
              'dart=$got python=$want',
        );
      }
    });

    test('matches the trained model probabilities', () {
      final asset = jsonDecode(
        File('assets/models/vocal_delivery_model.json').readAsStringSync(),
      ) as Map;
      final model = VocalDeliveryModel.fromJson(
        Map<String, dynamic>.from(asset),
      );
      final bytes = File('test/fixtures/vocal_parity.wav').readAsBytesSync();
      final analysis = VocalFeatureExtractor.extract(
        WavDecoder.decode(bytes).samples,
      );
      final probabilities = model.probabilities(analysis.features);
      final expected = Map<String, dynamic>.from(
        (reference['modelProbabilities'] as Map?) ?? const {},
      );
      expect(expected, isNotEmpty, reason: 'run make_parity_fixture.py');
      for (var i = 0; i < model.labels.length; i++) {
        final label = model.labels[i];
        expect(
          probabilities[i],
          closeTo((expected[label] as num).toDouble(), 1e-5),
          reason: 'probability for $label',
        );
      }
      expect(
        probabilities.reduce((a, b) => a + b),
        closeTo(1.0, 1e-9),
      );
    });

    test('matches the Python quality statistics', () {
      final bytes = File('test/fixtures/vocal_parity.wav').readAsBytesSync();
      final audio = WavDecoder.decode(bytes);
      final stats = VocalFeatureExtractor.extract(audio.samples).stats;
      final expected = Map<String, dynamic>.from(reference['stats'] as Map);

      expect(stats.speechRatio,
          closeTo((expected['speechRatio'] as num).toDouble(), 1e-4));
      expect(stats.snrDb, closeTo((expected['snrDb'] as num).toDouble(), 1e-3));
      expect(stats.peakDbfs,
          closeTo((expected['peakDbfs'] as num).toDouble(), 1e-9));
      expect(stats.clippingRatio,
          closeTo((expected['clippingRatio'] as num).toDouble(), 1e-9));
      expect(stats.meanPitchHz,
          closeTo((expected['meanPitchHz'] as num).toDouble(), 1.0));
      expect(stats.syllableRate,
          closeTo((expected['syllableRate'] as num).toDouble(), 1e-6));
      expect(stats.longestPauseSeconds,
          closeTo((expected['longestPauseSeconds'] as num).toDouble(), 1e-6));
      // The fixture includes a deliberately clipped burst.
      expect(stats.clippingRatio, greaterThan(0));
    });
  });

  group('vocal quality and availability', () {
    test('digital silence is not treated as calm speech', () {
      final samples = Float64List(kVocalSampleRate * 3);
      final analysis = VocalFeatureExtractor.extract(samples);
      expect(analysis.stats.speechRatio, 0);
      expect(analysis.hasSpeech, isFalse);

      final model = VocalDeliveryModel.fromJson(
        Map<String, dynamic>.from(
          jsonDecode(
            File('assets/models/vocal_delivery_model.json').readAsStringSync(),
          ) as Map,
        ),
      );
      final result = VocalDeliveryService.infer(analysis, model);
      expect(result.available, isFalse);
      expect(result.reason, 'no_speech');
      expect(result.quality!.has('mostly_silent'), isTrue);
    });

    test('a quiet sine tone is flagged and described', () {
      const seconds = 4;
      final samples = Float64List(kVocalSampleRate * seconds);
      for (var i = 0; i < samples.length; i++) {
        samples[i] =
            0.002 * (i % 100 < 60 ? 1 : 0) * (0.5 + 0.5 * (i % 80) / 80);
      }
      final analysis = VocalFeatureExtractor.extract(samples);
      final model = VocalDeliveryModel.fromJson(
        Map<String, dynamic>.from(
          jsonDecode(
            File('assets/models/vocal_delivery_model.json').readAsStringSync(),
          ) as Map,
        ),
      );
      final result = VocalDeliveryService.infer(analysis, model);
      // Very quiet, so quality coaching must say so even if a label is
      // produced.
      expect(result.quality!.has('quiet'), isTrue);
      expect(result.quality!.clarity, inInclusiveRange(0.0, 1.0));
    });

    test('JSON round-trip keeps the readout', () {
      const result = VocalDeliveryResult(
        available: true,
        label: 'tense',
        confidence: 0.61,
        probabilities: {
          'calm': 0.1,
          'animated': 0.1,
          'tense': 0.61,
          'low': 0.19
        },
        modelVersion: 'vocal-delivery-v1.0.0',
        quality: VocalQuality(
          clarity: 0.8,
          flags: ['noisy'],
          pace: 'steady',
          snrDb: 18,
          peakDbfs: -6,
          clippingRatio: 0,
          speechRatio: 0.7,
          syllableRate: 4.2,
          longestPauseSeconds: 0.9,
        ),
      );
      final restored = VocalDeliveryResult.fromJson(result.toJson());
      expect(restored.available, isTrue);
      expect(restored.label, 'tense');
      expect(restored.confidence, closeTo(0.61, 1e-9));
      expect(restored.quality!.paceLabel, 'Steady');
      expect(restored.quality!.has('noisy'), isTrue);
    });

    test('malformed stored JSON degrades safely', () {
      final restored = VocalDeliveryResult.fromJson({
        'available': true,
        'label': 'not-a-label',
        'confidence': 4,
        'probabilities': {'calm': 'x'},
        'quality': 'nope',
      });
      expect(restored.label, 'calm');
      expect(restored.confidence, 1.0);
      expect(restored.probabilities, isEmpty);
      expect(restored.quality, isNull);
    });
  });
}
