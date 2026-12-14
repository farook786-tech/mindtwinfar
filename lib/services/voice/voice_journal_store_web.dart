import 'dart:convert';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'voice_journal_store.dart';

const String _storageKey = 'mindtwin.voice_journal.v1';

/// Browser implementation: rows live in `localStorage`; audio is analysed in
/// memory and never persisted, so there is no recording to keep.
class _WebVoiceJournalStore implements VoiceJournalStore {
  List<Map<String, dynamic>> _read() {
    try {
      final raw = web.window.localStorage.getItem(_storageKey);
      if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Map<String, dynamic>>[];
      return decoded
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  void _write(List<Map<String, dynamic>> rows) {
    web.window.localStorage.setItem(_storageKey, jsonEncode(rows));
  }

  int _indexOf(List<Map<String, dynamic>> rows, String id) =>
      rows.indexWhere((row) => row['id'] == id);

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
  }) async {
    final rows = _read();
    rows.add({
      'id': id,
      'patientId': patientId,
      'filePath': filePath,
      'transcription': transcription,
      'duration': duration,
      'date': date,
      'sentimentScore': sentimentScore,
      'language': language,
      'crisisRisk': crisisRisk,
      'shared': shared ? 1 : 0,
      'sharedAt': shared ? DateTime.now().toIso8601String() : null,
      'emotion': emotion,
      'emotionConfidence': emotionConfidence,
      'valence': valence,
      'arousal': arousal,
      'toneSource': toneSource,
      'toneMixed': toneMixed ? 1 : 0,
      'toneUpdatedAt': emotion == null ? null : DateTime.now().toIso8601String(),
      'vocalDelivery': vocalDelivery,
    });
    _write(rows);
  }

  @override
  Future<void> updateVocalDelivery(String id, String? vocalDelivery) async {
    final rows = _read();
    final index = _indexOf(rows, id);
    if (index < 0) return;
    rows[index]['vocalDelivery'] = vocalDelivery;
    _write(rows);
  }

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
  }) async {
    final rows = _read();
    final index = _indexOf(rows, id);
    if (index < 0) return;
    final row = rows[index];
    row['transcription'] = transcription;
    if (sentimentScore != null) row['sentimentScore'] = sentimentScore;
    if (language != null) row['language'] = language;
    if (crisisRisk != null) row['crisisRisk'] = crisisRisk;
    if (emotion != null) {
      row['emotion'] = emotion;
      row['toneUpdatedAt'] = DateTime.now().toIso8601String();
    }
    if (emotionConfidence != null) row['emotionConfidence'] = emotionConfidence;
    if (valence != null) row['valence'] = valence;
    if (arousal != null) row['arousal'] = arousal;
    if (toneSource != null) row['toneSource'] = toneSource;
    if (toneMixed != null) row['toneMixed'] = toneMixed ? 1 : 0;
    _write(rows);
  }

  @override
  Future<void> markShared(String id) async {
    final rows = _read();
    final index = _indexOf(rows, id);
    if (index < 0) return;
    rows[index]['shared'] = 1;
    rows[index]['sharedAt'] = DateTime.now().toIso8601String();
    _write(rows);
  }

  @override
  Future<void> delete(String id) async {
    final rows = _read()..removeWhere((row) => row['id'] == id);
    _write(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> list(String patientId) async {
    final rows = _read().where((row) => row['patientId'] == patientId).toList();
    rows.sort((a, b) =>
        (b['date']?.toString() ?? '').compareTo(a['date']?.toString() ?? ''));
    return rows;
  }
}

VoiceJournalStore createVoiceJournalStore() => _WebVoiceJournalStore();
