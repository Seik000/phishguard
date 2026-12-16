import '../models/case_file.dart';
import '../models/domain_intel.dart';
import '../models/indicator.dart';

/// The verdict plus every reason that produced it.
class RiskAssessment {
  const RiskAssessment({
    required this.score,
    required this.verdict,
    required this.reasons,
  });

  final int score;
  final Verdict verdict;

  /// One line per scoring rule that fired, with its weight. The UI shows these
  /// so an analyst can disagree with the machine.
  final List<String> reasons;

  static const RiskAssessment empty = RiskAssessment(
    score: 0,
    verdict: Verdict.unknown,
    reasons: <String>[],
  );
}

/// A deliberately small, explainable scoring model.
///
/// Each rule adds a fixed weight and records why. Nothing here is learned: the
/// point is that every number on screen can be traced to a sentence in the
/// report, which is what makes the verdict defensible.
class RiskScorer {
  const RiskScorer();

  static const int maliciousThreshold = 60;
  static const int suspiciousThreshold = 30;

  /// Hosts that hide the real destination.
  static const Set<String> shorteners = <String>{
    'bit.ly', 'tinyurl.com', 't.co', 'goo.gl', 'cutt.ly', 'is.gd', 'rb.gy',
    'shorturl.at', 'rebrand.ly', 'ow.ly', 'buff.ly', 'tiny.cc', 't.ly',
    'shorte.st', 'adf.ly', 'bl.ink', 's.id', 'lnkd.in',
  };

  /// Language that only appears when someone wants a credential or a payment.
  static const List<String> _pressurePhrases = <String>[
    'verify your account',
    'confirm your password',
    'confirm your identity',
    'unusual activity',
    'suspended',
    'click here',
    'login to continue',
    'sign in to continue',
    'update your payment',
    'gift card',
    'bitcoin',
    'crypto wallet',
    'one-time code',
    'otp',
    'bank details',
    'wire transfer',
    'urgent action',
    'final warning',
    'act now',
  ];

  RiskAssessment assess({
    required String text,
    required List<Indicator> indicators,
    required Map<String, DomainIntel> intel,
  }) {
    final List<String> reasons = <String>[];
    int score = 0;

    final List<String> hosts = indicators
        .map((Indicator i) => i.host)
        .where((String h) => h.isNotEmpty && !_isIpLiteral(h))
        .toSet()
        .toList(growable: false);

    // 1. Registry age. A domain registered days ago cannot be a bank.
    for (final String host in hosts) {
      final DomainIntel? domain = intel[host];
      if (domain == null) continue;
      final int? age = domain.ageDays;
      if (age == null) {
        score += 8;
        reasons.add('$host: the registry publishes no registration date (+8)');
      } else if (age < 0) {
        score += 20;
        reasons.add('$host: registration date is in the future (+20)');
      } else if (age < 30) {
        score += 35;
        reasons.add('$host: registered $age day(s) ago (+35)');
      } else if (age < 90) {
        score += 22;
        reasons.add('$host: registered $age days ago (+22)');
      } else if (age < 365) {
        score += 12;
        reasons.add('$host: registered $age days ago (+12)');
      } else {
        reasons.add('$host: registered ${(age / 365).floor()} year(s) ago (+0)');
      }
      if (domain.isHeld) {
        score += 10;
        reasons.add('$host: registry status is client hold (+10)');
      }
    }

    // 2. Shape of the indicator itself.
    final Set<String> seenShapes = <String>{};
    for (final Indicator indicator in indicators) {
      final String host = indicator.host;
      if (host.isEmpty || !seenShapes.add(host)) continue;
      if (indicator.isIpLiteral) {
        score += 18;
        reasons.add('$host: a bare IP address instead of a name (+18)');
      }
      if (host.startsWith('xn--') || host.contains('.xn--')) {
        score += 15;
        reasons.add('$host: punycode name, a homograph risk (+15)');
      }
      if (shorteners.contains(host)) {
        score += 15;
        reasons.add('$host: link shortener hides the destination (+15)');
      }
      if (indicator.wasDefanged) {
        score += 6;
        reasons.add('$host: pasted defanged, the sender expected it to be '
            'handled with care (+6)');
      }
    }

    // 3. Language. Capped so one long message cannot max the score alone.
    final String haystack = text.toLowerCase();
    final List<String> hits = <String>[];
    for (final String phrase in _pressurePhrases) {
      if (haystack.contains(phrase)) hits.add(phrase);
    }
    if (hits.isNotEmpty) {
      final int points = (hits.length * 8).clamp(0, 24);
      score += points;
      reasons.add('Credential-pressure wording: ${hits.join(', ')} (+$points)');
    }

    // 3b. The combination that matters most: a domain too young to have a
    // reputation, in a message that is asking for a credential. Either signal
    // alone is weak; together they are the classic phishing shape.
    final bool youngDomain = hosts.any((String host) {
      final int? age = intel[host]?.ageDays;
      return age != null && age < 90;
    });
    if (youngDomain && hits.isNotEmpty) {
      score += 10;
      reasons.add('A domain under 90 days old is asking for a credential, '
          'which is the standard phishing shape (+10)');
    }

    // 4. Nothing to look at.
    if (indicators.isEmpty && intel.isEmpty) {
      return const RiskAssessment(
        score: 0,
        verdict: Verdict.unknown,
        reasons: <String>[
          'No URL, domain or address in the message, so there is nothing to '
              'check against the registry.',
        ],
      );
    }

    final int capped = score.clamp(0, 100);
    final Verdict verdict;
    if (capped >= maliciousThreshold) {
      verdict = Verdict.malicious;
    } else if (capped >= suspiciousThreshold) {
      verdict = Verdict.suspicious;
    } else {
      verdict = Verdict.benign;
    }
    return RiskAssessment(score: capped, verdict: verdict, reasons: reasons);
  }

  static bool _isIpLiteral(String host) =>
      RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host);
}
