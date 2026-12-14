import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Fetch the bytes behind a `blob:` URL produced by the browser recorder.
///
/// Also accepts an `http(s):` or `data:` URL, which makes the same helper
/// usable by tests and by uploaded/imported audio in the future.
Future<Uint8List?> readVoiceAudio(String source) async {
  if (source.isEmpty) return null;
  try {
    final response = await web.window.fetch(source.toJS).toDart;
    if (!response.ok) return null;
    final buffer = await response.arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  } catch (_) {
    return null;
  }
}

Future<void> deleteVoiceAudio(String source) async {
  if (source.isEmpty) return;
  try {
    web.URL.revokeObjectURL(source);
  } catch (_) {
    // Nothing to release.
  }
}
