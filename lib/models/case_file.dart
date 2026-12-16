import 'domain_intel.dart';
import 'indicator.dart';

/// Triage verdict for a reported message.
enum Verdict { malicious, suspicious, benign, unknown }

extension VerdictLabel on Verdict {
  String get label {
    switch (this) {
      case Verdict.malicious:
        return 'Malicious';
      case Verdict.suspicious:
        return 'Suspicious';
      case Verdict.benign:
        return 'Likely benign';
      case Verdict.unknown:
        return 'Not analysed';
    }
  }
}

/// One triage case: a reported message, the indicators pulled out of it, the
/// registry evidence gathered for those indicators and the verdict.
class CaseFile {
  const CaseFile({
    required this.id,
    required this.ownerId,
    required this.title,
    required this.rawText,
    required this.verdict,
    required this.riskScore,
    this.riskReasons = const <String>[],
    this.indicators = const <Indicator>[],
    this.intel = const <DomainIntel>[],
    this.screenshotPath,
    this.screenshotUrl,
    this.evidenceBase64,
    required this.createdAt,
    required this.updatedAt,
    this.commentCount = 0,
    this.lastCommentBy,
    this.lastCommentAt,
    this.meetingRoom,
  });

  final String id;
  final String ownerId;
  final String title;
  final String rawText;
  final Verdict verdict;
  final int riskScore;
  final List<String> riskReasons;
  final List<Indicator> indicators;
  final List<DomainIntel> intel;

  /// Path in Cloud Storage, for example `screenshots/<uid>/<caseId>.jpg`.
  final String? screenshotPath;
  final String? screenshotUrl;

  /// Fallback evidence for projects where Cloud Storage is unavailable (it
  /// needs the Blaze plan): a capped base64 JPEG stored on the case document.
  final String? evidenceBase64;

  final DateTime createdAt;
  final DateTime updatedAt;
  final int commentCount;
  final String? lastCommentBy;
  final DateTime? lastCommentAt;

  /// Jitsi room name for the case war room.
  final String? meetingRoom;

  bool get hasScreenshot =>
      (screenshotPath != null && screenshotPath!.isNotEmpty) ||
      (screenshotUrl != null && screenshotUrl!.isNotEmpty) ||
      (evidenceBase64 != null && evidenceBase64!.isNotEmpty);

  CaseFile copyWith({
    String? id,
    String? ownerId,
    String? title,
    String? rawText,
    Verdict? verdict,
    int? riskScore,
    List<String>? riskReasons,
    List<Indicator>? indicators,
    List<DomainIntel>? intel,
    String? screenshotPath,
    String? screenshotUrl,
    String? evidenceBase64,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? commentCount,
    String? lastCommentBy,
    DateTime? lastCommentAt,
    String? meetingRoom,
  }) {
    return CaseFile(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      title: title ?? this.title,
      rawText: rawText ?? this.rawText,
      verdict: verdict ?? this.verdict,
      riskScore: riskScore ?? this.riskScore,
      riskReasons: riskReasons ?? this.riskReasons,
      indicators: indicators ?? this.indicators,
      intel: intel ?? this.intel,
      screenshotPath: screenshotPath ?? this.screenshotPath,
      screenshotUrl: screenshotUrl ?? this.screenshotUrl,
      evidenceBase64: evidenceBase64 ?? this.evidenceBase64,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      commentCount: commentCount ?? this.commentCount,
      lastCommentBy: lastCommentBy ?? this.lastCommentBy,
      lastCommentAt: lastCommentAt ?? this.lastCommentAt,
      meetingRoom: meetingRoom ?? this.meetingRoom,
    );
  }

  /// Firestore representation. Dates are written as ISO strings so the model
  /// stays free of Firebase types; the repository converts to Timestamps.
  ///
  /// Absent optional fields are left out rather than written as null: the
  /// security rules treat "present" as "this case carries evidence", so a null
  /// would make a screenshot-less case fail the create rule.
  Map<String, dynamic> toMap() => <String, dynamic>{
        'ownerId': ownerId,
        'title': title,
        'rawText': rawText,
        'verdict': verdict.name,
        'riskScore': riskScore,
        'riskReasons': riskReasons,
        'indicators': indicators.map((Indicator i) => i.toMap()).toList(),
        'intel': intel.map((DomainIntel d) => d.toMap()).toList(),
        'screenshotPath': screenshotPath,
        'screenshotUrl': screenshotUrl,
        'evidenceBase64': evidenceBase64,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'commentCount': commentCount,
        'lastCommentBy': lastCommentBy,
        'lastCommentAt': lastCommentAt?.toUtc().toIso8601String(),
        'meetingRoom': meetingRoom,
      }..removeWhere((String key, dynamic value) => value == null);

  factory CaseFile.fromMap(Map<String, dynamic> map, {String id = ''}) {
    return CaseFile(
      id: id.isEmpty ? ((map['id'] as String?) ?? '') : id,
      ownerId: (map['ownerId'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Untitled case',
      rawText: (map['rawText'] as String?) ?? '',
      verdict: Verdict.values.firstWhere(
        (Verdict v) => v.name == map['verdict'],
        orElse: () => Verdict.unknown,
      ),
      riskScore: _asInt(map['riskScore']),
      riskReasons: (map['riskReasons'] as List<dynamic>?)
              ?.map((dynamic r) => r.toString())
              .toList() ??
          const <String>[],
      indicators: (map['indicators'] as List<dynamic>?)
              ?.whereType<Map<dynamic, dynamic>>()
              .map((Map<dynamic, dynamic> m) =>
                  Indicator.fromMap(Map<String, dynamic>.from(m)))
              .toList() ??
          const <Indicator>[],
      intel: (map['intel'] as List<dynamic>?)
              ?.whereType<Map<dynamic, dynamic>>()
              .map((Map<dynamic, dynamic> m) =>
                  DomainIntel.fromMap(Map<String, dynamic>.from(m)))
              .toList() ??
          const <DomainIntel>[],
      screenshotPath: map['screenshotPath'] as String?,
      screenshotUrl: map['screenshotUrl'] as String?,
      evidenceBase64: map['evidenceBase64'] as String?,
      createdAt: _asDate(map['createdAt']) ?? DateTime.now().toUtc(),
      updatedAt: _asDate(map['updatedAt']) ?? DateTime.now().toUtc(),
      commentCount: _asInt(map['commentCount']),
      lastCommentBy: map['lastCommentBy'] as String?,
      lastCommentAt: _asDate(map['lastCommentAt']),
      meetingRoom: map['meetingRoom'] as String?,
    );
  }

  static int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static DateTime? _asDate(Object? value) {
    if (value is DateTime) return value.toUtc();
    if (value is String) return DateTime.tryParse(value)?.toUtc();
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.round(), isUtc: true);
    }
    return null;
  }
}
