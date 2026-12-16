import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../services/auth_service.dart';
import '../services/notification_service.dart';

enum AuthStatus { unknown, signedOut, signedIn }

/// Owns the signed-in user and every auth transition.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    AuthService? authService,
    NotificationService? notifications,
  })  : _authService = authService ?? AuthService(),
        _notifications = notifications ?? NotificationService() {
    _subscription = _authService.authStateChanges.listen(_onUser);
  }

  final AuthService _authService;
  final NotificationService _notifications;
  StreamSubscription<User?>? _subscription;

  AuthStatus _status = AuthStatus.unknown;
  User? _user;
  bool _busy = false;
  String? _error;
  String? _fcmToken;

  AuthStatus get status => _status;
  User? get user => _user;
  bool get busy => _busy;
  String? get error => _error;
  String? get fcmToken => _fcmToken;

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
    notifyListeners();
    if (user != null) {
      unawaited(_registerForPush(user.uid));
    }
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
