/// A message in a case's war-room thread.
class CaseComment {
  const CaseComment({
    required this.id,
    required this.caseId,
    required this.authorId,
    required this.authorName,
    required this.text,
    required this.createdAt,
  });

  final String id;
  final String caseId;
  final String authorId;
  final String authorName;
  final String text;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => <String, dynamic>{
        'authorId': authorId,
        'authorName': authorName,
        'text': text,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  factory CaseComment.fromMap(Map<String, dynamic> map,
      {String id = '', String caseId = ''}) {
    final Object? rawDate = map['createdAt'];
    DateTime created;
    if (rawDate is DateTime) {
      created = rawDate.toUtc();
    } else if (rawDate is String) {
      created = DateTime.tryParse(rawDate)?.toUtc() ?? DateTime.now().toUtc();
    } else if (rawDate is num) {
      created =
          DateTime.fromMillisecondsSinceEpoch(rawDate.round(), isUtc: true);
    } else {
      created = DateTime.now().toUtc();
    }
    return CaseComment(
      id: id,
      caseId: caseId,
      authorId: (map['authorId'] as String?) ?? '',
      authorName: (map['authorName'] as String?) ?? 'Analyst',
      text: (map['text'] as String?) ?? '',
      createdAt: created,
    );
  }
}
