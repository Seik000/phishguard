import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phishguard/models/case_file.dart';
import 'package:phishguard/models/domain_intel.dart';
import 'package:phishguard/models/indicator.dart';
import 'package:phishguard/utils/indicator_extractor.dart';
import 'package:phishguard/utils/risk_scorer.dart';

void main() {
  const RiskScorer scorer = RiskScorer();
  final DateTime now = DateTime.now().toUtc();

  DomainIntel aged(String domain, int days) => DomainIntel(
        domain: domain,
        registrar: 'Test Registrar',
        registeredAt: now.subtract(Duration(days: days)),
      );

  test('a domain registered days ago with pressure wording is malicious', () {
    final RiskAssessment result = scorer.assess(
      text: 'Urgent: verify your account at https://hbl-verify.top or it will be '
          'suspended',
      indicators: <Indicator>[
        const Indicator(
          type: IndicatorType.url,
          value: 'https://hbl-verify.top',
        ),
      ],
      intel: <String, DomainIntel>{'hbl-verify.top': aged('hbl-verify.top', 3)},
    );

    expect(result.score, greaterThanOrEqualTo(RiskScorer.maliciousThreshold));
    expect(result.verdict, Verdict.malicious);
    expect(
      result.reasons.any((String r) => r.contains('registered 3 day')),
      isTrue,
    );
  });

  test('an old domain with neutral text stays benign', () {
    final RiskAssessment result = scorer.assess(
      text: 'Here is the quarterly report you asked for.',
      indicators: <Indicator>[
        const Indicator(
          type: IndicatorType.url,
          value: 'https://example.com/report',
        ),
      ],
      intel: <String, DomainIntel>{
        'example.com': aged('example.com', 4000),
      },
    );

    expect(result.verdict, Verdict.benign);
    expect(result.score, lessThan(RiskScorer.suspiciousThreshold));
  });

  test('a shortener adds weight on its own', () {
    final RiskAssessment result = scorer.assess(
      text: 'open bit.ly link',
      indicators: <Indicator>[
        const Indicator(type: IndicatorType.url, value: 'https://bit.ly/3xYz'),
      ],
      intel: const <String, DomainIntel>{},
    );
    expect(result.reasons.any((String r) => r.contains('shortener')), isTrue);
    expect(result.score, greaterThanOrEqualTo(15));
  });

  test('a bare IP address is scored as suspicious shape', () {
    final RiskAssessment result = scorer.assess(
      text: 'download from http://192.168.10.4/payload',
      indicators: <Indicator>[
        const Indicator(
          type: IndicatorType.url,
          value: 'http://192.168.10.4/payload',
        ),
      ],
      intel: const <String, DomainIntel>{},
    );
    expect(result.reasons.any((String r) => r.contains('bare IP')), isTrue);
  });

  test('punycode is flagged as a homograph risk', () {
    final RiskAssessment result = scorer.assess(
      text: 'login at xn--pypal-4ve.com',
      indicators: <Indicator>[
        const Indicator(
            type: IndicatorType.domain, value: 'xn--pypal-4ve.com'),
      ],
      intel: const <String, DomainIntel>{},
    );
    expect(result.reasons.any((String r) => r.contains('punycode')), isTrue);
  });

  test('no indicators at all gives an unknown verdict, not benign', () {
    final RiskAssessment result = scorer.assess(
      text: 'lunch at one?',
      indicators: const <Indicator>[],
      intel: const <String, DomainIntel>{},
    );
    expect(result.verdict, Verdict.unknown);
    expect(result.score, 0);
    expect(result.reasons, hasLength(1));
  });

  test('the score never exceeds one hundred', () {
    final RiskAssessment result = scorer.assess(
      text: 'urgent action: verify your account, confirm your password, '
          'confirm your identity, unusual activity, suspended, click here, '
          'login to continue, update your payment, gift card, bitcoin, '
          'crypto wallet, one-time code, otp, bank details, wire transfer, '
          'final warning, act now',
      indicators: <Indicator>[
        const Indicator(type: IndicatorType.url, value: 'http://1.2.3.4/a'),
        const Indicator(
            type: IndicatorType.domain, value: 'xn--pypal-4ve.com'),
        const Indicator(type: IndicatorType.url, value: 'https://bit.ly/x'),
      ],
      intel: <String, DomainIntel>{
        'xn--pypal-4ve.com': aged('xn--pypal-4ve.com', 2),
        'bit.ly': aged('bit.ly', 1),
      },
    );
    expect(result.score, 100);
    expect(result.verdict, Verdict.malicious);
  });

  test('the sample bank SMS comes out malicious, for the reasons a person gives',
      () {
    // The exact file the demo uses, so this cannot drift from the walkthrough.
    final String text =
        File('docs/samples/sample-1-fake-bank-sms.txt').readAsStringSync();
    final ExtractionResult extraction = const IndicatorExtractor().extract(text);
    final String host = extraction.hosts.first;

    final RiskAssessment result = scorer.assess(
      text: text,
      indicators: extraction.indicators,
      // The registry has no record of this name; that is what the live RDAP
      // lookup returns for it.
      unregisteredHosts: <String>{host},
      intel: const <String, DomainIntel>{},
    );

    expect(result.verdict, Verdict.malicious,
        reason: 'an obvious bank phish must not come out merely suspicious');
    expect(result.score, greaterThanOrEqualTo(RiskScorer.maliciousThreshold));
    expect(result.reasons.any((String r) => r.contains('not registered')),
        isTrue);
    expect(result.reasons.any((String r) => r.contains('HBL')), isTrue,
        reason: 'the impersonated brand must be named');
    expect(result.reasons.any((String r) => r.contains('deadline')), isTrue);
    expect(
      result.reasons.any((String r) => r.toLowerCase().contains('defang')),
      isFalse,
      reason: 'defanging is an analyst convention, not evidence of phishing',
    );
  });
}
