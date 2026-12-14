import 'dart:typed_data';

import 'voice_audio_stub.dart'
    if (dart.library.io) 'voice_audio_io.dart'
    if (dart.library.js_interop) 'voice_audio_web.dart' as impl;

/// Reads the bytes behind a recording reference.
///
/// On mobile this is a file path; in the browser it is the `blob:` URL that
/// `record_web` returns when recording stops. Returns null when the audio is
/// missing or unreadable, so callers can show a clear message instead of
/// failing.
Future<Uint8List?> readVoiceAudio(String source) => impl.readVoiceAudio(source);

/// Releases a recording reference. On mobile this deletes the file; in the
/// browser it revokes the blob URL (the audio was never persisted anyway).
Future<void> deleteVoiceAudio(String source) => impl.deleteVoiceAudio(source);
