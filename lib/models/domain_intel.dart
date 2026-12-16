/// Registration facts for a domain, parsed from an RDAP response.
///
/// Kept free of Flutter and Firebase imports so it can be unit tested with a
/// real registry payload.
class DomainIntel {
  const DomainIntel({
    required this.domain,
    this.registrar,
    this.registeredAt,
    this.expiresAt,
    this.statuses = const <String>[],
    this.queriedVia,
  });

  final String domain;
  final String? registrar;
  final DateTime? registeredAt;
  final DateTime? expiresAt;
  final List<String> statuses;

  /// Registry base URL the answer came from, for the audit trail.
  final String? queriedVia;

  bool get hasRegistrationDate => registeredAt != null;

  int? get ageDays {
    final DateTime? reg = registeredAt;
    if (reg == null) return null;
    return DateTime.now().toUtc().difference(reg.toUtc()).inDays;
  }

  bool get isHeld =>
      statuses.any((String s) => s.toLowerCase().contains('client hold'));

  /// Parses an RDAP domain object (RFC 9083).
  factory DomainIntel.fromRdap(
    String domain,
    Map<String, dynamic> json, {
    String? queriedVia,
  }) {
    DateTime? registered;
    DateTime? expires;
    final Object? events = json['events'];
    if (events is List) {
      for (final Object? event in events) {
        if (event is! Map) continue;
        final String? action =
            event['eventAction']?.toString().toLowerCase();
        final DateTime? date = _parseDate(event['eventDate']);
        if (date == null) continue;
        if (action == 'registration') registered ??= date;
        if (action == 'expiration') expires ??= date;
      }
    }

    String? registrar;
    final Object? entities = json['entities'];
    if (entities is List) {
      for (final Object? entity in entities) {
        if (entity is! Map) continue;
        final Object? roles = entity['roles'];
        final bool isRegistrar = roles is List &&
            roles
                .map((Object? r) => r.toString().toLowerCase())
                .contains('registrar');
        if (!isRegistrar) continue;
        registrar = _registrarName(entity['vcardArray']);
        if (registrar != null) break;
      }
    }

    final List<String> statuses = <String>[];
    final Object? status = json['status'];
    if (status is List) {
      for (final Object? s in status) {
        statuses.add(s.toString());
      }
    } else if (status is String) {
      statuses.add(status);
    }

    return DomainIntel(
      domain: domain,
      registrar: registrar,
      registeredAt: registered,
      expiresAt: expires,
      statuses: statuses,
      queriedVia: queriedVia,
    );
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }

  static String? _registrarName(Object? vcardArray) {
    if (vcardArray is! List || vcardArray.length < 2) return null;
    final Object? properties = vcardArray[1];
    if (properties is! List) return null;
    for (final Object? property in properties) {
      if (property is! List || property.length < 4) continue;
      if (property[0].toString().toLowerCase() != 'fn') continue;
      final Object? value = property[3];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'domain': domain,
        'registrar': registrar,
        'registeredAt': registeredAt?.toIso8601String(),
        'expiresAt': expiresAt?.toIso8601String(),
        'statuses': statuses,
        'queriedVia': queriedVia,
      };

  factory DomainIntel.fromMap(Map<String, dynamic> map) {
    return DomainIntel(
      domain: (map['domain'] as String?) ?? '',
      registrar: map['registrar'] as String?,
      registeredAt: _parseDate(map['registeredAt']),
      expiresAt: _parseDate(map['expiresAt']),
      statuses: (map['statuses'] as List<dynamic>?)
              ?.map((dynamic s) => s.toString())
              .toList() ??
          const <String>[],
      queriedVia: map['queriedVia'] as String?,
    );
  }
}
