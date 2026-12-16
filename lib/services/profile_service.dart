import 'package:cloud_firestore/cloud_firestore.dart';

/// The analyst's profile document in `users/{uid}`.
///
/// The role lives here and nowhere else. The security rules read it with
/// `get()` before they allow anything on the shared case queue, so an account
/// without a profile, or with any role other than `analyst`, sees nothing.
/// The client never gets to choose its own role beyond the one value the rules
/// accept at sign-up.
class ProfileService {
  ProfileService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// The two roles. A reporter files cases and sees only their own; an
  /// analyst sees the whole queue and can work any case. The role is read by
  /// the security rules with get(), so a client cannot assert its own.
  static const String reporterRole = 'user';
  static const String analystRole = 'analyst';

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('users').doc(uid);

  /// Creates the profile on first sign-in and refreshes the display name and
  /// e-mail after that. The role is written once, at creation.
  Future<void> ensureProfile({
    required String uid,
    required String displayName,
    required String email,
  }) async {
    final DocumentReference<Map<String, dynamic>> ref = _doc(uid);
    final DocumentSnapshot<Map<String, dynamic>> snapshot = await ref.get();
    if (snapshot.exists) {
      final Map<String, dynamic> data = snapshot.data() ?? <String, dynamic>{};
      // A profile written before roles existed has no role field. Fill it in
      // once, as the reporter role; the rules allow that single transition and
      // no other change to a role. Any other profile keeps what it has:
      // promotion to analyst happens in the Firebase console, never here.
      final Map<String, dynamic> update = <String, dynamic>{
        'displayName': displayName,
        'email': email,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (!data.containsKey('role')) {
        update['role'] = reporterRole;
      }
      await ref.set(update, SetOptions(merge: true));
      return;
    }
    await ref.set(<String, dynamic>{
      'role': reporterRole,
      'displayName': displayName,
      'email': email,
      'fcmTokens': <String>[],
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Reads the role back, so the UI can say why a queue is empty instead of
  /// looking broken.
  Future<String?> role(String uid) async {
    final DocumentSnapshot<Map<String, dynamic>> snapshot = await _doc(uid).get();
    return snapshot.data()?['role'] as String?;
  }
}
