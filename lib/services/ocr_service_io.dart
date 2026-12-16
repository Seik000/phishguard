import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Reads text off a screenshot on the device. Nothing leaves the phone: the
/// recognition model is bundled with the app.
class OcrService {
  OcrService({TextRecognitionScript script = TextRecognitionScript.latin})
      : _recognizer = TextRecognizer(script: script);

  final TextRecognizer _recognizer;
  bool _closed = false;

  Future<String> readText(String imagePath) async {
    final InputImage input = InputImage.fromFilePath(imagePath);
    final RecognizedText recognised = await _recognizer.processImage(input);
    return recognised.text.trim();
  }

  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    await _recognizer.close();
  }
}
