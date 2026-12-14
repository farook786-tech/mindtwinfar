import 'voice_paths_stub.dart'
    if (dart.library.io) 'voice_paths_io.dart' as impl;

/// Destination for a new native recording. Browsers ignore the path (the
/// recorder returns a blob URL instead), so the web stub returns a placeholder.
Future<String> newVoiceJournalPath(int timestamp) =>
    impl.newVoiceJournalPath(timestamp);
