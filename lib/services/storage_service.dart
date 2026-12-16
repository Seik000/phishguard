import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

/// Where a screenshot ended up.
class ScreenshotUpload {
  const ScreenshotUpload({required this.path, required this.downloadUrl});

  final String path;
  final String downloadUrl;
}

/// Screenshot evidence in Cloud Storage.
///
/// Layout: screenshots/<uid>/<caseId>.jpg - the uid first so the security rule
/// can match it without a lookup.
class StorageService {
  StorageService({FirebaseStorage? storage})
      : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  static const int maxBytes = 5 * 1024 * 1024;

  Future<ScreenshotUpload> uploadScreenshot({
    required String uid,
    required String caseId,
    required File file,
  }) async {
    final int size = await file.length();
    if (size > maxBytes) {
      throw StateError('Screenshot is ${(size / 1024 / 1024).toStringAsFixed(1)} MB, over the 5 MB limit.');
    }
    final String path = 'screenshots/$uid/$caseId.jpg';
    final Reference reference = _storage.ref(path);
    final UploadTask task = reference.putFile(
      file,
      SettableMetadata(contentType: 'image/jpeg'),
    );
    final TaskSnapshot snapshot = await task;
    final String url = await snapshot.ref.getDownloadURL();
    return ScreenshotUpload(path: path, downloadUrl: url);
  }

  Future<void> deleteScreenshot(String path) => _storage.ref(path).delete();
}
