import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../ai/bundled_model_extractor.dart';
import '../ai/model_compatibility.dart';
import 'akshar_stt.dart';
import 'devanagari_romanizer.dart';
import 'speech_to_text.dart';
import 'stt_model_config.dart';
import 'stt_preferences.dart';
import 'whisper_stt.dart';

class SpeechModelUnavailableException implements Exception {
  const SpeechModelUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SpeechTranscriptionException implements Exception {
  const SpeechTranscriptionException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum SttEngine { akshar, whisper }

class SpeechTranscript {
  const SpeechTranscript({
    required this.text,
    required this.engine,
    required this.modelLabel,
  });

  final String text;
  final SttEngine engine;
  final String modelLabel;
}

class ResolvedAksharModel {
  const ResolvedAksharModel(this.config, this.path);

  final AksharModelConfig config;
  final String path;
}

class ResolvedWhisperModel {
  const ResolvedWhisperModel(this.config, this.path);

  final WhisperModelConfig config;
  final String path;
}

class ResolvedSttModels {
  const ResolvedSttModels({required this.akshar, required this.whisper});

  const ResolvedSttModels.empty() : akshar = const [], whisper = const [];

  final List<ResolvedAksharModel> akshar;
  final List<ResolvedWhisperModel> whisper;

  bool get isEmpty => akshar.isEmpty && whisper.isEmpty;
}

typedef SttModelResolver = Future<ResolvedSttModels> Function();

/// Finds installed speech models under the app's external and support folders.
Future<ResolvedSttModels> resolveSttModels({
  DeviceProfile? profile,
  List<Directory>? roots,
}) async {
  final device = profile ?? await readDeviceProfile();
  final List<Directory> searchRoots;
  if (roots != null) {
    searchRoots = roots;
  } else {
    final list = <Directory>[];
    try {
      final external = await getExternalStorageDirectory();
      if (external != null) list.add(external);
    } catch (_) {
      // Not on Android, or the folder is unavailable.
    }
    list.add(await getApplicationSupportDirectory());
    searchRoots = list;
    try {
      await BundledModelExtractor.ensureExtracted();
    } catch (_) {
      // Continue checking any models already installed via USB or earlier run.
    }
  }

  final akshar = <ResolvedAksharModel>[];
  for (final model in compatibleAksharModels(device)) {
    for (final root in searchRoots) {
      final file = File(p.join(root.path, 'models', 'stt', model.modelFile));
      if (!await file.exists()) continue;
      final size = await file.length();
      if (size == model.exactBytes) {
        akshar.add(ResolvedAksharModel(model, file.path));
      }
      break;
    }
  }

  final whisper = <ResolvedWhisperModel>[];
  for (final model in compatibleWhisperModels(device)) {
    for (final root in searchRoots) {
      final file = File(p.join(root.path, 'models', 'stt', model.modelFile));
      if (!await file.exists()) continue;
      final size = await file.length();
      if (size == model.exactBytes) {
        whisper.add(ResolvedWhisperModel(model, file.path));
      }
      break;
    }
  }

  return ResolvedSttModels(akshar: akshar, whisper: whisper);
}

/// Tries AksharSTT first (Hindi, English, Hinglish), then whisper.cpp fallback.
class LocalSpeechToText implements SpeechToText {
  LocalSpeechToText({
    AksharTranscriber? akshar,
    WhisperTranscriber? whisper,
    SttModelResolver? resolver,
  }) : _akshar = akshar ?? const AksharSttTranscriber(),
       _whisper = whisper ?? const WhisperCppTranscriber(),
       _resolver = resolver ?? resolveSttModels;

  final AksharTranscriber _akshar;
  final WhisperTranscriber _whisper;
  final SttModelResolver _resolver;

  @override
  Future<String> transcribe(String wavPath) async =>
      (await transcribeDetailed(wavPath)).text;

  Future<SpeechTranscript> transcribeDetailed(
    String wavPath, {
    String language = 'auto',
    SttOutputScript outputScript = SttOutputScript.mixed,
  }) async {
    final models = await _resolver();
    if (models.isEmpty) {
      throw const SpeechModelUnavailableException(
        'No offline speech model is installed. Run the speech model helper.',
      );
    }

    String formatText(String raw) {
      final clean = raw.trim();
      if (clean.isEmpty) return '';
      if (outputScript == SttOutputScript.roman) {
        return DevanagariRomanizer.transliterate(clean)
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
      }
      return clean;
    }

    Object? lastError;
    var tried = 0;

    for (final item in models.akshar) {
      tried++;
      try {
        final text = await _akshar.transcribe(
          wavPath,
          modelPath: item.path,
          language: language,
        );
        final formatted = formatText(text);
        if (formatted.isNotEmpty) {
          return SpeechTranscript(
            text: formatted,
            engine: SttEngine.akshar,
            modelLabel: item.config.label,
          );
        }
      } catch (error) {
        lastError = error;
      }
    }

    for (final item in models.whisper) {
      tried++;
      try {
        final text = await _whisper.transcribe(
          wavPath,
          modelPath: item.path,
          config: item.config,
          language: language,
        );
        final formatted = formatText(text);
        if (formatted.isNotEmpty) {
          return SpeechTranscript(
            text: formatted,
            engine: SttEngine.whisper,
            modelLabel: item.config.label,
          );
        }
      } catch (error) {
        lastError = error;
      }
    }

    if (tried == 0) {
      throw const SpeechModelUnavailableException(
        'No compatible offline speech model is installed for this phone.',
      );
    }
    if (lastError != null) {
      throw const SpeechTranscriptionException(
        'Offline speech could not read this recording.',
      );
    }
    throw const SpeechTranscriptionException(
      'No speech was recognised. Try again.',
    );
  }
}

final localSpeechToTextProvider = Provider<LocalSpeechToText>(
  (ref) => LocalSpeechToText(),
);
