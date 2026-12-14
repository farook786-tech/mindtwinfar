import 'dart:io';
import 'dart:typed_data';

/// Guard against reading an unexpectedly huge file into memory.
const int kMaxVoiceAudioBytes = 64 * 1024 * 1024;

Future<Uint8List?> readVoiceAudio(String source) async {
  try {
    final file = File(source);
    if (!await file.exists()) return null;
    if (await file.length() > kMaxVoiceAudioBytes) return null;
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}

Future<void> deleteVoiceAudio(String source) async {
  if (source.isEmpty) return;
  try {
    final file = File(source);
    if (await file.exists()) await file.delete();
  } catch (_) {
    // A missing/locked file must never block deleting the journal entry.
  }
}
