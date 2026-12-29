import 'package:whisper_ggml/whisper_ggml.dart';

import 'stt_model_config.dart';

abstract interface class WhisperTranscriber {
  Future<String> transcribe(
    String wavPath, {
    required String modelPath,
    required WhisperModelConfig config,
    required String language,
  });
}

/// Runs whisper.cpp against a local GGML file installed by the helper.
class WhisperCppTranscriber implements WhisperTranscriber {
  const WhisperCppTranscriber();

  @override
  Future<String> transcribe(
    String wavPath, {
    required String modelPath,
    required WhisperModelConfig config,
    required String language,
  }) async {
    final whisper = Whisper(
      model: config.isBase ? WhisperModel.base : WhisperModel.tiny,
    );
    final response = await whisper.transcribe(
      transcribeRequest: TranscribeRequest(
        audio: wavPath,
        language: language == 'auto' ? 'auto' : language,
        isNoTimestamps: true,
        isRealtime: true,
        threads: 4,
        noContext: true,
        maxContext: 0,
        suppressNonSpeechTokens: true,
        initialPrompt:
            'Hindi, Hinglish and English mixed speech. Personal khata, '
            'daily journal, reminders and plans. Names, rupee amounts, dates.',
      ),
      modelPath: modelPath,
    );
    return response.text;
  }
}
