import 'package:flutter_test/flutter_test.dart';
import 'package:phishguard/models/indicator.dart';
import 'package:phishguard/utils/indicator_extractor.dart';

void main() {
  const IndicatorExtractor extractor = IndicatorExtractor();

  group('IndicatorExtractor', () {
    test('finds a plain URL and its host', () {
      final ExtractionResult result = extractor.extract(
        'Please confirm at https://secure-hbl-verify.com/login.php today',
      );
      final Indicator url =
          result.indicators.firstWhere((Indicator i) => i.type == IndicatorType.url);
      expect(url.value, 'https://secure-hbl-verify.com/login.php');
      expect(url.host, 'secure-hbl-verify.com');
    });

    test('re-arms defanged links and flags them', () {
      final ExtractionResult result = extractor.extract(
        'the link is hxxp://evil-payments[.]com/verify and that is all',
      );
      final Indicator url =
          result.indicators.firstWhere((Indicator i) => i.type == IndicatorType.url);
      expect(url.value, 'http://evil-payments.com/verify');
      expect(url.wasDefanged, isTrue);
      expect(result.notes, isNotEmpty);
    });

    test('extracts e-mail addresses without also reporting their domain twice',
        () {
      final ExtractionResult result = extractor.extract(
        'reply to support@hbl-secure-alerts.com to unlock the account',
      );
      expect(
        result.indicators.where((Indicator i) => i.type == IndicatorType.email),
        hasLength(1),
      );
      expect(
        result.indicators.where((Indicator i) => i.type == IndicatorType.domain),
        isEmpty,
      );
    });

    test('ignores file names that look like domains', () {
      final ExtractionResult result = extractor.extract(
        'see invoice.pdf and screenshot.png attached',
      );
      expect(result.indicators, isEmpty);
    });

    test('does not report the same indicator twice', () {
      final ExtractionResult result = extractor.extract(
        'visit https://pay-now.top and again https://pay-now.top later',
      );
      expect(result.indicators.where((Indicator i) => i.type == IndicatorType.url),
          hasLength(1));
    });

    test('trims sentence punctuation off a URL', () {
      final ExtractionResult result = extractor.extract(
        'go to https://login-verify.top/reset.',
      );
      expect(result.indicators.single.value, 'https://login-verify.top/reset');
    });

    test('bare domains are reported when there is no scheme', () {
      final ExtractionResult result = extractor.extract(
        'the site account-verify-online.net is asking for your card',
      );
      expect(
        result.indicators.any((Indicator i) =>
            i.type == IndicatorType.domain &&
            i.value == 'account-verify-online.net'),
        isTrue,
      );
    });
  });
}
