/// A single observable extracted from a suspicious message.
enum IndicatorType { url, email, domain }

class Indicator {
  const Indicator({
    required this.type,
    required this.value,
    this.wasDefanged = false,
  });

  final IndicatorType type;
  final String value;

  /// True when the source text had the indicator defanged (hxxp, [.]), which
  /// is itself a weak signal that the author knew it was hostile.
  final bool wasDefanged;

  /// Host part used for registry lookups and risk scoring.
  String get host {
    switch (type) {
      case IndicatorType.email:
        final at = value.indexOf('@');
        return at >= 0 ? value.substring(at + 1).toLowerCase() : value.toLowerCase();
      case IndicatorType.url:
        final uri = Uri.tryParse(value);
        if (uri != null && uri.host.isNotEmpty) return uri.host.toLowerCase();
        return value.toLowerCase();
      case IndicatorType.domain:
        return value.toLowerCase();
    }
  }

  bool get isIpLiteral => RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host);

  Map<String, dynamic> toMap() => <String, dynamic>{
        'type': type.name,
        'value': value,
        'wasDefanged': wasDefanged,
      };

  factory Indicator.fromMap(Map<String, dynamic> map) {
    final rawType = map['type'];
    return Indicator(
      type: IndicatorType.values.firstWhere(
        (IndicatorType t) => t.name == rawType,
        orElse: () => IndicatorType.url,
      ),
      value: (map['value'] as String?) ?? '',
      wasDefanged: (map['wasDefanged'] as bool?) ?? false,
    );
  }

  @override
  String toString() => '${type.name}:$value';

  @override
  bool operator ==(Object other) =>
      other is Indicator && other.type == type && other.value == value;

  @override
  int get hashCode => Object.hash(type, value);
}
