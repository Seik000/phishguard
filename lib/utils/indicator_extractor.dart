import '../models/indicator.dart';

/// Result of scanning a message body for observables.
class ExtractionResult {
  const ExtractionResult({required this.indicators, required this.notes});

  final List<Indicator> indicators;

  /// Human-readable notes about what was normalised, shown in the UI.
  final List<String> notes;

  List<String> get hosts => indicators
      .map((Indicator i) => i.host)
      .where((String h) => h.isNotEmpty)
      .toSet()
      .toList(growable: false);
}

/// Pulls URLs, e-mail addresses and bare domains out of free text.
///
/// Handles defanged text (hxxp://, example[.]com) because that is how hostile
/// messages are usually pasted into a ticket.
class IndicatorExtractor {
  const IndicatorExtractor();

  static final RegExp _emailPattern = RegExp(
    r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,24}',
  );

  static final RegExp _urlPattern = RegExp(
    'https?://[^\\s<>"\')\\]]+',
    caseSensitive: false,
  );

  static final RegExp _domainPattern = RegExp(
    r'\b(?:[A-Za-z0-9](?:[A-Za-z0-9\-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,24}\b',
  );

  static const Set<String> _fileExtensions = <String>{
    'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'svg', 'pdf', 'doc', 'docx',
    'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'csv', 'zip', 'rar', '7z', 'exe',
    'dll', 'apk', 'msi', 'iso', 'mp3', 'mp4', 'mov', 'avi', 'json', 'xml',
    'html', 'htm', 'css', 'js', 'dart', 'py', 'java', 'kt', 'sh', 'bat',
  };

  ExtractionResult extract(String text) {
    final List<String> notes = <String>[];
    final List<Indicator> found = <Indicator>[];
    final Set<String> seen = <String>{};

    final String normalised = _refang(text, notes);
    final List<_Span> taken = <_Span>[];

    void add(Indicator indicator) {
      final String key = '${indicator.type.name}|${indicator.value}';
      if (!seen.add(key)) return;
      found.add(indicator);
    }

    for (final RegExpMatch match in _emailPattern.allMatches(normalised)) {
      final String value = match.group(0)!;
      taken.add(_Span(match.start, match.end));
      add(Indicator(
        type: IndicatorType.email,
        value: value,
        wasDefanged: normalised != text,
      ));
    }

    for (final RegExpMatch match in _urlPattern.allMatches(normalised)) {
      final String raw = match.group(0)!;
      final String value = _trimTrailing(raw);
      taken.add(_Span(match.start, match.end));
      add(Indicator(
        type: IndicatorType.url,
        value: value,
        wasDefanged: normalised != text,
      ));
    }

    for (final RegExpMatch match in _domainPattern.allMatches(normalised)) {
      if (taken.any((_Span s) => match.start >= s.start && match.end <= s.end)) {
        continue;
      }
      final String value = match.group(0)!;
      final String tld = value.split('.').last.toLowerCase();
      if (_fileExtensions.contains(tld)) continue;
      add(Indicator(
        type: IndicatorType.domain,
        value: value,
        wasDefanged: normalised != text,
      ));
    }

    return ExtractionResult(indicators: found, notes: notes);
  }

  /// Undoes the usual defanging so the same patterns match everything.
  static String _refang(String text, List<String> notes) {
    String out = text;
    if (RegExp(r'\[\.\]|\(\.\)|\[dot\]', caseSensitive: false).hasMatch(out)) {
      out = out
          .replaceAll(RegExp(r'\[\.\]'), '.')
          .replaceAll(RegExp(r'\(\.\)'), '.')
          .replaceAll(RegExp(r'\[dot\]', caseSensitive: false), '.');
      notes.add('Defanged dots re-armed before extraction.');
    }
    if (RegExp(r'hxxps?://', caseSensitive: false).hasMatch(out)) {
      out = out
          .replaceAll(RegExp(r'hxxps://', caseSensitive: false), 'https://')
          .replaceAll(RegExp(r'hxxp://', caseSensitive: false), 'http://');
      notes.add('hxxp scheme restored to http.');
    }
    return out;
  }

  /// Strips sentence punctuation that the URL pattern happily swallows.
  static String _trimTrailing(String value) {
    String out = value;
    while (out.isNotEmpty) {
      final String last = out[out.length - 1];
      if (last == '.' || last == ',' || last == ';' || last == ':' ||
          last == '!' || last == '?') {
        out = out.substring(0, out.length - 1);
      } else {
        break;
      }
    }
    return out;
  }
}

class _Span {
  const _Span(this.start, this.end);
  final int start;
  final int end;
}
