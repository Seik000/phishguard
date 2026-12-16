import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/profile_service.dart';

enum AuthStatus { unknown, signedOut, signedIn }

/// Owns the signed-in user and every auth transition.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    AuthService? authService,
    NotificationService? notifications,
    ProfileService? profiles,
  })  : _authService = authService ?? AuthService(),
        _notifications = notifications ?? NotificationService(),
        _profiles = profiles ?? ProfileService() {
    _subscription = _authService.authStateChanges.listen(_onUser);
  }

  final AuthService _authService;
  final NotificationService _notifications;
  final ProfileService _profiles;
  StreamSubscription<User?>? _subscription;

  AuthStatus _status = AuthStatus.unknown;
  User? _user;
  bool _busy = false;
  String? _error;
  String? _fcmToken;
  String? _role;
  bool _profileReady = false;

  AuthStatus get status => _status;
  User? get user => _user;
  bool get busy => _busy;
  String? get error => _error;
  String? get fcmToken => _fcmToken;

  /// `user` or `analyst` once the profile document is read. Null before that,
  /// or when the account has no profile at all.
  String? get role => _role;
  bool get isAnalyst => _role == ProfileService.analystRole;
  bool get isReporter => _role == ProfileService.reporterRole;

  /// True once the profile document has been read (or the read failed). The
  /// queue waits for this: subscribing before the role is known means the
  /// first query is a guess, and a wrong guess shows an empty queue.
  bool get profileReady => _profileReady;

  String get displayName {
    final String? name = _user?.displayName;
    if (name != null && name.trim().isNotEmpty) return name.trim();
    final String? email = _user?.email;
    if (email != null && email.contains('@')) {
      return email.split('@').first;
    }
    return 'Analyst';
  }

  void _onUser(User? user) {
    _user = user;
    _status = user == null ? AuthStatus.signedOut : AuthStatus.signedIn;
    if (user == null) {
      _role = null;
      _profileReady = false;
    }
    notifyListeners();
    if (user != null) {
      unawaited(_bootstrap(user));
    }
  }

  /// Profile first, push second, in that order. The push registration writes
  /// to the same users document, and if it landed first it would create the
  /// document without a role, which the rules then refuse to patch.
  Future<void> _bootstrap(User user) async {
    await _ensureProfile(user);
    await _registerForPush(user.uid);
  }

  /// Every signed-in account needs a profile document: the security rules read
  /// its role before allowing anything on the queue.
  Future<void> _ensureProfile(User user) async {
    try {
      await _profiles.ensureProfile(
        uid: user.uid,
        displayName: displayName,
        email: user.email ?? '',
      );
      _role = await _profiles.role(user.uid);
    } catch (_) {
      // A missing profile shows up as an empty queue, not as a crash.
      _role = null;
    }
    _profileReady = true;
    notifyListeners();
  }

  Future<void> _registerForPush(String uid) async {
    _fcmToken = await _notifications.initialise(uid);
    notifyListeners();
  }

  Future<bool> signIn({required String email, required String password}) async {
    return _run(() => _authService.signIn(email: email, password: password));
  }

  Future<bool> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    return _run(() => _authService.signUp(
          email: email,
          password: password,
          displayName: displayName,
        ));
  }

  Future<void> signOut() async {
    _busy = true;
    notifyListeners();
    try {
      await _authService.signOut();
      _error = null;
    } catch (error) {
      _error = AuthService.friendlyError(error);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> _run(Future<Object?> Function() action) async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      await action();
      return true;
    } catch (error) {
      _error = AuthService.friendlyError(error);
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _notifications.dispose();
    super.dispose();
  }
}
