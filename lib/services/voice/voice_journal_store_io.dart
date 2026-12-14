import 'dart:typed_data';

import '../database_service.dart';
import 'voice_journal_store.dart';

class _IoVoiceJournalStore implements VoiceJournalStore {
  final DatabaseService _db = DatabaseService();

  @override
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
  }) {
    // Audio lives in the file at [filePath]; the bytes parameter is only used
    // by the web store and is intentionally ignored here.
    return _db.insertVoiceJournal(
      id: id,
      patientId: patientId,
      filePath: filePath,
      transcription: transcription,
      duration: duration,
      date: date,
      sentimentScore: sentimentScore,
      language: language,
      crisisRisk: crisisRisk,
      shared: shared,
      emotion: emotion,
      emotionConfidence: emotionConfidence,
      valence: valence,
      arousal: arousal,
      toneSource: toneSource,
      toneMixed: toneMixed,
      vocalDelivery: vocalDelivery,
    );
  }

  @override
  Future<void> updateVocalDelivery(String id, String? vocalDelivery) =>
      _db.updateVoiceJournalVocalDelivery(id, vocalDelivery);

  @override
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
  }) {
    return _db.updateVoiceJournalTranscript(
      id,
      transcription: transcription,
      sentimentScore: sentimentScore,
      language: language,
      crisisRisk: crisisRisk,
      emotion: emotion,
      emotionConfidence: emotionConfidence,
      valence: valence,
      arousal: arousal,
      toneSource: toneSource,
      toneMixed: toneMixed,
    );
  }

  @override
  Future<void> markShared(String id) => _db.markVoiceJournalShared(id);

  @override
  Future<void> delete(String id) => _db.deleteVoiceJournal(id);

  @override
  Future<List<Map<String, dynamic>>> list(String patientId) =>
      _db.getVoiceJournals(patientId);
}

VoiceJournalStore createVoiceJournalStore() => _IoVoiceJournalStore();
