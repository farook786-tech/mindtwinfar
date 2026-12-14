import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String> newVoiceJournalPath(int timestamp) async {
  final dir = await getApplicationDocumentsDirectory();
  final journalDir = Directory('${dir.path}/voice_journals');
  if (!await journalDir.exists()) {
    await journalDir.create(recursive: true);
  }
  return '${journalDir.path}/journal_$timestamp.wav';
}
