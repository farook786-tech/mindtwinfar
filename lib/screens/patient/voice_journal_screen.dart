import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../models/journal_tone.dart';
import '../../models/vocal_delivery.dart';
import '../../services/auth_service.dart';
import '../../services/journal_transcription_service.dart';
import '../../services/voice/vocal_delivery_service.dart';
import '../../services/voice/voice_audio.dart';
import '../../services/voice/voice_journal_store.dart';
import '../../services/voice/voice_paths.dart';

/// Voice journal with optional AI speech-to-text.
///
/// Audio is recorded and kept on this phone. A transcript can be generated
/// on demand (the recording is uploaded once, transcribed, and discarded by
/// the backend) and the patient chooses whether that text is shared with
/// their therapist. The audio itself is never uploaded or shared.
class VoiceJournalScreen extends StatefulWidget {
  const VoiceJournalScreen({super.key});

  @override
  State<VoiceJournalScreen> createState() => _VoiceJournalScreenState();
}

class _VoiceJournalScreenState extends State<VoiceJournalScreen> {
  static const int _maxRecordingSeconds = 5 * 60;

  late final AudioRecorder _recorder;
  late final AudioPlayer _audioPlayer;
  late final VoiceJournalStore _store;
  late final AuthService _authService;
  late final JournalTranscriptionService _transcriptionService;
  late final VocalDeliveryService _vocalService;

  StreamSubscription<void>? _playerCompleteSub;

  bool _isRecording = false;
  int _recordingDuration = 0;
  List<Map<String, dynamic>> _journals = [];
  String? _playingId;
  bool _isPlaying = false;
  String? _busyJournalId;
  Timer? _recordingTimer;

