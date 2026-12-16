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

  /// TLDs that carry a disproportionate share of abuse. Not evidence on its
  /// own; one more thing an analyst weighs.
  static const Set<String> highAbuseTlds = <String>{
    'top', 'xyz', 'click', 'zip', 'gq', 'tk', 'ml', 'cf', 'ga', 'work',
    'support', 'sbs', 'rest', 'buzz', 'cam', 'icu', 'cyou', 'monster',
  };

  /// Brand name -> the registrable domains that brand actually uses. A host
  /// that carries the name without being one of these is impersonation, which
  /// is a claim a person can check by hand.
  static const Map<String, Set<String>> brandDomains = <String, Set<String>>{
    'hbl': <String>{'hbl.com'},
    'ubl': <String>{'ubl.com'},
    'mcb': <String>{'mcb.com.pk'},
    'meezan': <String>{'meezanbank.com'},
    'easypaisa': <String>{'easypaisa.com.pk'},
    'jazzcash': <String>{'jazzcash.com.pk'},
    'sadapay': <String>{'sadapay.pk'},
    'nayapay': <String>{'nayapay.com'},
    'paypal': <String>{'paypal.com'},
    'apple': <String>{'apple.com', 'icloud.com'},
    'microsoft': <String>{'microsoft.com', 'live.com', 'office.com'},
    'google': <String>{'google.com', 'gmail.com'},
    'amazon': <String>{'amazon.com'},
    'netflix': <String>{'netflix.com'},
    'whatsapp': <String>{'whatsapp.com'},
    'facebook': <String>{'facebook.com'},
    'instagram': <String>{'instagram.com'},
    'binance': <String>{'binance.com'},
    'coinbase': <String>{'coinbase.com'},
    'dhl': <String>{'dhl.com'},
    'fedex': <String>{'fedex.com'},
    'visa': <String>{'visa.com'},
    'mastercard': <String>{'mastercard.com'},
    'stripe': <String>{'stripe.com'},
  };

  /// A clock the reader is being pushed against.
  static const List<String> _deadlinePhrases = <String>[
    'within 24 hours',
    'within 48 hours',
    'within 72 hours',
    '24 hours',
    '48 hours',
    'account will be closed',
    'will be suspended',
    'will be blocked',
    'final notice',
    'last warning',
    'expires today',
  ];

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
    Set<String> unregisteredHosts = const <String>{},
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
    }

    // 2b. The registry has no record of the name. A domain that was never
    // registered cannot belong to the bank it claims to be.
    for (final String host in hosts) {
      if (unregisteredHosts.contains(host)) {
        score += 25;
        reasons.add('$host: the registry has no record of this domain, so it '
            'is not registered (+25)');
      }
    }

    // 2c. A brand name on a domain the brand does not own.
    for (final String host in hosts) {
      final String registrable = _registrable(host);
      final String label = registrable.split('.').first;
      for (final MapEntry<String, Set<String>> brand in brandDomains.entries) {
        if (!label.contains(brand.key) && !host.contains(brand.key)) continue;
        if (brand.value.contains(registrable)) continue;
        score += 20;
        reasons.add('$host: carries the ${brand.key.toUpperCase()} name but '
            'is not ${brand.value.first} (+20)');
        break;
      }
    }

    // 2d. A high-abuse TLD.
    for (final String host in hosts) {
      final List<String> labels = host.split('.');
      final String tld = labels.isEmpty ? '' : labels.last;
      if (highAbuseTlds.contains(tld)) {
        score += 10;
        reasons.add('$host: .$tld carries a disproportionate share of abuse '
            '(+10)');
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

    // 3a. A deadline. Pressure plus a clock is how these messages work.
    final List<String> deadlines = <String>[];
    for (final String phrase in _deadlinePhrases) {
      if (haystack.contains(phrase)) deadlines.add(phrase);
    }
    if (deadlines.isNotEmpty) {
      final int points = (deadlines.length * 10).clamp(0, 20);
      score += points;
      reasons.add('A deadline is being set: ${deadlines.join(', ')} '
          '(+$points)');
    }

    // 3b. The combination that matters most: a domain too young to have a
    // reputation, in a message that is asking for a credential. Either signal
    // alone is weak; together they are the classic phishing shape.
    final bool youngDomain = hosts.any((String host) {
      final int? age = intel[host]?.ageDays;
      return (age != null && age < 90) || unregisteredHosts.contains(host);
    });
    if (youngDomain && hits.isNotEmpty) {
      score += 10;
      reasons.add('A domain with no history (new, or not registered at all) is '
          'asking for a credential, which is the standard phishing shape '
          '(+10)');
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

  /// The registrable domain, near enough for scoring: handles two-label
  /// endings such as com.pk and co.uk.
  static String _registrable(String host) {
    final List<String> labels = host.split('.');
    if (labels.length <= 2) return host;
    final String secondLast = labels[labels.length - 2];
    const Set<String> compound = <String>{'co', 'com', 'net', 'org', 'gov', 'edu', 'ac'};
    if (compound.contains(secondLast)) {
      return labels.sublist(labels.length - 3).join('.');
    }
    return labels.sublist(labels.length - 2).join('.');
  }

  static bool _isIpLiteral(String host) =>
      RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host);
}
