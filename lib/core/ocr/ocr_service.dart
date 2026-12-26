import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// ML Kit OCR. Devanagari works on Android only with this plugin; on iOS it
/// falls back to Latin, so Hindi text is lost there (see docs/MODELS.md).
class OcrService {
  Future<String> read(String imagePath, {bool hindi = false}) async {
    final script = hindi
        // Looked up by prefix: the plugin spells this enum value unusually.
        ? TextRecognitionScript.values.firstWhere(
            (s) => s.name.startsWith('devan'),
          )
        : TextRecognitionScript.latin;
    final recognizer = TextRecognizer(script: script);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(imagePath),
      );
      return result.text;
    } finally {
      await recognizer.close();
    }
  }
}
