/// On-device text recognition.
///
/// ML Kit ships no browser implementation, so the web build gets a stub that
/// explains itself instead of pretending to read the image. The mobile
/// implementation is the real one and is what the report describes.
library;
export 'ocr_service_web.dart' if (dart.library.io) 'ocr_service_io.dart';
