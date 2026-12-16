import 'package:flutter_test/flutter_test.dart';
import 'package:phishguard/models/case_comment.dart';
import 'package:phishguard/models/case_file.dart';
import 'package:phishguard/models/domain_intel.dart';
import 'package:phishguard/models/indicator.dart';

void main() {
  group('CaseFile', () {
    test('survives a map round trip', () {
      final CaseFile original = CaseFile(
        id: 'case-1',
        ownerId: 'user-1',
        title: 'Fake bank login',
        rawText: 'verify at https://hbl-verify.top',
        verdict: Verdict.malicious,
        riskScore: 78,
        riskReasons: const <String>['hbl-verify.top: registered 3 day(s) ago (+35)'],
        indicators: const <Indicator>[
          Indicator(type: IndicatorType.url, value: 'https://hbl-verify.top'),
        ],
        intel: <DomainIntel>[
          DomainIntel(
            domain: 'hbl-verify.top',
            registrar: 'NameCheap',
            registeredAt: DateTime.utc(2026, 12, 13),
          ),
        ],
        screenshotPath: 'screenshots/user-1/case-1.jpg',
        createdAt: DateTime.utc(2026, 12, 16, 1, 0),
        updatedAt: DateTime.utc(2026, 12, 16, 1, 5),
        commentCount: 2,
        meetingRoom: 'PhishGuard-case1',
      );

      final CaseFile restored =
          CaseFile.fromMap(original.toMap(), id: original.id);

      expect(restored.title, original.title);
      expect(restored.verdict, Verdict.malicious);
      expect(restored.riskScore, 78);
      expect(restored.indicators.single.host, 'hbl-verify.top');
      expect(restored.intel.single.registrar, 'NameCheap');
      expect(restored.commentCount, 2);
      expect(restored.meetingRoom, 'PhishGuard-case1');
      expect(restored.createdAt, original.createdAt);
    });

    test('missing fields fall back instead of throwing', () {
      final CaseFile restored = CaseFile.fromMap(<String, dynamic>{});

      expect(restored.verdict, Verdict.unknown);
      expect(restored.riskScore, 0);
      expect(restored.indicators, isEmpty);
      expect(restored.title, 'Untitled case');
    });

    test('an unknown verdict string does not crash the parser', () {
      final CaseFile restored = CaseFile.fromMap(<String, dynamic>{
        'verdict': 'something-new-from-a-later-version',
      });
      expect(restored.verdict, Verdict.unknown);
    });

    test('timestamps may arrive as epoch millis', () {
      final CaseFile restored = CaseFile.fromMap(<String, dynamic>{
        'createdAt': 1765845000000,
        'updatedAt': 1765845000000,
      });
      expect(restored.createdAt.isUtc, isTrue);
      expect(restored.createdAt.year, 2025);
    });

    test('hasScreenshot is false when both fields are empty', () {
      final CaseFile item = CaseFile(
        id: 'x',
        ownerId: 'y',
        title: 't',
        rawText: 'r',
        verdict: Verdict.benign,
        riskScore: 0,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      expect(item.hasScreenshot, isFalse);
    });
  });

  group('DomainIntel', () {
    test('ageDays counts from the registration event', () {
      final DomainIntel intel = DomainIntel(
        domain: 'example.com',
        registeredAt: DateTime.now().toUtc().subtract(const Duration(days: 10)),
      );
      expect(intel.ageDays, inInclusiveRange(9, 11));
    });

    test('no registration date means no age, not zero', () {
      const DomainIntel intel = DomainIntel(domain: 'example.com');
      expect(intel.ageDays, isNull);
      expect(intel.hasRegistrationDate, isFalse);
    });

    test('parses a single status string as well as a list', () {
      final DomainIntel single = DomainIntel.fromRdap(
        'example.com',
        <String, dynamic>{'status': 'client hold'},
      );
      expect(single.statuses, <String>['client hold']);
      expect(single.isHeld, isTrue);
    });
  });

  group('CaseComment', () {
    test('reads an ISO timestamp and keeps the author', () {
      final CaseComment comment = CaseComment.fromMap(<String, dynamic>{
        'authorId': 'u1',
        'authorName': 'Sayed',
        'text': 'Called the bank, confirmed fake.',
        'createdAt': '2026-12-16T01:10:00.000Z',
      }, id: 'c1', caseId: 'case-1');

      expect(comment.authorName, 'Sayed');
      expect(comment.createdAt, DateTime.utc(2026, 12, 16, 1, 10));
    });
  });

  test('absent optional fields are left out of the Firestore map', () {
    final CaseFile caseFile = CaseFile(
      id: '',
      ownerId: 'uid-1',
      title: 'Fake HBL login',
      rawText: 'verify your account',
      verdict: Verdict.malicious,
      riskScore: 100,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

    final Map<String, dynamic> map = caseFile.toMap();

    expect(map.values.any((dynamic v) => v == null), isFalse,
        reason: 'a null would make the create rule think evidence is present');
    expect(map.containsKey('evidenceBase64'), isFalse);
    expect(map['title'], 'Fake HBL login');
    expect(map['verdict'], 'malicious');
  });
}
