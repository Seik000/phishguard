import 'package:firebase_auth/firebase_auth.dart';

/// Thin wrapper over Firebase Authentication so the UI never imports Firebase.
class AuthService {
  AuthService({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<UserCredential> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final UserCredential credential =
        await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final User? user = credential.user;
    if (user != null && displayName.trim().isNotEmpty) {
      await user.updateDisplayName(displayName.trim());
      await user.reload();
    }
    return credential;
  }

  Future<void> signOut() => _auth.signOut();

  /// Turns Firebase's error codes into something an analyst can act on.
  static String friendlyError(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'invalid-email':
          return 'That does not look like an e-mail address.';
        case 'user-disabled':
          return 'This account has been disabled.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Wrong e-mail or password.';
        case 'email-already-in-use':
          return 'An account already exists for that e-mail. Sign in instead.';
        case 'weak-password':
          return 'Use at least eight characters, mixing letters and numbers.';
        case 'operation-not-allowed':
          return 'E-mail sign-in is switched off for this project.';
        case 'too-many-requests':
          return 'Too many attempts. Wait a minute and try again.';
        case 'network-request-failed':
          return 'No connection. Check the network and retry.';
        default:
          return error.message ?? 'Sign-in failed (${error.code}).';
      }
    }
    return 'Something went wrong. Try again.';
  }
}
