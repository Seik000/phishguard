import 'package:firebase_core/firebase_core.dart';

/// Firebase options for the web build.
///
/// The values are read from `--dart-define` at build time so no key literal is
/// stored in the repository. On Android the config still comes from
/// `google-services.json`, which is gitignored.
///
/// A Firebase web config is not a secret: it ships inside the JavaScript of
/// every Firebase web app and identifies the project rather than authorising
/// it. Access is decided by the security rules and the Auth authorised-domain
/// list, not by this key.
FirebaseOptions? webFirebaseOptions() {
  const String apiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
  const String appId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
  const String messagingSenderId =
      String.fromEnvironment('FIREBASE_WEB_MESSAGING_SENDER_ID');
  const String projectId = String.fromEnvironment('FIREBASE_WEB_PROJECT_ID');
  const String authDomain = String.fromEnvironment('FIREBASE_WEB_AUTH_DOMAIN');
  const String storageBucket =
      String.fromEnvironment('FIREBASE_WEB_STORAGE_BUCKET');

  if (apiKey.isEmpty || appId.isEmpty || projectId.isEmpty) return null;
  return FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    authDomain: authDomain.isEmpty ? null : authDomain,
    storageBucket: storageBucket.isEmpty ? null : storageBucket,
  );
}
