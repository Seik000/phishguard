import 'case_comment.dart';

/// Builds an unsaved comment (no id yet, server sets the timestamp).
class CaseCommentFactory {
  const CaseCommentFactory._();

  static CaseComment build({
    required String caseId,
    required String authorId,
    required String authorName,
    required String text,
  }) {
    return CaseComment(
      id: '',
      caseId: caseId,
      authorId: authorId,
      authorName: authorName,
      text: text.trim(),
      createdAt: DateTime.now().toUtc(),
    );
  }
}
