import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, immutable;
import 'package:http/http.dart' as http;

import 'backend_api_service.dart';
import 'token_service.dart';
import '../models/journal_tone.dart';

/// A voice-journal transcript returned by the backend.
@immutable
class JournalTranscription {
  final String transcript;
  final String language;
  final String sentiment;
  final List<String> emotions;
  final String crisisRisk;
  final List<String> crisisTerms;
  final String summary;

  /// Model-estimated tone (sad / happy / tense ...). Null when the server has
  /// no tone signal for this entry (the transcript is still usable).
  final JournalTone? tone;

  const JournalTranscription({
    required this.transcript,
    required this.language,
    required this.sentiment,
    required this.emotions,
    required this.crisisRisk,
    required this.crisisTerms,
    required this.summary,
    this.tone,
  });

  bool get isHighRisk => crisisRisk == 'high';
  bool get isEmpty => transcript.trim().isEmpty;

  /// Maps the model's tone label onto the -1..1 score stored locally. The
  /// trained tone model's valence wins only when it actually produced a tone.
  double get sentimentScore {
    final t = tone;
    if (t != null && t.available) return t.valence;
    switch (sentiment) {
      case 'positive':
        return 1.0;
      case 'negative':
        return -1.0;
      case 'mixed':
        return 0.0;
      case 'neutral':
      default:
        return 0.0;
    }
  }

  /// Short, non-clinical label for the UI.
  String get sentimentLabel {
    switch (sentiment) {
      case 'positive':
        return 'Positive tone';
      case 'negative':
        return 'Heavy tone';
      case 'mixed':
        return 'Mixed feelings';
      default:
        return 'Neutral tone';
    }
  }

  factory JournalTranscription.fromJson(Map<String, dynamic> json) {
    List<String> stringList(Object? value) => value is List
        ? value
            .whereType<String>()
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    return JournalTranscription(
      transcript: (json['transcript'] as String? ?? '').trim(),
      language: (json['language'] as String? ?? 'und').trim(),
      sentiment: (json['sentiment'] as String? ?? 'neutral').trim(),
      emotions: stringList(json['emotions']),
      crisisRisk: (json['crisisRisk'] as String? ?? 'none').trim(),
      crisisTerms: stringList(json['crisisTerms']),
      summary: (json['summary'] as String? ?? '').trim(),
      tone: json['tone'] is Map
          ? JournalTone.fromJson(Map<String, dynamic>.from(json['tone'] as Map))
          : null,
    );
  }
}

/// A user-safe transcription failure.
class JournalTranscriptionException implements Exception {
  final String message;

  /// True when the server has no transcription provider configured, so the
  /// UI should offer "type a note instead" rather than a retry loop.
  final bool unavailable;

  const JournalTranscriptionException(this.message, {this.unavailable = false});

  @override
  String toString() => message;
}

/// Uploads a recording once for speech-to-text and returns the transcript.
///
/// The audio is never kept by the server. The app decides separately whether
/// to store the transcript locally and whether to share the text with the
/// patient's therapist.
class JournalTranscriptionService {
  static const int maxAudioBytes = 10 * 1024 * 1024; // matches backend limit
  static const Duration _timeout = Duration(seconds: 90);

  final http.Client _client;
  final TokenService _tokenService;
  final BackendApiService _backend;

  JournalTranscriptionService({
    http.Client? client,
    TokenService? tokenService,
    BackendApiService? backend,
  })  : _client = client ?? http.Client(),
        _tokenService = tokenService ?? TokenService(),
        _backend = backend ?? BackendApiService();

