import 'dart:async';

import 'package:dio/dio.dart';

import '../models/domain_intel.dart';

/// Why an RDAP lookup did not produce an answer.
enum RdapFailure { unsupportedTld, notFound, timeout, network, badResponse }

class RdapException implements Exception {
  const RdapException(this.failure, this.message, {this.domain});

  final RdapFailure failure;
  final String message;
  final String? domain;

  String get userMessage {
    switch (failure) {
      case RdapFailure.unsupportedTld:
        return 'No public registration service is published for this domain '
            'ending. That is itself a weak signal.';
      case RdapFailure.notFound:
        return 'The registry has no record of this domain. It may never have '
            'been registered.';
      case RdapFailure.timeout:
        return 'The registry did not answer in time. Retry, or check again '
            'when the connection is better.';
      case RdapFailure.network:
        return 'No connection to the registry. The rest of the case still '
            'works from the cached copy.';
      case RdapFailure.badResponse:
        return 'The registry answered with something this app cannot read.';
    }
  }

  @override
  String toString() => 'RdapException(${failure.name}): $message';
}

/// Outcome of one domain lookup, so a single failure does not sink the batch.
class RdapOutcome {
  const RdapOutcome.success(DomainIntel this.intel) : error = null;
  const RdapOutcome.failure(RdapException this.error) : intel = null;

  final DomainIntel? intel;
  final RdapException? error;

  bool get isSuccess => intel != null;
}

/// Talks to the public RDAP service: IANA bootstrap, then the registry that
/// owns the domain's TLD.
class RdapService {
  RdapService({Dio? dio, this.bootstrapUrl = defaultBootstrapUrl})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 12),
                headers: <String, dynamic>{'Accept': 'application/rdap+json'},
              ),
            );

  static const String defaultBootstrapUrl =
      'https://data.iana.org/rdap/dns.json';

  final Dio _dio;
  final String bootstrapUrl;

  Map<String, String>? _tldToBase;
  bool _bootstrapFromCache = false;

  bool get hasCachedBootstrap => _tldToBase != null;
  bool get lastBootstrapWasCached => _bootstrapFromCache;

  Future<RdapOutcome> lookup(String domain, {bool refreshBootstrap = false}) async {
    final String host = normaliseHost(domain);
    if (host.isEmpty || _isIpLiteral(host)) {
      return RdapOutcome.failure(
        RdapException(
          RdapFailure.unsupportedTld,
          'Not a domain name: $domain',
          domain: domain,
        ),
      );
    }
    try {
      final Map<String, String>? bases =
          await _bootstrap(refresh: refreshBootstrap);
      final String? base = bases?[_tldOf(host)];
      if (base == null) {
        return RdapOutcome.failure(
          RdapException(
            RdapFailure.unsupportedTld,
            'No RDAP service for .${_tldOf(host)}',
            domain: host,
          ),
        );
      }
      final String url =
          base.endsWith('/') ? '$base domain'.replaceAll(' ', '') + '/$host'
              : '$base/domain/$host';
      final Response<Map<String, dynamic>> response =
          await _dio.get<Map<String, dynamic>>(
        url,
        options: Options(
          responseType: ResponseType.json,
          headers: <String, dynamic>{'Accept': 'application/rdap+json'},
        ),
      );
      final Map<String, dynamic>? data = response.data;
      if (data == null || data.isEmpty) {
        return RdapOutcome.failure(
          RdapException(
            RdapFailure.badResponse,
            'Empty RDAP payload for $host',
            domain: host,
          ),
        );
      }
      return RdapOutcome.success(
        DomainIntel.fromRdap(host, data, queriedVia: Uri.parse(url).host),
      );
    } on DioException catch (error) {
      return RdapOutcome.failure(_mapDioError(error, host));
    } on FormatException catch (error) {
      return RdapOutcome.failure(
        RdapException(RdapFailure.badResponse, error.message, domain: host),
      );
    }
  }

  /// Looks up many hosts at once, keeping successes and failures separate.
  Future<Map<String, RdapOutcome>> lookupAll(Iterable<String> hosts) async {
    final List<String> unique = hosts
        .map(normaliseHost)
        .where((String h) => h.isNotEmpty && !_isIpLiteral(h))
        .toSet()
        .toList(growable: false);
    final List<RdapOutcome> outcomes =
        await Future.wait(unique.map((String h) => lookup(h)));
    return <String, RdapOutcome>{
      for (int i = 0; i < unique.length; i++) unique[i]: outcomes[i],
    };
  }

  Future<Map<String, String>?> _bootstrap({bool refresh = false}) async {
    if (!refresh && _tldToBase != null) {
      _bootstrapFromCache = true;
      return _tldToBase;
    }
    try {
      final Response<Map<String, dynamic>> response =
          await _dio.get<Map<String, dynamic>>(bootstrapUrl);
      final Object? services = response.data?['services'];
      if (services is! List) {
        _bootstrapFromCache = false;
        return null;
      }
      final Map<String, String> map = <String, String>{};
      for (final Object? entry in services) {
        if (entry is! List || entry.length < 2) continue;
        final Object? tlds = entry[0];
        final Object? urls = entry[1];
        if (tlds is! List || urls is! List) continue;
        final String? base = urls
            .whereType<String>()
            .firstWhere((String u) => u.startsWith('https://'),
                orElse: () => '');
        if (base == null || base.isEmpty) continue;
        for (final Object? tld in tlds) {
          map[tld.toString().toLowerCase()] = base;
        }
      }
      _tldToBase = map;
      _bootstrapFromCache = false;
      return map;
    } on DioException {
      _bootstrapFromCache = _tldToBase != null;
      return _tldToBase;
    }
  }

  RdapException _mapDioError(DioException error, String host) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return RdapException(RdapFailure.timeout, 'Timed out on $host',
            domain: host);
      case DioExceptionType.connectionError:
        return RdapException(RdapFailure.network, 'Cannot reach the registry',
            domain: host);
      case DioExceptionType.badResponse:
        final int? status = error.response?.statusCode;
        if (status == 404) {
          return RdapException(
              RdapFailure.notFound, 'No record for $host', domain: host);
        }
        if (status == 429) {
          return RdapException(
              RdapFailure.badResponse, 'Registry rate limit hit', domain: host);
        }
        return RdapException(
          RdapFailure.badResponse,
          'Registry returned $status for $host',
          domain: host,
        );
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return RdapException(
            RdapFailure.network, error.message ?? 'Unknown error', domain: host);
    }
  }

  /// Lower-cases, strips scheme/path/www and a trailing dot.
  static String normaliseHost(String input) {
    String value = input.trim().toLowerCase();
    if (value.contains('://')) {
      final Uri? uri = Uri.tryParse(value);
      value = uri?.host ?? value;
    }
    final int slash = value.indexOf('/');
    if (slash >= 0) value = value.substring(0, slash);
    final int at = value.lastIndexOf('@');
    if (at >= 0) value = value.substring(at + 1);
    if (value.startsWith('www.')) value = value.substring(4);
    if (value.endsWith('.')) value = value.substring(0, value.length - 1);
    return value;
  }

  static String _tldOf(String host) {
    final List<String> parts = host.split('.');
    return parts.isEmpty ? '' : parts.last;
  }

  static bool _isIpLiteral(String host) =>
      RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host);
}
