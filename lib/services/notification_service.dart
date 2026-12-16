import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

/// Push notifications for case activity.
///
/// The token is stored on the user's profile so a sender can target the
/// device. Sending is done from the Firebase console for the demo, which is
/// why no server key ever appears in this app.
class NotificationService {
  NotificationService({
    FirebaseMessaging? messaging,
    FirebaseFirestore? firestore,
  })  : _messaging = messaging ?? FirebaseMessaging.instance,
        _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseMessaging _messaging;
  final FirebaseFirestore _db;

  final StreamController<RemoteMessage> _foreground =
      StreamController<RemoteMessage>.broadcast();

  /// Foreground messages, which Android does not show by itself.
  Stream<RemoteMessage> get foregroundMessages => _foreground.stream;

  StreamSubscription<RemoteMessage>? _subscription;

  Future<String?> initialise(String uid) async {
    try {
      final NotificationSettings settings =
          await _messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return null;
      }
      // ignore: deprecated_member_use
      final String? token = await _messaging.getToken();
      if (token != null) {
        await _saveToken(uid, token);
      }
      _subscription ??= FirebaseMessaging.onMessage.listen((RemoteMessage m) {
        _foreground.add(m);
      });
      // ignore: deprecated_member_use
      _messaging.onTokenRefresh.listen((String fresh) => _saveToken(uid, fresh));
      return token;
    } catch (_) {
      // Push is a bonus, not a dependency: the app works without it.
      return null;
    }
  }

  Future<void> _saveToken(String uid, String token) async {
    try {
      await _db.collection('users').doc(uid).set(
        <String, dynamic>{
          'fcmTokens': FieldValue.arrayUnion(<String>[token]),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (_) {
      // Ignored on purpose: a failed token write must not break sign-in.
    }
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    await _foreground.close();
  }
}