  /// Native helper: reads a saved WAV from disk and uploads it once.
  Future<JournalTranscription> transcribeFile(
    String filePath, {
    int durationSeconds = 0,
  }) async {
    if (kIsWeb) {
      throw const JournalTranscriptionException(
        'Use transcribeBytes for recordings captured in the browser.',
      );
    }

    final file = File(filePath);
    if (!file.existsSync()) {
      throw const JournalTranscriptionException(
        'The recording file could not be found on this phone.',
      );
    }

    return transcribeBytes(
      await file.readAsBytes(),
      fileName: filePath,
      durationSeconds: durationSeconds,
    );
  }

  /// Uploads a recording held in memory. Works on mobile and web; the bytes
  /// are sent once to the backend and never stored there.
  Future<JournalTranscription> transcribeBytes(
    Uint8List bytes, {
    String fileName = 'recording.wav',
    int durationSeconds = 0,
  }) async {
    if (bytes.isEmpty) {
      throw const JournalTranscriptionException(
        'That recording is empty. Please record again.',
      );
    }
    if (bytes.length > maxAudioBytes) {
      throw const JournalTranscriptionException(
        'This recording is too long to transcribe. Keep it under 5 minutes.',
      );
    }

    final headers = Map<String, String>.from(_tokenService.getAuthHeaders());
    if (!headers.containsKey('Authorization')) {
      throw const JournalTranscriptionException(
        'Please sign in again to transcribe your journal.',
      );
    }
    headers['Content-Type'] = 'application/json';

    final baseUrl = await _backend.resolveBaseUrl() ?? 'http://127.0.0.1:5000';

    http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$baseUrl/api/journal/transcribe'),
            headers: headers,
            body: jsonEncode({
              'audioBase64': base64Encode(bytes),
              'mimeType': _mimeTypeFor(fileName),
              'durationSeconds': durationSeconds,
            }),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const JournalTranscriptionException(
        'Transcription took too long. Please try again.',
      );
    } catch (_) {
      throw const JournalTranscriptionException(
        'Could not reach the transcription service. Check your connection and try again.',
      );
    }

    Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(response.body);
      body = decoded is Map<String, dynamic>
          ? decoded
          : Map<String, dynamic>.from(decoded as Map);
    } catch (_) {
      throw const JournalTranscriptionException(
        'The transcription service returned an unexpected response.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final result = JournalTranscription.fromJson(body);
      if (result.isEmpty) {
        throw const JournalTranscriptionException(
          'No speech was detected in this recording. You can type a note instead.',
        );
      }
      return result;
    }

    final message = (body['error'] as String?)?.trim();
    final code = body['code'] as String?;
    throw JournalTranscriptionException(
      message?.isNotEmpty == true
          ? message!
          : 'Transcription failed. Please try again.',
      unavailable:
          code == 'transcription_unavailable' || response.statusCode == 503,
    );
  }

  /// Re-estimates tone after the patient edits a transcript, or for a typed
  /// note. Sends text only (never audio). Returns null when the tone service is
  /// unavailable so saving the entry is never blocked.
  Future<JournalTone?> analyzeText(
    String text, {
    String? sentiment,
    List<String>? emotions,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) return null;

    final headers = Map<String, String>.from(_tokenService.getAuthHeaders());
    if (!headers.containsKey('Authorization')) return null;
    headers['Content-Type'] = 'application/json';

    final baseUrl = await _backend.resolveBaseUrl() ?? 'http://127.0.0.1:5000';

    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/api/journal/emotion'),
            headers: headers,
            body: jsonEncode({
              'text': clean,
              if (sentiment != null) 'sentiment': sentiment,
              if (emotions != null) 'emotions': emotions,
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      final tone = decoded['tone'];
      if (tone is! Map) return null;
      return JournalTone.fromJson(Map<String, dynamic>.from(tone));
    } catch (_) {
      return null;
    }
  }

  static String _mimeTypeFor(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.m4a') || lower.endsWith('.mp4')) return 'audio/mp4';
    if (lower.endsWith('.aac')) return 'audio/aac';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.webm')) return 'audio/webm';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.flac')) return 'audio/flac';
    return 'audio/mp4';
  }
}
