import 'package:record/record.dart';

/// Records 16 kHz mono WAV, the input the ASR models expect.
/// Encrypt the file (VaultCipher) once transcription is done.
class VoiceRecorder {
  final _recorder = AudioRecorder();

  Future<bool> start(String path) async {
    if (!await _recorder.hasPermission()) return false;
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );
    return true;
  }

  Future<String?> stop() => _recorder.stop();

  Future<void> dispose() => _recorder.dispose();
}
