import 'dart:typed_data';

import 'voice_journal_store_stub.dart'
    if (dart.library.io) 'voice_journal_store_io.dart'
    if (dart.library.js_interop) 'voice_journal_store_web.dart' as impl;

/// Local storage for voice-journal entries.
///
/// The mobile implementation is the existing SQLite `voice_journals` table, so
/// native behaviour (and the on-device-only delivery readout) is unchanged.
/// The web implementation keeps the row metadata in the browser's
/// `localStorage`; the audio itself is analysed in memory and never persisted
/// there, which keeps the "raw audio never leaves the device/browser" promise
/// simple to reason about.
abstract class VoiceJournalStore {
  static VoiceJournalStore create() => impl.createVoiceJournalStore();

  Future<void> insert({
    required String id,
    required String patientId,
    required String filePath,
    required String transcription,
    required int duration,
    required String date,
    required double sentimentScore,
    Uint8List? audioBytes,
    String? language,
    String? crisisRisk,
    bool shared = false,
    String? emotion,
    double? emotionConfidence,
    double? valence,
    double? arousal,
    String? toneSource,
    bool toneMixed = false,
    String? vocalDelivery,
  });

  Future<void> updateVocalDelivery(String id, String? vocalDelivery);

  Future<void> updateTranscript(
    String id, {
    required String transcription,
    double? sentimentScore,
    String? language,
    String? crisisRisk,
    String? emotion,
    double? emotionConfidence,
    double? valence,
    double? arousal,
    String? toneSource,
    bool? toneMixed,
  });

  Future<void> markShared(String id);

  Future<void> delete(String id);

  Future<List<Map<String, dynamic>>> list(String patientId);
}
