import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

abstract interface class AksharTranscriber {
  Future<String> transcribe(
    String wavPath, {
    required String modelPath,
    required String language,
  });
}

typedef _LoadNative = Int32 Function(Pointer<Utf8> modelPath, Int32 threads);
typedef _LoadDart = int Function(Pointer<Utf8> modelPath, int threads);

typedef _TranscribeNative = Int32 Function(
  Pointer<Float> pcm,
  Int32 samples,
  Pointer<Utf8> language,
  Int32 wordTimestamps,
  Pointer<Utf8> out,
  Int32 outCapacity,
);
typedef _TranscribeDart = int Function(
  Pointer<Float> pcm,
  int samples,
  Pointer<Utf8> language,
  int wordTimestamps,
  Pointer<Utf8> out,
  int outCapacity,
);

typedef _LastErrorNative = Pointer<Utf8> Function();
typedef _LastErrorDart = Pointer<Utf8> Function();

/// Runs AksharSTT (`.cact`) on-device via the native Cactus C bridge.
class AksharSttTranscriber implements AksharTranscriber {
  const AksharSttTranscriber();

  @override
  Future<String> transcribe(
    String wavPath, {
    required String modelPath,
    required String language,
  }) async {
    final normalizedLang = _normalizeLanguage(language);
    final threads = math.min(4, math.max(1, Platform.numberOfProcessors));
    final wavBytes = await File(wavPath).readAsBytes();
    final pcm = decodeWavToFloat32Mono(wavBytes);
    if (pcm.isEmpty) return '';

    return Isolate.run(
      () => _runNative(modelPath, pcm, normalizedLang, threads),
    );
  }

  /// AksharSTT expects `hi` for Hindi/Hinglish and `en` for pure English.
  /// Its `hi` mode also handles mixed English words accurately.
  static String _normalizeLanguage(String language) {
    final lower = language.trim().toLowerCase();
    if (lower == 'en' || lower.startsWith('en-')) return 'en';
    return 'hi';
  }

  static String _runNative(
    String modelPath,
    Float32List pcm,
    String language,
    int threads,
  ) {
    final lib = Platform.isAndroid
        ? DynamicLibrary.open('libakshar_stt.so')
        : DynamicLibrary.process();

    final load = lib.lookupFunction<_LoadNative, _LoadDart>('akshar_stt_load');
    final transcribe = lib.lookupFunction<_TranscribeNative, _TranscribeDart>(
      'akshar_stt_transcribe',
    );
    final lastError = lib.lookupFunction<_LastErrorNative, _LastErrorDart>(
      'akshar_stt_last_error',
    );

    String nativeError(String fallback) {
      final ptr = lastError();
      if (ptr == nullptr) return fallback;
      final msg = ptr.toDartString().trim();
      return msg.isEmpty ? fallback : msg;
    }

    final modelPathPtr = modelPath.toNativeUtf8();
    try {
      final rc = load(modelPathPtr, threads);
      if (rc != 0) {
        throw StateError(nativeError('AksharSTT load failed (code $rc).'));
      }
    } finally {
      malloc.free(modelPathPtr);
    }

    const outCapacity = 65536;
    final pcmPtr = malloc<Float>(pcm.length);
    final outPtr = malloc<Uint8>(outCapacity).cast<Utf8>();
    final langPtr = language.toNativeUtf8();
    try {
      pcmPtr.asTypedList(pcm.length).setAll(0, pcm);
      final rc = transcribe(pcmPtr, pcm.length, langPtr, 0, outPtr, outCapacity);
      if (rc < 0) {
        throw StateError(
          nativeError('AksharSTT transcribe failed (code $rc).'),
        );
      }
      final raw = outPtr.toDartString();
      return parseTranscriptJson(raw);
    } finally {
      malloc.free(pcmPtr);
      malloc.free(outPtr);
      malloc.free(langPtr);
    }
  }

  /// Extracts the `text` field from Cactus's JSON response.
  static String parseTranscriptJson(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map && decoded['text'] is String) {
        return (decoded['text'] as String)
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
      }
    } catch (_) {
      // Fallback: if output isn't JSON, treat plain text as empty so Whisper
      // fallback can take over rather than showing raw error text.
    }
    return '';
  }

  /// Decodes a RIFF WAV file (PCM 8/16/24/32-bit or IEEE float32) to mono
  /// float32 samples in `[-1.0, 1.0]`. Assumes 16 kHz input (the recorder's
  /// output format) and downmixes multi-channel frames to mono.
  static Float32List decodeWavToFloat32Mono(Uint8List wav) {
    if (wav.length <= 44 ||
        String.fromCharCodes(wav.sublist(0, 4)) != 'RIFF' ||
        String.fromCharCodes(wav.sublist(8, 12)) != 'WAVE') {
      return Float32List(0);
    }

    var audioFormat = 1; // 1 = PCM, 3 = IEEE float
    var channels = 1;
    var bitsPerSample = 16;
    Uint8List? data;

    var offset = 12;
    final view = ByteData.sublistView(wav);
    while (offset + 8 <= wav.length) {
      final id = String.fromCharCodes(wav.sublist(offset, offset + 4));
      final size = view.getUint32(offset + 4, Endian.little);
      final start = offset + 8;
      final end = math.min(start + size, wav.length);

      if (id == 'fmt ' && end - start >= 16) {
        audioFormat = view.getUint16(start, Endian.little);
        channels = math.max(1, view.getUint16(start + 2, Endian.little));
        bitsPerSample = view.getUint16(start + 14, Endian.little);
      } else if (id == 'data') {
        data = Uint8List.sublistView(wav, start, end);
        break;
      }

      offset = start + size + (size & 1);
    }

    if (data == null || data.isEmpty) return Float32List(0);

    final bytesPerSample = bitsPerSample ~/ 8;
    if (bytesPerSample <= 0) return Float32List(0);
    final frameBytes = bytesPerSample * channels;
    final frameCount = data.length ~/ frameBytes;
    if (frameCount <= 0) return Float32List(0);

    final dataView = ByteData.sublistView(data);
    final out = Float32List(frameCount);

    for (var i = 0; i < frameCount; i++) {
      double sum = 0;
      for (var ch = 0; ch < channels; ch++) {
        final pos = i * frameBytes + ch * bytesPerSample;
        if (audioFormat == 3 && bitsPerSample == 32) {
          sum += dataView.getFloat32(pos, Endian.little);
        } else if (bitsPerSample == 16) {
          sum += dataView.getInt16(pos, Endian.little) / 32768.0;
        } else if (bitsPerSample == 8) {
          sum += (dataView.getUint8(pos) - 128) / 128.0;
        } else if (bitsPerSample == 24) {
          var v = data[pos] | (data[pos + 1] << 8) | (data[pos + 2] << 16);
          if ((v & 0x800000) != 0) v -= 0x1000000;
          sum += v / 8388608.0;
        } else if (bitsPerSample == 32) {
          sum += dataView.getInt32(pos, Endian.little) / 2147483648.0;
        }
      }
      final sample = sum / channels;
      out[i] = sample.clamp(-1.0, 1.0);
    }

    return out;
  }
}
