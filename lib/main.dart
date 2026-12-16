import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'firebase_web_config.dart';
import 'theme/app_theme.dart';

/// Handles a push while the app is in the background or closed. Android shows
/// the notification itself; this hook exists so the SDK has a registered
/// handler and data-only messages are not dropped.
@pragma('vm:entry-point')
Future<void> _backgroundPush(RemoteMessage message) async {
  await Firebase.initializeApp();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Object? setupError;
  try {
    if (kIsWeb) {
      final FirebaseOptions? options = webFirebaseOptions();
      if (options == null) {
        throw StateError(
          'The web build was compiled without its Firebase options. Rebuild '
          'with the --dart-define values listed in the README (web section).',
        );
      }
      await Firebase.initializeApp(options: options);
      // The browser keeps its own cache; the unlimited-cache setting is an
      // Android/desktop option and is rejected on web.
      FirebaseFirestore.instance.settings =
          const Settings(persistenceEnabled: true);
    } else {
      await Firebase.initializeApp();
      // Offline persistence: the queue opens from the device cache with no
      // network, which is the offline case in the report.
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
      FirebaseMessaging.onBackgroundMessage(_backgroundPush);
    }
  } catch (error) {
    setupError = error;
  }

  if (setupError != null) {
    runApp(_SetupErrorApp(error: setupError));
    return;
  }
  runApp(const PhishGuardApp());
}

/// Shown instead of a crash when the Firebase config file is missing, which is
/// the first thing anyone cloning this repository will hit.
class _SetupErrorApp extends StatelessWidget {
  const _SetupErrorApp({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.settings_suggest_rounded,
                      size: 40, color: AppTheme.warn),
                  const SizedBox(height: 16),
                  const Text(
                    'Firebase is not configured',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFE7EDF7),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Add android/app/google-services.json from the Firebase '
                    'console, then rebuild. The README has the exact steps. '
                    'For the web build, pass the FIREBASE_WEB_* --dart-define '
                    'values described in the README.',
                    style: TextStyle(color: AppTheme.muted, height: 1.45),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.panel,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.line),
                    ),
                    child: Text(
                      '$error',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontFamily: 'monospace',
                        color: Color(0xFFCBD5E1),
                      ),
                    ),
                  ),
                  if (kDebugMode) ...<Widget>[
                    const SizedBox(height: 12),
                    const Text(
                      'Debug build: this message is expected when running the '
                      'unit tests or a checkout without the config file.',
                      style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
