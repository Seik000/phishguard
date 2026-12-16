import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/case_comment_factory.dart';
import '../models/case_file.dart';
import '../services/case_repository.dart';

enum QueueState { idle, loading, ready, empty, error }

/// Owns the triage queue stream and the offline flag.
///
/// The query follows the role: an analyst sees every case, a reporter sees the
/// cases they filed.
class CasesProvider extends ChangeNotifier {
  CasesProvider({CaseRepository? repository})
      : _repository = repository ?? CaseRepository();

  final CaseRepository _repository;

  StreamSubscription<CasesSnapshot>? _subscription;
  Timer? _retryTimer;
  int _permissionRetries = 0;

  /// A brand-new account can reach its first read a moment before the profile
  /// document is visible to the security rules, so the read is refused even
  /// though the account is fine. Both the live stream and the one-shot read
  /// climb the same short ladder before they show that refusal as an error;
  /// a single retry was not enough and the app told a fresh reporter that
  /// their own account was not allowed to read anything.
  static const List<Duration> _permissionBackoff = <Duration>[
    Duration(milliseconds: 400),
    Duration(milliseconds: 1200),
    Duration(milliseconds: 2500),
  ];

  static bool _isPermissionDenied(Object error) =>
      error is FirebaseException && error.code == 'permission-denied';
  String? _uid;
  bool _asAnalyst = false;
  List<CaseFile> _cases = const <CaseFile>[];
  QueueState _state = QueueState.idle;
  String? _error;
  bool _fromCache = false;

  List<CaseFile> get cases => _cases;
  QueueState get state => _state;
  String? get error => _error;
  bool get isFromCache => _fromCache;

  /// What the current query actually asks for. Shown in the app bar so the
  /// query shape is evidence on screen, not an inference from the title.
  String get scopeLabel => _asAnalyst ? 'all cases' : 'my cases';

  int get hostileCount => _cases
      .where((CaseFile c) =>
          c.verdict == Verdict.malicious || c.verdict == Verdict.suspicious)
      .length;

  void watch(String uid, {bool asAnalyst = false}) {
    if (_uid == uid && _asAnalyst == asAnalyst && _subscription != null) {
      return;
    }
    _uid = uid;
    _asAnalyst = asAnalyst;
    _subscribe();
  }

  void retry() {
    if (_uid == null) return;
    if (_asAnalyst) {
      unawaited(_loadOnce());
      return;
    }
    _subscription?.cancel();
    _subscription = null;
    _subscribe();
  }

  /// The analyst view loads once and refreshes on demand, because the live
  /// listener never emitted in the browser build. Reporters keep the stream.
  Future<void> _loadOnce() async {
    final String? uid = _uid;
    if (uid == null) return;
    if (_cases.isEmpty) _state = QueueState.loading;
    _error = null;
    notifyListeners();
    try {
      final CasesSnapshot snapshot = await _fetchWithBackoff(uid);
      _cases = snapshot.cases;
      _fromCache = snapshot.fromCache;
      _state = snapshot.cases.isEmpty ? QueueState.empty : QueueState.ready;
      _error = null;
    } catch (error) {
      // Surface the real thing: a silent loading state is unfixable.
      debugPrint('PhishGuard queue read failed: $error');
      _error = _messageFor(error);
      _state = QueueState.error;
    }
    notifyListeners();
  }

  /// One-shot read with the permission ladder. The analyst view uses this.
  Future<CasesSnapshot> _fetchWithBackoff(String uid) async {
    for (int attempt = 0;; attempt++) {
      try {
        return await _repository
            .fetchCases(ownerId: _asAnalyst ? null : uid)
            .timeout(const Duration(seconds: 12));
      } on FirebaseException catch (error) {
        if (!_isPermissionDenied(error) ||
            attempt >= _permissionBackoff.length) {
          rethrow;
        }
        final Duration wait = _permissionBackoff[attempt];
        debugPrint('PhishGuard queue read refused (attempt ${attempt + 1} of '
            '${_permissionBackoff.length}), retrying in '
            '${wait.inMilliseconds}ms: $error');
        await Future<void>.delayed(wait);
      }
    }
  }

  void _subscribe() {
    final String? uid = _uid;
    if (uid == null) return;
    if (_asAnalyst) {
      _subscription?.cancel();
      _subscription = null;
      // Deferred: _subscribe is called from didChangeDependencies, and a
      // notifyListeners() in the middle of a build is how the queue ended up
      // stuck in its loading state.
      unawaited(Future<void>.microtask(_loadOnce));
      return;
    }
    if (_cases.isEmpty) _state = QueueState.loading;
    _error = null;
    notifyListeners();
    _subscription = _repository
        .watchCases(ownerId: _asAnalyst ? null : uid)
        .timeout(const Duration(seconds: 12))
        .listen(
      (CasesSnapshot snapshot) {
        _permissionRetries = 0;
        _cases = snapshot.cases;
        _fromCache = snapshot.fromCache;
        _state = snapshot.cases.isEmpty ? QueueState.empty : QueueState.ready;
        _error = null;
        notifyListeners();
      },
      onError: (Object error) {
        // A fresh account's first read can be refused before its profile is
        // visible to the rules. Walk the ladder before believing it.
        if (_isPermissionDenied(error) &&
            _permissionRetries < _permissionBackoff.length) {
          final Duration wait = _permissionBackoff[_permissionRetries];
          _permissionRetries++;
          debugPrint('PhishGuard queue stream refused (attempt '
              '$_permissionRetries of ${_permissionBackoff.length}), retrying '
              'in ${wait.inMilliseconds}ms: $error');
          _subscription?.cancel();
          _subscription = null;
          _retryTimer?.cancel();
          _retryTimer = Timer(wait, _subscribe);
          return;
        }
        debugPrint('PhishGuard queue stream failed: $error');
        _error = _messageFor(error);
        _state = QueueState.error;
        notifyListeners();
      },
    );
  }

  static String _messageFor(Object error) {
    if (error is TimeoutException) {
      return 'The queue did not answer within 12 seconds. '
          'This is a timeout, not a permission problem.';
    }
    if (error is FirebaseException) {
      switch (error.code) {
        case 'permission-denied':
          return 'Your account is not allowed to read these cases.';
        case 'unavailable':
          return 'The queue is unreachable right now. Showing what is cached.';
        default:
          return 'Could not load the queue (${error.code}).';
      }
    }
    return 'Could not load the queue.';
  }

  Future<void> addComment({
    required String caseId,
    required String authorId,
    required String authorName,
    required String text,
  }) {
    return _repository.addComment(
      caseId: caseId,
      comment: CaseCommentFactory.build(
        caseId: caseId,
        authorId: authorId,
        authorName: authorName,
        text: text,
      ),
    );
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
