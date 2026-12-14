<<<<<<< HEAD
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../models/journal_tone.dart';
import '../../models/vocal_delivery.dart';
import '../../services/auth_service.dart';
import '../../services/database_service.dart';
import '../../services/journal_transcription_service.dart';
import '../../services/voice/vocal_delivery_service.dart';

/// Voice journal with optional AI speech-to-text.
///
/// Audio is recorded and kept on this phone. A transcript can be generated
/// on demand (the recording is uploaded once, transcribed, and discarded by
/// the backend) and the patient chooses whether that text is shared with
/// their therapist. The audio itself is never uploaded or shared.
=======
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:uuid/uuid.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'dart:async';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../services/auth_service.dart';
import '../../services/database_service.dart';

>>>>>>> c33b9b9 (Add MindTwin prototype)
class VoiceJournalScreen extends StatefulWidget {
  const VoiceJournalScreen({super.key});

  @override
  State<VoiceJournalScreen> createState() => _VoiceJournalScreenState();
}

class _VoiceJournalScreenState extends State<VoiceJournalScreen> {
<<<<<<< HEAD
  static const int _maxRecordingSeconds = 5 * 60;

=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
  late final AudioRecorder _recorder;
  late final AudioPlayer _audioPlayer;
  late final DatabaseService _dbService;
  late final AuthService _authService;
<<<<<<< HEAD
  late final JournalTranscriptionService _transcriptionService;
  late final VocalDeliveryService _vocalService;

  StreamSubscription<void>? _playerCompleteSub;

=======
  
>>>>>>> c33b9b9 (Add MindTwin prototype)
  bool _isRecording = false;
  int _recordingDuration = 0;
  List<Map<String, dynamic>> _journals = [];
  String? _playingId;
  bool _isPlaying = false;
<<<<<<< HEAD
  String? _busyJournalId;
=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
  Timer? _recordingTimer;

  @override
  void initState() {
    super.initState();
    _recorder = AudioRecorder();
    _audioPlayer = AudioPlayer();
    _dbService = DatabaseService();
    _authService = AuthService();
<<<<<<< HEAD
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
      _snack('Voice journaling is not available on web yet.');
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        _snack('Microphone permission denied');
        return;
      }

      final dir = await getApplicationDocumentsDirectory();
      final journalDir = Directory('${dir.path}/voice_journals');
      if (!await journalDir.exists()) {
        await journalDir.create(recursive: true);
      }

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final path = '${journalDir.path}/journal_$timestamp.wav';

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
=======
    _loadJournals();
  }

  Future<void> _startRecording() async {
    if (kIsWeb) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Voice journaling is not available on web')),
      );
      return;
    }
    try {
      if (await _recorder.hasPermission()) {
        final dir = await getApplicationDocumentsDirectory();
        
        // Create directory if it doesn't exist
        final journalDir = Directory('${dir.path}/voice_journals');
        if (!await journalDir.exists()) {
          await journalDir.create(recursive: true);
        }
        
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final path = '${journalDir.path}/journal_$timestamp.m4a';
        
        // Fixed RecordConfig for record v6.2.0
        await _recorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100),
          path: path,
        );
        
        setState(() {
          _isRecording = true;
          _recordingDuration = 0;
        });
        
        _startTimer();
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission denied')),
        );
      }
    } catch (e) {
      debugPrint('Recording error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error starting recording: $e')),
      );
