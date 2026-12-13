import 'dart:math' as math;
import 'dart:typed_data';

/// Minimal, dependency-free PCM16 WAV reader.
///
/// The voice journal records 16 kHz mono WAV specifically so that the same
/// bytes can (a) be analysed on this device and (b) be uploaded once for
/// speech-to-text. Only uncompressed PCM16 is accepted; anything else returns
/// a clear error instead of producing nonsense features.
class WavAudio {
  /// Mono samples in [-1, 1], resampled to [targetRate] when needed.
  final Float64List samples;
  final int sampleRate;
  final double originalDurationSeconds;

  const WavAudio({
    required this.samples,
    required this.sampleRate,
    required this.originalDurationSeconds,
  });
}

class WavDecodeException implements Exception {
  final String message;
  const WavDecodeException(this.message);

  @override
  String toString() => message;
}

class WavDecoder {
  const WavDecoder._();

  static const int targetRate = 16000;

  static WavAudio decode(Uint8List bytes, {int targetSampleRate = targetRate}) {
    if (bytes.length < 44) {
      throw const WavDecodeException('This audio file is too small to read.');
    }
    final data =
        ByteData.view(bytes.buffer, bytes.offsetInBytes, bytes.lengthInBytes);
    if (_tag(bytes, 0) != 'RIFF' || _tag(bytes, 8) != 'WAVE') {
      throw const WavDecodeException('This recording is not a WAV file.');
    }

    int? channels;
    int? sampleRate;
    int? bitsPerSample;
    int? audioFormat;
    int? dataOffset;
    int? dataSize;

    var pos = 12;
    while (pos + 8 <= bytes.length) {
      final id = _tag(bytes, pos);
      final size = data.getUint32(pos + 4, Endian.little);
      final body = pos + 8;
      if (body > bytes.length) break;
      if (id == 'fmt ') {
        if (size < 16 || body + 16 > bytes.length) {
          throw const WavDecodeException('The WAV header is incomplete.');
        }
        audioFormat = data.getUint16(body, Endian.little);
        channels = data.getUint16(body + 2, Endian.little);
        sampleRate = data.getUint32(body + 4, Endian.little);
        bitsPerSample = data.getUint16(body + 14, Endian.little);
        if (audioFormat == 0xFFFE && size >= 40 && body + 26 <= bytes.length) {
          // WAVE_FORMAT_EXTENSIBLE: the real format is the first GUID field.
          audioFormat = data.getUint16(body + 24, Endian.little);
        }
      } else if (id == 'data') {
        dataOffset = body;
        dataSize = math.min(size, bytes.length - body);
        // Keep scanning only if we still need the fmt chunk.
        if (channels != null && sampleRate != null) break;
      }
      // Chunks are word-aligned.
      pos = body + size + (size.isOdd ? 1 : 0);
    }

    if (channels == null || sampleRate == null || bitsPerSample == null) {
      throw const WavDecodeException(
          'The WAV header is missing audio details.');
    }
    if (audioFormat != 1) {
      throw const WavDecodeException(
        'Only uncompressed 16-bit WAV recordings can be analysed on this phone.',
      );
    }
    if (bitsPerSample != 16) {
      throw WavDecodeException(
        'Only 16-bit WAV recordings can be analysed (this one is $bitsPerSample-bit).',
      );
    }
    if (channels < 1 || channels > 8) {
      throw const WavDecodeException('Unsupported channel count in recording.');
    }
    if (dataOffset == null || dataSize == null || dataSize <= 0) {
      throw const WavDecodeException('The WAV file contains no audio samples.');
    }

    final frameBytes = channels * 2;
    final frames = dataSize ~/ frameBytes;
    if (frames <= 0) {
      throw const WavDecodeException('The WAV file contains no audio samples.');
    }

    final mono = Float64List(frames);
    final scale = 1.0 / 32768.0 / channels;
    var offset = dataOffset;
    for (var frame = 0; frame < frames; frame++) {
      var sum = 0;
      for (var channel = 0; channel < channels; channel++) {
        sum += data.getInt16(offset, Endian.little);
        offset += 2;
      }
      mono[frame] = sum * scale;
    }

    final originalDuration = frames / sampleRate;
    final resampled = sampleRate == targetSampleRate
        ? mono
        : _linearResample(mono, sampleRate, targetSampleRate);
    return WavAudio(
      samples: resampled,
      sampleRate: targetSampleRate,
      originalDurationSeconds: originalDuration,
    );
  }

  static String _tag(Uint8List bytes, int start) {
    if (start + 4 > bytes.length) return '';
    return String.fromCharCodes(bytes, start, start + 4);
  }

  /// Linear interpolation. The app records at 16 kHz, so this only runs for
  /// imported files with another sample rate.
  static Float64List _linearResample(
    Float64List input,
    int fromRate,
    int toRate,
  ) {
    if (input.isEmpty) return Float64List(0);
    final outLength = math.max(1, (input.length * toRate / fromRate).round());
    final output = Float64List(outLength);
    final step = fromRate / toRate;
    for (var i = 0; i < outLength; i++) {
      final position = i * step;
      final index = position.floor();
      if (index >= input.length - 1) {
        output[i] = input[input.length - 1];
      } else {
        final frac = position - index;
        output[i] = input[index] * (1.0 - frac) + input[index + 1] * frac;
      }
    }
    return output;
  }
}
