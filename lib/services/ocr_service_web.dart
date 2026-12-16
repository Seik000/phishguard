/// Browser stand-in for the ML Kit reader.
///
/// Text recognition is an on-device mobile feature; there is nothing to run in
/// a browser tab. The app falls back to the paste path on the same screen.
class OcrService {
  OcrService();

  Future<String> readText(String imagePath) async {
    throw UnsupportedError(
      'Text recognition is not available in the browser. Paste the message '
      'text into the box below instead.',
    );
  }

  Future<void> dispose() async {}
}
