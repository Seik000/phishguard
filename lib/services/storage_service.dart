import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// Thrown when Cloud Storage is not provisioned on the project, which is the
/// normal state on the free Spark plan.
class StorageUnavailable implements Exception {
  const StorageUnavailable(this.reason);

  final String reason;

  @override
  String toString() => 'StorageUnavailable: $reason';
}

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
    try {
      final Reference reference = _storage.ref(path);
      final UploadTask task = reference.putFile(
        file,
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final TaskSnapshot snapshot = await task;
      final String url = await snapshot.ref.getDownloadURL();
      return ScreenshotUpload(path: path, downloadUrl: url);
    } on FirebaseException catch (error) {
      // storage/unauthorized, storage/unknown and object-not-found all mean the
      // same thing here: no bucket to write to on this project.
      throw StorageUnavailable('${error.code}: ${error.message}');
    }
  }

  /// Small enough to live on a Firestore document (1 MB limit per document).
  static const int maxInlineBytes = 600000;

  Future<String?> inlineBase64(File file) async {
    final int size = await file.length();
    if (size > maxInlineBytes) return null;
    final List<int> bytes = await file.readAsBytes();
    return base64Encode(bytes);
  }

  Future<void> deleteScreenshot(String path) => _storage.ref(path).delete();
}