>>>>>>> c33b9b9 (Add MindTwin prototype)
    }
  }

  Future<void> _stopRecording() async {
<<<<<<< HEAD
    if (!_isRecording) return;
=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
    String? path;
    try {
      path = await _recorder.stop();
    } catch (e) {
      debugPrint('Recorder stop failed: $e');
    }
    _stopTimer();
    if (mounted) setState(() => _isRecording = false);
    if (path == null) return;

<<<<<<< HEAD
    final duration = _recordingDuration;
    if (duration < 1) {
      await _deleteFileQuietly(path);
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
        filePath: path!,
        durationSeconds: duration,
        transcriptionService: _transcriptionService,
        vocalService: _vocalService,
      ),
    );

    if (draft == null) {
      await _deleteFileQuietly(path);
      return;
    }
    await _persistRecording(path: path, duration: duration, draft: draft);
  }

  Future<void> _persistRecording({
    required String path,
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
=======
    final userId = _authService.currentUserId;
    if (userId == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in again to save your journal.')),
      );
      return;
    }

    final duration = _recordingDuration;
    final localId = const Uuid().v4();
    // There is no on-device speech-to-text yet, so the patient may add a
    // short written note; we never invent a transcript.
    final entry = await _askForNote();
    final note = entry?.note.trim() ?? '';
    final share = entry?.share ?? false;
>>>>>>> c33b9b9 (Add MindTwin prototype)

    var savedLocally = false;
    try {
      await _dbService.insertVoiceJournal(
        id: localId,
        patientId: userId,
        filePath: path,
<<<<<<< HEAD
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
=======
        transcription: note,
        duration: duration,
        date: DateTime.now().toIso8601String(),
        sentimentScore: 0.0,
>>>>>>> c33b9b9 (Add MindTwin prototype)
      );
      savedLocally = true;
    } catch (e) {
      debugPrint('Local voice journal save failed: $e');
    }

    String? cloudStatus;
<<<<<<< HEAD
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
        await _dbService.markVoiceJournalShared(localId);
      }
=======
    if (share) {
      cloudStatus = await _saveToFirestore(
        patientId: userId,
        localId: localId,
        note: note,
        durationSeconds: duration,
      );
>>>>>>> c33b9b9 (Add MindTwin prototype)
    }

    await _loadJournals();
    if (!mounted) return;
<<<<<<< HEAD

    final parts = <String>[
      savedLocally
          ? 'Voice journal saved on this device.'
          : 'Could not save the recording on this device.',
=======
    final parts = <String>[
      savedLocally ? 'Voice journal saved on this device.' : 'Could not save the recording on this device.',
>>>>>>> c33b9b9 (Add MindTwin prototype)
      if (cloudStatus != null) cloudStatus,
    ];
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(parts.join(' ')),
<<<<<<< HEAD
        backgroundColor:
            savedLocally ? const Color(0xFF22c55e) : AppTheme.riskRed,
=======
        backgroundColor: savedLocally ? const Color(0xFF22c55e) : AppTheme.riskRed,
>>>>>>> c33b9b9 (Add MindTwin prototype)
        duration: const Duration(seconds: 5),
      ),
    );
  }

<<<<<<< HEAD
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
=======
  /// Writes journal metadata + note to `journal_entries` so the therapist
  /// sees it in real time. Audio stays on the device (upload is a separate,
  /// not-yet-implemented feature). Returns a user-facing status string.
  Future<String> _saveToFirestore({
    required String patientId,
    required String localId,
    required String note,
    required int durationSeconds,
  }) async {
    final therapistId = await _authService.loadTherapistId();
    final ref = FirebaseFirestore.instance.collection('journal_entries').doc(localId);
    final write = ref.set({
      'patientId': patientId,
      'therapistId': therapistId,
      'source': 'voice_journal',
      'text': note,
      'transcript': null, // no speech-to-text yet
      'durationSeconds': durationSeconds,
      'hasAudio': true,
      'audioUploaded': false,
      'createdAt': FieldValue.serverTimestamp(),
      'clientCreatedAt': Timestamp.now(),
    });
    try {
      await write.timeout(const Duration(seconds: 8));
>>>>>>> c33b9b9 (Add MindTwin prototype)
      return therapistId == null
          ? 'You are not linked to a therapist, so nobody else can see it.'
          : 'Shared with your therapist.';
    } on TimeoutException {
<<<<<<< HEAD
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
=======
      unawaited(write.catchError((Object e) => debugPrint('Queued journal sync failed: $e')));
>>>>>>> c33b9b9 (Add MindTwin prototype)
      return 'It will be shared with your therapist when you are back online.';
    } catch (e) {
      debugPrint('journal_entries write failed: $e');
      return 'It could not be shared with your therapist.';
    }
  }

<<<<<<< HEAD
  // ------------------------------------------------------------ saved entries
