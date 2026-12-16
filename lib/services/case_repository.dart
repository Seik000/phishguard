import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/case_comment.dart';
import '../models/case_file.dart';
import 'meeting_service.dart';

/// One emission of the case queue, with Firestore's own answer on whether the
/// data came from the device cache (that is how the offline banner is driven).
class CasesSnapshot {
  const CasesSnapshot({required this.cases, required this.fromCache});

  final List<CaseFile> cases;
  final bool fromCache;
}

/// All reads and writes for triage cases.
///
/// Firestore is used as a document store with an offline cache, so the queue
/// still opens with no network and shows what it has.
class CaseRepository {
  CaseRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _cases =>
      _db.collection('cases');

  /// The queue. An analyst passes no ownerId and sees every case; a reporter
  /// passes their own uid and sees only what they filed. The security rules
  /// enforce the same split, so a reporter who crafts the query still gets
  /// nothing back.
  Stream<CasesSnapshot> watchCases({String? ownerId}) {
    Query<Map<String, dynamic>> query = _cases;
    if (ownerId != null) {
      query = query.where('ownerId', isEqualTo: ownerId);
    }
    return query
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snapshot) => CasesSnapshot(
              cases: snapshot.docs
                  .map((QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
                      _fromDoc(doc))
                  .toList(growable: false),
              fromCache: snapshot.metadata.isFromCache,
            ));
  }

  Stream<CaseFile> watchCase(String caseId) {
    return _cases.doc(caseId).snapshots().map((DocumentSnapshot<Map<String, dynamic>> doc) => _fromDoc(doc));
  }

  Stream<List<CaseComment>> watchComments(String caseId) {
    return _cases
        .doc(caseId)
        .collection('comments')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snapshot) => snapshot.docs
            .map((QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
                CaseComment.fromMap(doc.data(), id: doc.id, caseId: caseId))
            .toList(growable: false));
  }

  Future<CaseFile> createCase(CaseFile draft) async {
    final DocumentReference<Map<String, dynamic>> ref = _cases.doc();
    final Map<String, dynamic> data = draft.toMap()
      ..['createdAt'] = FieldValue.serverTimestamp()
      ..['updatedAt'] = FieldValue.serverTimestamp()
      ..['meetingRoom'] = MeetingService.roomFor(ref.id);
    await ref.set(data);
    return draft.copyWith(id: ref.id, meetingRoom: MeetingService.roomFor(ref.id));
  }

  /// One-shot read of the same queue. Used for the analyst view: the live
  /// listener proved unreliable in the browser build, and a queue that loads
  /// with a refresh button beats a live one that never emits.
  Future<CasesSnapshot> fetchCases({String? ownerId}) async {
    Query<Map<String, dynamic>> query = _cases;
    if (ownerId != null) {
      query = query.where('ownerId', isEqualTo: ownerId);
    }
    // Server source on purpose: the default source silently falls back to the
    // local cache when the server refuses the read, which turned a permission
    // failure into an empty queue with no error anywhere.
    final QuerySnapshot<Map<String, dynamic>> snapshot = await query
        .orderBy('createdAt', descending: true)
        .limit(100)
        .get(const GetOptions(source: Source.server));
    return CasesSnapshot(
      cases: snapshot.docs
          .map((QueryDocumentSnapshot<Map<String, dynamic>> doc) => _fromDoc(doc))
          .toList(growable: false),
      fromCache: snapshot.metadata.isFromCache,
    );
  }

  /// Moves a case through the workflow. The rules allow an update to these
  /// bookkeeping fields and nothing else, so a filed verdict stays filed.
  Future<void> setStatus(String caseId, String status) {
    return _cases.doc(caseId).update(<String, dynamic>{
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Claims a case for the signed-in analyst.
  Future<void> assignTo(String caseId, String uid, String name) {
    return _cases.doc(caseId).update(<String, dynamic>{
      'assigneeId': uid,
      'assigneeName': name,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> addComment({
    required String caseId,
    required CaseComment comment,
  }) async {
    final DocumentReference<Map<String, dynamic>> caseRef = _cases.doc(caseId);
    // The comment document is the record. The counters on the case are
    // bookkeeping, so they are written separately and a failure there is
    // logged, not surfaced as a failed comment. A case filed before those
    // fields existed can refuse the counter write after the comment is
    // already stored; reporting that as "Comment failed" told the user their
    // note was lost when it had been saved, and the retry posted it twice.
    await caseRef.collection('comments').doc().set(
      comment.toMap()..['createdAt'] = FieldValue.serverTimestamp(),
    );
    try {
      await caseRef.update(<String, dynamic>{
        'commentCount': FieldValue.increment(1),
        'lastCommentBy': comment.authorName,
        'lastCommentAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      debugPrint('Comment saved; case counter update refused: $error');
    }
  }

  Future<void> deleteCase(String caseId) => _cases.doc(caseId).delete();

  CaseFile _fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    return CaseFile.fromMap(<String, dynamic>{
      ...data,
      'createdAt': _toDate(data['createdAt']),
      'updatedAt': _toDate(data['updatedAt']),
      'lastCommentAt': _toDate(data['lastCommentAt']),
    }, id: doc.id);
  }

  static DateTime? _toDate(Object? value) {
    if (value is Timestamp) return value.toDate().toUtc();
    if (value is DateTime) return value.toUtc();
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
    return null;
  }
}
