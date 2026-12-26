/// Implement with sherpa_onnx (see docs/MODELS.md).
abstract interface class SpeechToText {
  /// [wavPath] is a 16 kHz mono WAV file.
  Future<String> transcribe(String wavPath);
}