  @override
  void initState() {
    super.initState();
    _recorder = AudioRecorder();
    _audioPlayer = AudioPlayer();
    _store = VoiceJournalStore.create();
    _authService = AuthService();
    _transcriptionService = JournalTranscriptionService();
    _vocalService = VocalDeliveryService();
    _playerCompleteSub = _audioPlayer.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _playingId = null;
      });
    });
    _loadJournals();
  }

  // --------------------------------------------------------------- recording

  Future<void> _startRecording() async {
    if (kIsWeb) {
      // The browser recorder needs a secure context (HTTPS or localhost) and
      // microphone permission; both are requested by the recorder itself.
      final supported =
          await _recorder.isEncoderSupported(AudioEncoder.wav);
      if (!supported) {
        _snack('This browser cannot record WAV audio. Try Chrome or Edge.');
        return;
      }
    }
    try {
      if (!await _recorder.hasPermission()) {
        _snack('Microphone permission denied');
        return;
      }

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final path = await newVoiceJournalPath(timestamp);

      // 16 kHz mono WAV: the same samples feed the on-device delivery model and
      // the one-off speech-to-text upload, so no second recording is needed.
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: path,
      );

      setState(() {
        _isRecording = true;
        _recordingDuration = 0;
      });
      _startTimer();
    } catch (e) {
      debugPrint('Recording error: $e');
      _snack('Error starting recording: $e');
    }
  }

  Future<void> _stopRecording() async {
    if (!_isRecording) return;
    String? source;
    try {
      source = await _recorder.stop();
    } catch (e) {
      debugPrint('Recorder stop failed: $e');
    }
    _stopTimer();
    if (mounted) setState(() => _isRecording = false);
    if (source == null) return;

    // On the web the recorder returns a blob: URL; read its bytes now so the
    // same review sheet and on-device analysis work in the browser. The audio
    // stays in memory for this session only.
    final Uint8List? webBytes = kIsWeb ? await readVoiceAudio(source) : null;
    if (kIsWeb && webBytes == null) {
      await deleteVoiceAudio(source);
      if (!mounted) return;
      _snack('Could not read the recording. Please try again.');
      return;
    }

    final duration = _recordingDuration;
    if (duration < 1) {
      await deleteVoiceAudio(source);
      if (!mounted) return;
      _snack('That was too short — hold on a little longer.');
      return;
    }

    if (!mounted) return;
    final draft = await showModalBottomSheet<_JournalDraft>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: AppTheme.cardDark,
      builder: (_) => _JournalReviewSheet(
        filePath: source!,
        audioBytes: webBytes,
        durationSeconds: duration,
        transcriptionService: _transcriptionService,
        vocalService: _vocalService,
      ),
    );

    if (draft == null) {
      await deleteVoiceAudio(source);
      return;
    }
    await _persistRecording(
      source: source,
      audioBytes: webBytes,
      duration: duration,
      draft: draft,
    );
    if (kIsWeb) await deleteVoiceAudio(source);
  }

  Future<void> _persistRecording({
    required String source,
    required Uint8List? audioBytes,
    required int duration,
    required _JournalDraft draft,
  }) async {
    final userId = _authService.currentUserId;
    if (userId == null) {
      _snack('Please sign in again to save your journal.');
      return;
    }

    final text = draft.text.trim();
    final localId = const Uuid().v4();
    final tone = draft.tone;
    // On the web the audio is not persisted; keep a synthetic .wav reference
    // so the entry still advertises that it came from a recording.
    final filePath = kIsWeb ? 'web:$localId.wav' : source;

    var savedLocally = false;
    try {
      await _store.insert(
        id: localId,
        patientId: userId,
        filePath: filePath,
        audioBytes: audioBytes,
        transcription: text,
        duration: duration,
        date: DateTime.now().toIso8601String(),
        sentimentScore: draft.sentimentScore,
        language: draft.language,
        crisisRisk: draft.crisisRisk,
        emotion: tone != null && tone.available ? tone.primary : null,
        emotionConfidence:
            tone != null && tone.available ? tone.confidence : null,
        valence: tone != null && tone.available ? tone.valence : null,
        arousal: tone != null && tone.available ? tone.arousal : null,
        toneSource: tone?.source,
        toneMixed: tone?.mixed ?? false,
        vocalDelivery:
            draft.vocal == null ? null : jsonEncode(draft.vocal!.toJson()),
      );
      savedLocally = true;
    } catch (e) {
      debugPrint('Local voice journal save failed: $e');
    }

    String? cloudStatus;
    if (draft.share) {
      cloudStatus = await _saveToFirestore(
        patientId: userId,
        localId: localId,
        text: text,
        draft: draft,
        durationSeconds: duration,
        createOnly: true,
      );
      if (savedLocally && cloudStatus.startsWith('Shared')) {
        await _store.markShared(localId);
      }
    }

    await _loadJournals();
    if (!mounted) return;

    final parts = <String>[
      savedLocally
          ? (kIsWeb
              ? 'Voice journal saved in this browser.'
              : 'Voice journal saved on this device.')
          : (kIsWeb
              ? 'Could not save the recording in this browser.'
              : 'Could not save the recording on this device.'),
      if (cloudStatus != null) cloudStatus,
    ];
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(parts.join(' ')),
        backgroundColor:
            savedLocally ? const Color(0xFF22c55e) : AppTheme.riskRed,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  /// Writes the transcript (never the audio) to `journal_entries`.
  Future<String> _saveToFirestore({
    required String patientId,
    required String localId,
    required String text,
    required _JournalDraft draft,
    required int durationSeconds,
    required bool createOnly,
  }) async {
    final therapistId = await _authService.loadTherapistId();
    final ref =
        FirebaseFirestore.instance.collection('journal_entries').doc(localId);
    final tone = draft.tone;
    final toneUsable = tone != null && tone.available;
    // Rules allow an existing entry to change only its transcript / tone
    // fields; the audio and ownership metadata are create-only.
    final transcriptFields = <String, dynamic>{
      'transcript': text.isEmpty ? null : text,
      if (draft.language != null) 'language': draft.language,
      if (draft.sentiment != null) 'sentiment': draft.sentiment,
      if (draft.crisisRisk != null) 'crisisRisk': draft.crisisRisk,
      if (draft.transcribed) 'transcribedAt': FieldValue.serverTimestamp(),
      if (toneUsable) ...{
        'emotion': tone.primary,
        'emotionConfidence': tone.confidence,
        'valence': tone.valence,
        'arousal': tone.arousal,
        'toneSource': tone.source,
        'toneMixed': tone.mixed,
        if (tone.modelVersion.isNotEmpty) 'toneModelVersion': tone.modelVersion,
        'toneUpdatedAt': FieldValue.serverTimestamp(),
      },
    };
    final createFields = <String, dynamic>{
      'durationSeconds': durationSeconds,
      'hasAudio': true,
      'audioUploaded': false,
      // Deliberately no vocal-delivery fields: acoustic analysis is on-device
      // only and is never written to Firestore.
      ...transcriptFields,
    };

    try {
      final existing = createOnly ? await ref.get() : null;
      if (existing != null && existing.exists) {
        // A transcript refresh for an entry that was already shared.
        await ref.update(transcriptFields).timeout(const Duration(seconds: 8));
      } else {
        final write = ref.set({
          'patientId': patientId,
          'therapistId': therapistId,
          'source': 'voice_journal',
          'text': text,
          'createdAt': FieldValue.serverTimestamp(),
          'clientCreatedAt': Timestamp.now(),
          ...createFields,
        });
        await write.timeout(const Duration(seconds: 8));
      }
      return therapistId == null
          ? 'You are not linked to a therapist, so nobody else can see it.'
          : 'Shared with your therapist.';
    } on TimeoutException {
      unawaited(ref.set({
        'patientId': patientId,
        'therapistId': therapistId,
        'source': 'voice_journal',
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
        'clientCreatedAt': Timestamp.now(),
        ...createFields,
      }).catchError(
          (Object e) => debugPrint('Queued journal sync failed: $e')));
      return 'It will be shared with your therapist when you are back online.';
    } catch (e) {
      debugPrint('journal_entries write failed: $e');
      return 'It could not be shared with your therapist.';
    }
  }

  // ------------------------------------------------------------ saved entries

  Future<void> _loadJournals() async {
    try {
      final userId = _authService.currentUserId;
      if (userId == null) return;
      final journals = await _store.list(userId);
      if (!mounted) return;
      setState(() => _journals = journals);
    } catch (e) {
      debugPrint('Error loading journals: $e');
    }
  }

  Future<void> _transcribeEntry(Map<String, dynamic> journal) async {
    final id = journal['id'] as String?;
    final path = journal['filePath'] as String?;
    if (id == null || path == null || path.isEmpty) return;
    if (kIsWeb) {
      _snack(
        'The browser does not keep the audio after saving, so this entry cannot '
        'be transcribed again. Record a new entry to get a transcript.',
      );
      return;
    }

    setState(() => _busyJournalId = id);
    try {
      final result = await _transcriptionService.transcribeFile(
        path,
        durationSeconds: (journal['duration'] as num?)?.toInt() ?? 0,
      );

      final tone = result.tone;
      final toneUsable = tone != null && tone.available;

      await _store.updateTranscript(
        id,
        transcription: result.transcript,
        sentimentScore: result.sentimentScore,
        language: result.language,
        crisisRisk: result.crisisRisk,
        emotion: toneUsable ? tone.primary : null,
        emotionConfidence: toneUsable ? tone.confidence : null,
        valence: toneUsable ? tone.valence : null,
        arousal: toneUsable ? tone.arousal : null,
        toneSource: tone?.source,
        toneMixed: tone?.mixed,
      );

      // If the text was already shared, refresh the server copy. Rules only
      // allow the transcript fields to change, and only for the owner.
      if ((journal['shared'] as num?)?.toInt() == 1) {
        try {
          await FirebaseFirestore.instance
              .collection('journal_entries')
              .doc(id)
              .update({
            'transcript': result.transcript,
            'language': result.language,
            'sentiment': result.sentiment,
            'crisisRisk': result.crisisRisk,
            'transcribedAt': FieldValue.serverTimestamp(),
            if (toneUsable) ...{
              'emotion': tone.primary,
              'emotionConfidence': tone.confidence,
              'valence': tone.valence,
              'arousal': tone.arousal,
              'toneSource': tone.source,
              'toneMixed': tone.mixed,
              if (tone.modelVersion.isNotEmpty)
                'toneModelVersion': tone.modelVersion,
              'toneUpdatedAt': FieldValue.serverTimestamp(),
            },
          });
        } catch (e) {
          debugPrint('Shared transcript refresh failed: $e');
        }
      }

      await _loadJournals();
      if (!mounted) return;
      _snack(result.isHighRisk
          ? 'Transcribed. If you are in danger, call 112 or Tele-MANAS 14416.'
          : 'Transcript added.');
    } catch (e) {
      if (!mounted) return;
      _snack(e is JournalTranscriptionException
          ? e.message
          : 'Could not transcribe this recording.');
    } finally {
      if (mounted) setState(() => _busyJournalId = null);
    }
  }

  Future<void> _shareEntry(Map<String, dynamic> journal) async {
    final id = journal['id'] as String?;
    final userId = _authService.currentUserId;
    final text = (journal['transcription'] as String? ?? '').trim();
    if (id == null || userId == null) return;
    if (text.isEmpty) {
      _snack(
          'Transcribe the recording (or record again with a note) before sharing.');
      return;
    }

    setState(() => _busyJournalId = id);
    try {
      var tone = _toneFromJournalRow(journal);
      // Older entries may have a transcript but no tone yet. Estimate it from
      // the words (never the audio) before sharing; failure is non-fatal.
      if (tone == null || !tone.available) {
        tone = await _transcriptionService.analyzeText(text);
      }
      final draft = _JournalDraft(
        text: text,
        share: true,
        language: journal['language'] as String?,
        sentiment: null,
        crisisRisk: journal['crisisRisk'] as String?,
        sentimentScore: (journal['sentimentScore'] as num?)?.toDouble() ?? 0.0,
        transcribed: true,
        tone: tone,
      );
      if (tone != null && tone.available) {
        await _store.updateTranscript(
          id,
          transcription: text,
          sentimentScore: tone.valence,
          language: journal['language'] as String?,
          crisisRisk: journal['crisisRisk'] as String?,
          emotion: tone.primary,
          emotionConfidence: tone.confidence,
          valence: tone.valence,
          arousal: tone.arousal,
          toneSource: tone.source,
          toneMixed: tone.mixed,
        );
      }
      final status = await _saveToFirestore(
        patientId: userId,
        localId: id,
        text: text,
        draft: draft,
        durationSeconds: (journal['duration'] as num?)?.toInt() ?? 0,
        createOnly: true,
      );
      if (status.startsWith('Shared') ||
          status.startsWith('You are not linked')) {
        await _store.markShared(id);
      }
      await _loadJournals();
      if (!mounted) return;
      _snack(status);
    } finally {
      if (mounted) setState(() => _busyJournalId = null);
    }
  }

  /// Re-estimates tone from the saved transcript (text only, never audio).
  /// Used for entries saved before tone existed, or after the patient edited
  /// their words by hand.
  Future<void> _analyzeTone(Map<String, dynamic> journal) async {
    final id = journal['id'] as String?;
    final text = (journal['transcription'] as String? ?? '').trim();
    if (id == null) return;
    if (text.isEmpty) {
      _snack('Add a transcript or note before estimating tone.');
      return;
    }

    setState(() => _busyJournalId = id);
    try {
      final tone = await _transcriptionService.analyzeText(
        text,
        sentiment: journal['sentiment'] as String?,
      );
      if (tone == null || !tone.available) {
        if (mounted) {
          _snack('Could not estimate tone right now. Please try again.');
        }
        return;
      }

      await _store.updateTranscript(
        id,
        transcription: text,
        sentimentScore: tone.valence,
        emotion: tone.primary,
        emotionConfidence: tone.confidence,
        valence: tone.valence,
        arousal: tone.arousal,
        toneSource: tone.source,
        toneMixed: tone.mixed,
      );

      if ((journal['shared'] as num?)?.toInt() == 1) {
        try {
          await FirebaseFirestore.instance
              .collection('journal_entries')
              .doc(id)
              .update({
            'emotion': tone.primary,
            'emotionConfidence': tone.confidence,
            'valence': tone.valence,
            'arousal': tone.arousal,
            'toneSource': tone.source,
            'toneMixed': tone.mixed,
            if (tone.modelVersion.isNotEmpty)
              'toneModelVersion': tone.modelVersion,
            'toneUpdatedAt': FieldValue.serverTimestamp(),
          });
        } catch (e) {
          debugPrint('Shared tone refresh failed: $e');
        }
      }

      await _loadJournals();
      if (mounted) _snack('Tone updated from your words.');
    } finally {
      if (mounted) setState(() => _busyJournalId = null);
    }
  }

  /// Re-runs the on-device delivery analysis for a saved recording. Audio is
  /// read locally and never uploaded; nothing is sent to Firestore.
  Future<void> _analyzeVocalDelivery(Map<String, dynamic> journal) async {
    final id = journal['id'] as String?;
    final path = journal['filePath'] as String?;
    if (id == null || path == null || path.isEmpty) return;
    if (kIsWeb) {
      _snack(
        'The browser does not keep the audio after saving, so this entry cannot '
        'be re-analysed. Record a new entry to see its delivery readout.',
      );
      return;
    }

    final bytes = await readVoiceAudio(path);
    if (bytes == null) {
      _snack('Audio file not found');
      return;
    }

    setState(() => _busyJournalId = id);
    try {
      final result = await _vocalService.analyseBytes(bytes);
      await _store.updateVocalDelivery(
        id,
        jsonEncode(result.toJson()),
      );
      await _loadJournals();
      if (!mounted) return;
      _snack(
        result.available
            ? 'Vocal delivery updated on this device.'
            : result.reasonText,
      );
    } catch (e) {
      debugPrint('Vocal delivery analysis failed: $e');
      if (mounted) _snack('Could not analyse this recording on this phone.');
    } finally {
      if (mounted) setState(() => _busyJournalId = null);
    }
  }

  /// Rebuilds the local vocal-delivery readout from the `voice_journals` row.
  static VocalDeliveryResult? _vocalFromJournalRow(Map<String, dynamic> row) {
    final raw = row['vocalDelivery'] as String?;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return VocalDeliveryResult.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (e) {
      debugPrint('Stored vocal delivery JSON was invalid: $e');
    }
    return null;
  }

  /// Rebuilds a [JournalTone] from the local `voice_journals` row.
  static JournalTone? _toneFromJournalRow(Map<String, dynamic> row) {
    final primary = row['emotion'] as String?;
    if (primary == null || primary.isEmpty) return null;
    final confidence =
        ((row['emotionConfidence'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0);
    final safePrimary =
        JournalTone.labels.contains(primary) ? primary : 'neutral';
    return JournalTone(
      primary: safePrimary,
      confidence: confidence.toDouble(),
      valence: ((row['valence'] as num?)?.toDouble() ?? 0.0)
          .clamp(-1.0, 1.0)
          .toDouble(),
      arousal: ((row['arousal'] as num?)?.toDouble() ?? 0.3)
          .clamp(0.0, 1.0)
          .toDouble(),
      mixed: (row['toneMixed'] as num?)?.toInt() == 1,
      emotions: [JournalEmotionScore(safePrimary, confidence.toDouble())],
      source: (row['toneSource'] as String? ?? 'ml_model'),
      modelVersion: '',
    );
  }

  Future<void> _deleteEntry(Map<String, dynamic> journal) async {
    final id = journal['id'] as String?;
    final path = journal['filePath'] as String?;
    if (id == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Delete this journal?'),
        content: const Text(
          'The recording and its transcript will be removed from this phone. '
          'If you shared it, the text copy with your therapist is removed too.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.riskRed),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      if (path != null && path.isNotEmpty) await deleteVoiceAudio(path);
      await _store.delete(id);
      try {
        await FirebaseFirestore.instance
            .collection('journal_entries')
            .doc(id)
            .delete();
      } catch (e) {
        debugPrint('Remote journal delete failed: $e');
      }
      await _loadJournals();
      if (mounted) _snack('Journal deleted.');
    } catch (e) {
      if (mounted) _snack('Could not delete this journal: $e');
    }
  }

  // ------------------------------------------------------------------ player

  Future<void> _playJournal(
    Map<String, dynamic> journal,
    String journalId,
  ) async {
    final filePath = journal['filePath'] as String? ?? '';
    if (filePath.isEmpty) {
      _snack('Audio is not available for this entry');
      return;
    }
    try {
      if (_playingId == journalId && _isPlaying) {
        await _audioPlayer.stop();
        if (!mounted) return;
        setState(() {
          _isPlaying = false;
          _playingId = null;
        });
        return;
      }

      // Web entries have no stored audio; native entries play from their file.
      final bytes = kIsWeb ? await readVoiceAudio(filePath) : null;
      if (kIsWeb && bytes == null) {
        _snack(
          'The browser does not keep the audio after saving. Record a new '
          'entry to listen again.',
        );
        return;
      }

      await _audioPlayer.stop();
      if (kIsWeb) {
        await _audioPlayer.play(BytesSource(bytes!));
      } else {
        await _audioPlayer.play(DeviceFileSource(filePath));
      }
      if (!mounted) return;
      setState(() {
        _isPlaying = true;
        _playingId = journalId;
      });
    } catch (e) {
      _snack('Error playing audio: $e');
    }
  }

  // ------------------------------------------------------------------- timer

  void _startTimer() {
    _recordingTimer?.cancel();
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isRecording || !mounted) return;
      setState(() => _recordingDuration++);
      if (_recordingDuration >= _maxRecordingSeconds) {
        unawaited(_stopRecording());
      }
    });
  }

  void _stopTimer() {
    _recordingTimer?.cancel();
    _recordingTimer = null;
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }

  // -------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Voice Journal'),
        backgroundColor: AppTheme.backgroundDark,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Column(
                children: [
                  Text(
                    '🎙️ Voice Journal',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Speak freely. We can turn it into text you can keep, edit or share.',
                    style: TextStyle(
                      color: AppColors.ink.withValues(alpha: 0.6),
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 36),
            Center(
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _isRecording ? _stopRecording : _startRecording,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 150,
                      height: 150,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            (_isRecording
                                    ? AppTheme.riskRed
                                    : AppTheme.primaryIndigo)
                                .withValues(alpha: 0.8),
                            (_isRecording
                                    ? AppTheme.riskRed
                                    : AppTheme.primaryIndigo)
                                .withValues(alpha: 0.3),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (_isRecording
                                    ? AppTheme.riskRed
                                    : AppTheme.primaryIndigo)
                                .withValues(alpha: 0.5),
                            blurRadius: 30,
                            spreadRadius: _isRecording ? 10 : 5,
                          ),
                        ],
                      ),
                      child: Icon(
                        _isRecording ? Icons.stop : Icons.mic,
                        size: 60,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (_isRecording)
                    Text(
                      _formatDuration(_recordingDuration),
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.riskRed,
                        fontFamily: 'monospace',
                      ),
                    )
                  else
                    Text(
                      'Tap to record',
                      style: TextStyle(fontSize: 16, color: AppColors.ink60),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    kIsWeb
                        ? 'Up to 5 minutes · analysed in your browser'
                        : 'Up to 5 minutes · audio stays on this phone',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.ink.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 36),
            if (_journals.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Recent Entries',
                      style: Theme.of(context).textTheme.titleLarge),
                  Text(
                    '${_journals.length}',
                    style: TextStyle(color: AppColors.ink60, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ..._journals.take(20).map(_buildEntryCard),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEntryCard(Map<String, dynamic> journal) {
    final id = journal['id'] as String? ?? '';
    final transcript = (journal['transcription'] as String? ?? '').trim();
    final duration = (journal['duration'] as num?)?.toInt() ?? 0;
    final language = journal['language'] as String?;
    final crisisRisk = journal['crisisRisk'] as String?;
    final shared = (journal['shared'] as num?)?.toInt() == 1;
    final isBusy = _busyJournalId == id;
    final tone = _toneFromJournalRow(journal);
    final vocal = _vocalFromJournalRow(journal);
    final isWav =
        (journal['filePath'] as String? ?? '').toLowerCase().endsWith('.wav');

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => _playJournal(journal, id),
                child: Icon(
                  _playingId == id && _isPlaying
                      ? Icons.pause_circle
                      : Icons.play_circle,
                  color: AppTheme.primaryIndigo,
                  size: 30,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _formatDate(journal['date']),
                  style: TextStyle(
                    color: AppColors.ink.withValues(alpha: 0.6),
                    fontSize: 12,
                  ),
                ),
              ),
              if (shared)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.safeGreen.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Shared',
                    style: TextStyle(color: AppTheme.safeGreen, fontSize: 10),
                  ),
                ),
              PopupMenuButton<String>(
                color: AppTheme.cardDark,
                enabled: !isBusy,
                onSelected: (action) {
                  if (action == 'transcribe') _transcribeEntry(journal);
                  if (action == 'tone') _analyzeTone(journal);
                  if (action == 'vocal') _analyzeVocalDelivery(journal);
                  if (action == 'share') _shareEntry(journal);
                  if (action == 'delete') _deleteEntry(journal);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                      value: 'transcribe', child: Text('Transcribe with AI')),
                  if (isWav && (vocal == null || !vocal.available))
                    const PopupMenuItem(
                        value: 'vocal', child: Text('Describe vocal delivery')),
                  if (transcript.isNotEmpty &&
                      (tone == null || !tone.available))
                    const PopupMenuItem(
                        value: 'tone', child: Text('Estimate tone from words')),
                  if (!shared)
                    const PopupMenuItem(
                        value: 'share', child: Text('Share with therapist')),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (isBusy)
            Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text('Working…',
                    style: TextStyle(color: AppColors.ink60, fontSize: 13)),
              ],
            )
          else
            Text(
              transcript.isEmpty
                  ? 'No transcript yet — tap ⋮ to transcribe.'
                  : transcript,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: transcript.isEmpty
                    ? AppColors.ink.withValues(alpha: 0.45)
                    : AppColors.ink70,
                fontSize: 13,
                fontStyle:
                    transcript.isEmpty ? FontStyle.italic : FontStyle.normal,
              ),
            ),
          const SizedBox(height: 8),
          if (!isBusy && tone != null && tone.available) ...[
            _ToneSummary(tone: tone),
            const SizedBox(height: 8),
          ],
          if (!isBusy && vocal != null && vocal.available) ...[
            _VocalSummary(result: vocal, detailed: false),
            const SizedBox(height: 8),
          ],
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                '⏱️ ${_formatDuration(duration)}',
                style: TextStyle(
                  color: AppColors.ink.withValues(alpha: 0.5),
                  fontSize: 11,
                ),
              ),
              if (language != null && language.isNotEmpty && language != 'und')
                Text(
                  '🌐 $language',
                  style: TextStyle(
                    color: AppColors.ink.withValues(alpha: 0.5),
                    fontSize: 11,
                  ),
                ),
              if (crisisRisk == 'high')
                Text(
                  '⚠️ Heavy moment',
                  style: TextStyle(color: AppTheme.riskRed, fontSize: 11),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _stopTimer();
    _playerCompleteSub?.cancel();
    _recorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  static String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  static String _formatDate(Object? raw) {
    final parsed = DateTime.tryParse(raw?.toString() ?? '');
    if (parsed == null) return 'Unknown date';
    final local = parsed.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.day} ${months[local.month - 1]} · $hh:$mm';
  }
}