=======
  Future<_JournalNote?> _askForNote() async {
    if (!mounted) return null;
    final controller = TextEditingController();
    var share = true;
    final result = await showDialog<_JournalNote>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: const Text('Add a note (optional)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                maxLines: 4,
                maxLength: 2000,
                decoration: const InputDecoration(
                  hintText: 'What was this recording about?',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: share,
                onChanged: (v) => setDialogState(() => share = v ?? false),
                title: const Text('Share the note with my therapist'),
                subtitle: const Text('The audio itself stays on this phone.'),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(_JournalNote(controller.text, share)),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    // Controller is not disposed here: the dialog's exit animation may still
    // reference it; it is garbage-collected with the closure.
    return result;
  }
>>>>>>> c33b9b9 (Add MindTwin prototype)

  Future<void> _loadJournals() async {
    if (kIsWeb) return;
    try {
      final userId = _authService.currentUserId;
<<<<<<< HEAD
      if (userId == null) return;
      final journals = await _dbService.getVoiceJournals(userId);
      if (!mounted) return;
      setState(() => _journals = journals);
=======
      if (userId != null) {
        final journals = await _dbService.getVoiceJournals(userId);
        if (!mounted) return;
        setState(() => _journals = journals);
      }
>>>>>>> c33b9b9 (Add MindTwin prototype)
    } catch (e) {
      debugPrint('Error loading journals: $e');
    }
  }

<<<<<<< HEAD
  Future<void> _transcribeEntry(Map<String, dynamic> journal) async {
    final id = journal['id'] as String?;
    final path = journal['filePath'] as String?;
    if (id == null || path == null || path.isEmpty) return;

    setState(() => _busyJournalId = id);
    try {
      final result = await _transcriptionService.transcribeFile(
        path,
        durationSeconds: (journal['duration'] as num?)?.toInt() ?? 0,
      );

      final tone = result.tone;
      final toneUsable = tone != null && tone.available;

      await _dbService.updateVoiceJournalTranscript(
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
        await _dbService.updateVoiceJournalTranscript(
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
        await _dbService.markVoiceJournalShared(id);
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

      await _dbService.updateVoiceJournalTranscript(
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

    setState(() => _busyJournalId = id);
    try {
      final result = await _vocalService.analyseFile(path);
      await _dbService.updateVoiceJournalVocalDelivery(
        id,
        jsonEncode(result.toJson()),
      );
      await _loadJournals();
      if (!mounted) return;
      _snack(
        result.available
            ? 'Vocal delivery updated on this phone.'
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
      if (path != null && path.isNotEmpty) await _deleteFileQuietly(path);
      await _dbService.deleteVoiceJournal(id);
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

  Future<void> _deleteFileQuietly(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('Could not delete audio file: $e');
    }
  }

  // ------------------------------------------------------------------ player

  Future<void> _playJournal(String filePath, String journalId) async {
    if (kIsWeb) {
      _snack('Playback is not available on web');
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

      if (filePath.isEmpty || !File(filePath).existsSync()) {
        _snack('Audio file not found');
        return;
      }

      await _audioPlayer.stop();
      await _audioPlayer.play(DeviceFileSource(filePath));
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
=======
  void _startTimer() {
    _recordingTimer?.cancel();
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isRecording && mounted) {
        setState(() => _recordingDuration++);
>>>>>>> c33b9b9 (Add MindTwin prototype)
      }
    });
  }

  void _stopTimer() {
    _recordingTimer?.cancel();
    _recordingTimer = null;
  }

<<<<<<< HEAD
  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }

  // -------------------------------------------------------------------- build

=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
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
<<<<<<< HEAD
=======
            // Header
>>>>>>> c33b9b9 (Add MindTwin prototype)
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
<<<<<<< HEAD
                    'Speak freely. We can turn it into text you can keep, edit or share.',
=======
                    'Share your thoughts and feelings',
>>>>>>> c33b9b9 (Add MindTwin prototype)
                    style: TextStyle(
                      color: AppColors.ink.withValues(alpha: 0.6),
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
<<<<<<< HEAD
            const SizedBox(height: 36),
            Center(
              child: Column(
                children: [
=======
            const SizedBox(height: 40),

            // Recording Interface
            Center(
              child: Column(
                children: [
                  // Record/Stop Button
>>>>>>> c33b9b9 (Add MindTwin prototype)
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
<<<<<<< HEAD
                            (_isRecording
                                    ? AppTheme.riskRed
                                    : AppTheme.primaryIndigo)
                                .withValues(alpha: 0.8),
                            (_isRecording
                                    ? AppTheme.riskRed
                                    : AppTheme.primaryIndigo)
=======
                            (_isRecording ? AppTheme.riskRed : AppTheme.primaryIndigo)
                                .withValues(alpha: 0.8),
                            (_isRecording ? AppTheme.riskRed : AppTheme.primaryIndigo)
>>>>>>> c33b9b9 (Add MindTwin prototype)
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
<<<<<<< HEAD
                  if (_isRecording)
                    Text(
                      _formatDuration(_recordingDuration),
=======

                  // Timer
                  if (_isRecording)
                    Text(
                      '${(_recordingDuration ~/ 60).toString().padLeft(2, '0')}:${(_recordingDuration % 60).toString().padLeft(2, '0')}',
>>>>>>> c33b9b9 (Add MindTwin prototype)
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
<<<<<<< HEAD
                      style: TextStyle(fontSize: 16, color: AppColors.ink60),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Up to 5 minutes · audio stays on this phone',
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
=======
                      style: TextStyle(
                        fontSize: 16,
                        color: AppColors.ink60,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 40),

            // Recent Entries
            if (_journals.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Recent Entries',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  ..._journals.take(5).map((journal) => AppCard(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                GestureDetector(
                                  onTap: () => _playJournal(journal['filePath'] ?? '', journal['id']),
                                  child: Icon(
                                    _playingId == journal['id'] && _isPlaying ? Icons.pause_circle : Icons.play_circle,
                                    color: AppTheme.primaryIndigo,
                                    size: 28,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(Icons.mic, color: AppTheme.primaryIndigo, size: 20),
                              ],
                            ),
                            Text(
                              journal['date']?.toString().split('T')[0] ?? 'Unknown',
                              style: TextStyle(
                                color: AppColors.ink.withValues(alpha: 0.6),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          journal['transcription'] ?? 'Voice journal entry',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.ink70, fontSize: 13),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '⏱️ ${journal['duration'] ?? 0}s',
                          style: TextStyle(
                            color: AppColors.ink.withValues(alpha: 0.5),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  )),
                ],
              ),
>>>>>>> c33b9b9 (Add MindTwin prototype)
          ],
        ),
      ),
    );
  }

<<<<<<< HEAD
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
                onTap: () => _playJournal(journal['filePath'] ?? '', id),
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
=======
  @override
  void dispose() {
    _stopTimer();
>>>>>>> c33b9b9 (Add MindTwin prototype)
    _recorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

<<<<<<< HEAD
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
  final int durationSeconds;
  final JournalTranscriptionService transcriptionService;
  final VocalDeliveryService vocalService;

  const _JournalReviewSheet({
    required this.filePath,
    required this.durationSeconds,
    required this.transcriptionService,
    required this.vocalService,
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
    if (widget.filePath.toLowerCase().endsWith('.wav')) {
      _analysingVocal = true;
      unawaited(_analyseVocal());
    }
  }

  /// Reads the WAV on this phone and describes how the entry was spoken.
  /// Non-fatal: transcription and saving work even if this fails.
  Future<void> _analyseVocal() async {
    try {
      final result = await widget.vocalService.analyseFile(widget.filePath);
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
      final result = await widget.transcriptionService.transcribeFile(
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
                    'Listening to how you spoke — on this phone…',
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
              subtitle: const Text(
                'Only the transcript/note is shared. The audio stays on this phone.',
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Transcription is used once to convert speech to text. The recording is '
              'not stored on our servers. Tone is estimated from your words only — '
              'never from your voice — and is not a diagnosis. Vocal delivery is '
              'analysed on this phone and stays on this phone.',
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
=======
  Future<void> _playJournal(String filePath, String journalId) async {
    if (kIsWeb) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Playback is not available on web')),
      );
      return;
    }
    try {
      if (_playingId == journalId && _isPlaying) {
        // Stop playing
        await _audioPlayer.stop();
        if (!mounted) return;
        setState(() {
          _isPlaying = false;
          _playingId = null;
        });
      } else {
        // Play the file
        if (filePath.isNotEmpty && File(filePath).existsSync()) {
          await _audioPlayer.play(DeviceFileSource(filePath));
          if (!mounted) return;
          setState(() {
            _isPlaying = true;
            _playingId = journalId;
          });
          
          _audioPlayer.onPlayerComplete.listen((_) {
            if (mounted) {
              setState(() {
                _isPlaying = false;
                _playingId = null;
              });
            }
          });
        } else {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Audio file not found')),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error playing audio: $e')),
      );
    }
  }
}


class _JournalNote {
  final String note;
  final bool share;
  const _JournalNote(this.note, this.share);
>>>>>>> c33b9b9 (Add MindTwin prototype)
}
