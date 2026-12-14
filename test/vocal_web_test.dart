import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mindtwin/services/voice/vocal_delivery_service.dart';
import 'package:mindtwin/services/voice/voice_audio.dart';
import 'package:mindtwin/services/voice/voice_journal_store.dart';

/// Web-specific coverage for the on-device delivery model: asset loading,
/// byte-based analysis (no dart:io), and the localStorage journal store.
///
/// Run with `flutter test --platform chrome test/vocal_web_test.dart`; the
/// same file also passes on the VM so it can live in the normal suite.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Uint8List syntheticWav({int seconds = 3, int rate = 16000}) {
    final count = seconds * rate;
    final samples = Int16List(count);
    for (var i = 0; i < count; i++) {
      final t = i / rate;
      // Alternating ~0.45 s voiced bursts and silences, like short speech.
      final burst = (t % 0.9) < 0.45;
      final envelope = burst ? (0.25 + 0.1 * math.sin(2 * math.pi * 3 * t)) : 0.0;
      final value = envelope *
          (math.sin(2 * math.pi * 190 * t) +
              0.4 * math.sin(2 * math.pi * 380 * t));
      samples[i] = (value.clamp(-1.0, 1.0) * 32000).round();
    }
    final bytes = BytesBuilder();
    final header = ByteData(44);
    void tag(int offset, String value) {
      for (var i = 0; i < 4; i++) {
        header.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    header.setUint32(4, 36 + samples.length * 2, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, rate, Endian.little);
    header.setUint32(28, rate * 2, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    header.setUint32(40, samples.length * 2, Endian.little);
    bytes.add(header.buffer.asUint8List());
    bytes.add(samples.buffer.asUint8List());
    return bytes.toBytes();
  }

  test('loads the model asset and analyses bytes on every platform', () async {
    final service = VocalDeliveryService();
    final model = await service.loadModel();
    expect(model, isNotNull, reason: 'asset must load on mobile and web');

    final result = await service.analyseBytes(syntheticWav());
    expect(result.modelVersion, model!.version);
    expect(result.reason, isNot('model_unavailable'));
    expect(result.available, isTrue,
        reason: 'a voiced synthetic clip should produce a delivery label');
    expect(model.labels, contains(result.label));
    expect(result.probabilities.values.reduce((a, b) => a + b),
        closeTo(1.0, 1e-6));
  });

  test('empty bytes degrade safely instead of throwing', () async {
    final result = await VocalDeliveryService().analyseBytes(Uint8List(0));
    expect(result.available, isFalse);
    expect(result.reason, 'unreadable');
  });

  test('non-WAV bytes degrade safely instead of throwing', () async {
    final result = await VocalDeliveryService()
        .analyseBytes(Uint8List.fromList(List<int>.filled(4096, 7)));
    expect(result.available, isFalse);
    expect(result.reason, 'unreadable');
  });

  test('a missing recording is reported as missing, never thrown', () async {
    expect(await readVoiceAudio('does-not-exist/mindtwin.wav'), isNull);
    await deleteVoiceAudio('does-not-exist/mindtwin.wav');
  });

  test('web journal store keeps rows in the browser and drops audio', () async {
    if (!kIsWeb) {
      // The VM path uses SQLite, which flutter_test does not initialise here.
      return;
    }
    final store = VoiceJournalStore.create();
    await store.insert(
      id: 'web-test-1',
      patientId: 'patient-1',
      filePath: 'web:web-test-1.wav',
      transcription: 'hello',
      duration: 4,
      date: DateTime.now().toIso8601String(),
      sentimentScore: 0.2,
      vocalDelivery: '{"available":true}',
    );
    final rows = await store.list('patient-1');
    expect(rows, hasLength(1));
    expect(rows.first['filePath'], 'web:web-test-1.wav');

    await store.updateTranscript('web-test-1', transcription: 'edited');
    await store.markShared('web-test-1');
    final updated = (await store.list('patient-1')).first;
    expect(updated['transcription'], 'edited');
    expect(updated['shared'], 1);

    await store.delete('web-test-1');
    expect(await store.list('patient-1'), isEmpty);
  });
}