/// What the patient chose in the review sheet.
class _JournalDraft {
  final String text;
  final bool share;
  final String? language;
  final String? sentiment;
  final String? crisisRisk;
  final double sentimentScore;
  final bool transcribed;
  final JournalTone? tone;
  final VocalDeliveryResult? vocal;

  const _JournalDraft({
    required this.text,
    required this.share,
    this.language,
    this.sentiment,
    this.crisisRisk,
    this.sentimentScore = 0.0,
    this.transcribed = false,
    this.tone,
    this.vocal,
  });
}

/// Post-recording sheet: optional AI transcription, editable text, share choice.
class _JournalReviewSheet extends StatefulWidget {
  final String filePath;

  /// Bytes captured in the browser (null on native, where [filePath] is read).
  final Uint8List? audioBytes;
  final int durationSeconds;
  final JournalTranscriptionService transcriptionService;
  final VocalDeliveryService vocalService;

  const _JournalReviewSheet({
    required this.filePath,
    required this.durationSeconds,
    required this.transcriptionService,
    required this.vocalService,
    this.audioBytes,
  });

  @override
  State<_JournalReviewSheet> createState() => _JournalReviewSheetState();
}

class _JournalReviewSheetState extends State<_JournalReviewSheet> {
  final TextEditingController _controller = TextEditingController();
  bool _transcribing = false;
  bool _share = true;
  String? _error;
  JournalTranscription? _result;
  JournalTone? _tone;
  bool _analyzingTone = false;
  Timer? _toneDebounce;
  VocalDeliveryResult? _vocal;
  bool _analysingVocal = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    if (widget.audioBytes != null ||
        widget.filePath.toLowerCase().endsWith('.wav')) {
      _analysingVocal = true;
      unawaited(_analyseVocal());
    }
  }

  /// Describes how the entry was spoken. On mobile the WAV is read from this
  /// device; in the browser the bytes are already in memory. Non-fatal:
  /// transcription and saving work even if this fails.
  Future<void> _analyseVocal() async {
    try {
      final bytes = widget.audioBytes ?? await readVoiceAudio(widget.filePath);
      if (bytes == null) return;
      final result = await widget.vocalService.analyseBytes(bytes);
      if (!mounted) return;
      setState(() => _vocal = result);
    } catch (e) {
      debugPrint('On-device delivery analysis failed: $e');
    } finally {
      if (mounted) setState(() => _analysingVocal = false);
    }
  }

  /// Re-estimate tone shortly after the patient stops typing. Runs on text
  /// only; if the service is down the existing tone is kept.
  void _onTextChanged() {
    final text = _controller.text.trim();
    _toneDebounce?.cancel();
    if (text.isEmpty) {
      if (_tone != null) setState(() => _tone = null);
      return;
    }
    _toneDebounce = Timer(const Duration(milliseconds: 900), () {
      _analyzeTone(text);
    });
  }

  Future<void> _analyzeTone(String text) async {
    if (_analyzingTone) return;
    if (mounted) setState(() => _analyzingTone = true);
    try {
      final tone = await widget.transcriptionService.analyzeText(
        text,
        sentiment: _result?.sentiment,
        emotions: _result?.emotions,
      );
      if (!mounted) return;
      if (tone != null && tone.available) setState(() => _tone = tone);
    } finally {
      if (mounted) setState(() => _analyzingTone = false);
    }
  }

  Future<void> _transcribe() async {
    setState(() {
      _transcribing = true;
      _error = null;
    });
    try {
      final bytes = widget.audioBytes;
      final result = bytes != null
          ? await widget.transcriptionService.transcribeBytes(
              bytes,
              fileName: 'recording.wav',
              durationSeconds: widget.durationSeconds,
            )
          : await widget.transcriptionService.transcribeFile(
              widget.filePath,
              durationSeconds: widget.durationSeconds,
            );
      if (!mounted) return;
      _controller.text = result.transcript;
      setState(() {
        _result = result;
        if (result.tone != null && result.tone!.available) _tone = result.tone;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is JournalTranscriptionException
            ? e.message
            : 'Could not transcribe this recording. You can type a note instead.';
      });
    } finally {
      if (mounted) setState(() => _transcribing = false);
    }
  }

  void _save() {
    final result = _result;
    Navigator.pop(
      context,
      _JournalDraft(
        text: _controller.text,
        share: _share,
        language: result?.language,
        sentiment: result?.sentiment,
        crisisRisk: result?.crisisRisk,
        sentimentScore: _tone?.valence ?? result?.sentimentScore ?? 0.0,
        transcribed: result != null,
        tone: _tone ?? result?.tone,
        vocal: _vocal,
      ),
    );
  }

  @override
  void dispose() {
    _toneDebounce?.cancel();
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final tone = _tone ?? result?.tone;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 18 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Review your entry',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Text(
                  _VoiceJournalScreenState._formatDuration(
                      widget.durationSeconds),
                  style: TextStyle(color: AppColors.ink60, fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'AI transcription is optional. You can edit the text before saving.',
              style: TextStyle(
                  color: AppColors.ink.withValues(alpha: 0.55), fontSize: 12),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              maxLines: 6,
              maxLength: 10000,
              enabled: !_transcribing,
              style: const TextStyle(height: 1.4),
              decoration: const InputDecoration(
                hintText:
                    'Your words will appear here after transcription — or type a note.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: _transcribing ? null : _transcribe,
              icon: _transcribing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.graphic_eq),
              label: Text(
                _transcribing
                    ? 'Transcribing…'
                    : result == null
                        ? 'Transcribe with AI (English, Hindi, Hinglish…)'
                        : 'Transcribe again',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: AppTheme.riskRed, fontSize: 12),
              ),
            ],
            if (result != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _Chip(
                      icon: Icons.translate,
                      label: result.language.toUpperCase()),
                  _Chip(icon: Icons.mood, label: result.sentimentLabel),
                  if (result.emotions.isNotEmpty)
                    _Chip(
                        icon: Icons.psychology_alt,
                        label: result.emotions.take(3).join(', ')),
                ],
              ),
              if (result.isHighRisk) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.riskRed.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: AppTheme.riskRed.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    'This sounds really heavy. If you are in danger, call 112 now or '
                    'Tele-MANAS 14416 (free, 24×7). You are not alone.',
                    style: TextStyle(
                        color: AppTheme.riskRed, fontSize: 12, height: 1.4),
                  ),
                ),
              ],
            ],
            if (tone != null && tone.available) ...[
              const SizedBox(height: 12),
              _ToneSummary(tone: tone),
            ] else if (_analyzingTone) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Reading the tone of your words…',
                    style: TextStyle(color: AppColors.ink60, fontSize: 12),
                  ),
                ],
              ),
            ],
            if (_analysingVocal) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    kIsWeb
                        ? 'Listening to how you spoke — in this browser…'
                        : 'Listening to how you spoke — on this device…',
                    style: TextStyle(color: AppColors.ink60, fontSize: 12),
                  ),
                ],
              ),
            ] else if (_vocal != null && _vocal!.available) ...[
              const SizedBox(height: 12),
              _VocalSummary(result: _vocal!, detailed: true),
            ],
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _share,
              onChanged: (v) => setState(() => _share = v ?? false),
              title: const Text('Share the text with my therapist'),
              subtitle: Text(
                kIsWeb
                    ? 'Only the transcript/note is shared. The audio is analysed '
                        'in this browser and never uploaded.'
                    : 'Only the transcript/note is shared. The audio stays on '
                        'this phone.',
              ),
            ),
            const SizedBox(height: 4),
            Text(
              kIsWeb
                  ? 'Transcription is used once to convert speech to text. The '
                      'recording is not stored on our servers. Tone is estimated '
                      'from your words only — never from your voice — and is not '
                      'a diagnosis. Vocal delivery is analysed in this browser; '
                      'the audio is not kept after you save.'
                  : 'Transcription is used once to convert speech to text. The '
                      'recording is not stored on our servers. Tone is estimated '
                      'from your words only — never from your voice — and is not '
                      'a diagnosis. Vocal delivery is analysed on this phone and '
                      'stays on this phone.',
              style: TextStyle(
                color: AppColors.ink.withValues(alpha: 0.4),
                fontSize: 11,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: _transcribing
                        ? null
                        : () => Navigator.pop(context, null),
                    child: const Text('Discard'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _transcribing ? null : _save,
                    child: const Text('Save entry'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact, non-diagnostic tone readout: emotion + mood + tension.
class _ToneSummary extends StatelessWidget {
  final JournalTone tone;

  const _ToneSummary({required this.tone});

  Color get _accent {
    switch (tone.primary) {
      case 'happy':
      case 'hopeful':
      case 'calm':
        return AppTheme.safeGreen;
      case 'anxious':
      case 'angry':
        return AppTheme.riskRed;
      case 'neutral':
        return AppColors.ink60;
      default:
        return AppTheme.warningAmber;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _Chip(
              icon: Icons.mood,
              label: '${tone.emoji} ${tone.label}',
              color: _accent,
            ),
            _Chip(icon: Icons.insights, label: 'Mood: ${tone.moodLabel}'),
            _Chip(icon: Icons.bolt, label: 'Tension: ${tone.tensionLabel}'),
            if (tone.mixed)
              const _Chip(icon: Icons.merge, label: 'Mixed feelings'),
          ],
        ),
        const SizedBox(height: 8),
        _ToneMeter(
          label: 'Mood',
          value: tone.moodPercent,
          color: _accent,
          lowLabel: 'Low',
          highLabel: 'Good',
        ),
        const SizedBox(height: 6),
        _ToneMeter(
          label: 'Tension',
          value: tone.tensionPercent,
          color: tone.tensionPercent >= 60 ? AppTheme.riskRed : AppColors.info,
          lowLabel: 'Calm',
          highLabel: 'Tense',
        ),
        const SizedBox(height: 6),
        Text(
          'Estimated from your words, not your voice. Not a diagnosis.',
          style: TextStyle(
            color: AppColors.ink.withValues(alpha: 0.4),
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}

/// Compact, on-device readout of *how* the entry was spoken.
class _VocalSummary extends StatelessWidget {
  final VocalDeliveryResult result;
  final bool detailed;

  const _VocalSummary({required this.result, required this.detailed});

  static Color colorFor(String label) {
    switch (label) {
      case 'calm':
        return AppTheme.safeGreen;
      case 'animated':
        return AppTheme.warningAmber;
      case 'tense':
        return AppTheme.riskRed;
      case 'low':
      default:
        return AppColors.info;
    }
  }

  static String shortLabel(String label) {
    switch (label) {
      case 'animated':
        return 'Animated';
      case 'tense':
        return 'Tense';
      case 'low':
        return 'Low';
      case 'calm':
      default:
        return 'Calm';
    }
  }

  static String _flagLabel(String flag) {
    switch (flag) {
      case 'noisy':
        return 'Background noise';
      case 'quiet':
        return 'Very quiet';
      case 'clipped':
        return 'Distorted';
      case 'mostly_silent':
        return 'Mostly silent';
      case 'short':
        return 'Short';
      case 'long_pauses':
        return 'Long pauses';
      default:
        return flag;
    }
  }

  static IconData _flagIcon(String flag) {
    switch (flag) {
      case 'noisy':
        return Icons.graphic_eq;
      case 'quiet':
        return Icons.volume_mute;
      case 'clipped':
        return Icons.warning_amber;
      case 'mostly_silent':
        return Icons.mic_off;
      case 'short':
        return Icons.timer_outlined;
      case 'long_pauses':
        return Icons.pause_circle_outline;
      default:
        return Icons.info_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final quality = result.quality;
    final clarityColor = quality == null
        ? AppColors.ink60
        : quality.clarity >= 0.75
            ? AppTheme.safeGreen
            : quality.clarity >= 0.45
                ? AppTheme.warningAmber
                : AppTheme.riskRed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _Chip(
              icon: Icons.record_voice_over,
              label: '${result.emoji} ${result.labelName}',
              color: colorFor(result.label),
            ),
            if (quality != null)
              _Chip(
                icon: Icons.hearing,
                label: 'Clarity: ${quality.clarityLabel}',
                color: clarityColor,
              ),
            if (quality != null)
              _Chip(icon: Icons.speed, label: 'Pace: ${quality.paceLabel}'),
            if (quality != null)
              for (final flag in quality.flags.take(3))
                _Chip(
                  icon: _flagIcon(flag),
                  label: _flagLabel(flag),
                  color: AppTheme.warningAmber,
                ),
          ],
        ),
        if (detailed && result.probabilities.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final label in VocalDeliveryResult.labels)
            if (result.probabilityOf(label) > 0.02) ...[
              _ProbabilityMeter(
                label: shortLabel(label),
                value: result.probabilityOf(label),
                color: colorFor(label),
              ),
              const SizedBox(height: 5),
            ],
        ],
        if (detailed && quality != null && quality.tips.isNotEmpty) ...[
          const SizedBox(height: 4),
          for (final tip in quality.tips.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '• $tip',
                style: TextStyle(
                  color: AppColors.ink.withValues(alpha: 0.55),
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
            ),
        ],
        const SizedBox(height: 6),
        Text(
          detailed
              ? 'Delivery is estimated on this phone from how you spoke. '
                  'Not a diagnosis, and the audio never leaves your device.'
              : 'Delivery analysed on this phone. Not a diagnosis.',
          style: TextStyle(
            color: AppColors.ink.withValues(alpha: 0.4),
            fontSize: 10,
            height: 1.3,
          ),
        ),
      ],
    );
  }
}

class _ProbabilityMeter extends StatelessWidget {
  final String label;
  final double value;
  final Color color;

  const _ProbabilityMeter({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final percent = (value.clamp(0.0, 1.0) * 100).round();
    return Row(
      children: [
        SizedBox(
          width: 66,
          child: Text(
            label,
            style: TextStyle(color: AppColors.ink60, fontSize: 11),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: AppColors.ink12,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 34,
          child: Text(
            '$percent%',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: AppColors.ink.withValues(alpha: 0.5),
              fontSize: 10,
            ),
          ),
        ),
      ],
    );
  }
}

class _ToneMeter extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  final String lowLabel;
  final String highLabel;

  const _ToneMeter({
    required this.label,
    required this.value,
    required this.color,
    required this.lowLabel,
    required this.highLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            label,
            style: TextStyle(color: AppColors.ink60, fontSize: 11),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (value / 100).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: AppColors.ink12,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 96,
          child: Text(
            '$lowLabel ↔ $highLabel',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: AppColors.ink.withValues(alpha: 0.4),
              fontSize: 10,
            ),
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _Chip({required this.icon, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final accent = color ?? AppTheme.primaryIndigo;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: accent),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
  }
}
