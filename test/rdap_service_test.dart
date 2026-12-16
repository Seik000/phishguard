import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phishguard/services/rdap_service.dart';

/// A stand-in for the network so the service can be tested without one.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    calls++;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

const String _bootstrap = '{"services":['
    '[["com","net"],["https://rdap.verisign.com/com/v1/",'
    '"http://rdap.verisign.com/com/v1/"]],'
    '[["org"],["https://rdap.publicinterestregistry.org/rdap/"]]]}';

const String _domain = '{"objectClassName":"domain","ldhName":"GITHUB.COM",'
    '"status":["client transfer prohibited"],'
    '"events":[{"eventAction":"registration","eventDate":"2007-10-09T18:20:50Z"},'
    '{"eventAction":"expiration","eventDate":"2030-10-09T18:20:50Z"}],'
    '"entities":[{"objectClassName":"entity","roles":["registrar"],'
    '"vcardArray":["vcard",[["version",{},"text","4.0"],'
    '["fn",{},"text","MarkMonitor Inc."]]]}]}';

ResponseBody _json(String body, [int status = 200]) => ResponseBody.fromString(
      body,
      status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );

void main() {
  group('RdapService', () {
    test('parses registration date and registrar from a real payload',
        () async {
      final _FakeAdapter adapter = _FakeAdapter((RequestOptions options) async {
        if (options.uri.toString().contains('iana.org')) {
          return _json(_bootstrap);
        }
        return _json(_domain);
      });
      final Dio dio = Dio()..httpClientAdapter = adapter;
      final RdapService service = RdapService(dio: dio);

      final RdapOutcome outcome = await service.lookup('github.com');

      expect(outcome.isSuccess, isTrue);
      expect(outcome.intel!.domain, 'github.com');
      expect(outcome.intel!.registrar, 'MarkMonitor Inc.');
      expect(outcome.intel!.registeredAt, DateTime.utc(2007, 10, 9, 18, 20, 50));
      expect(outcome.intel!.statuses, contains('client transfer prohibited'));
      expect(outcome.intel!.queriedVia, 'rdap.verisign.com');
    });

    test('reuses the bootstrap map on the second lookup', () async {
      final _FakeAdapter adapter = _FakeAdapter((RequestOptions options) async {
        if (options.uri.toString().contains('iana.org')) {
          return _json(_bootstrap);
        }
        return _json(_domain);
      });
      final Dio dio = Dio()..httpClientAdapter = adapter;
      final RdapService service = RdapService(dio: dio);

      await service.lookup('github.com');
      final int afterFirst = adapter.calls;
      await service.lookup('example.com');

      expect(afterFirst, 2, reason: 'bootstrap plus one domain');
      expect(adapter.calls, 3, reason: 'second lookup skips the bootstrap');
      expect(service.hasCachedBootstrap, isTrue);
    });

    test('a 404 becomes a notFound failure, not an exception', () async {
      final _FakeAdapter adapter = _FakeAdapter((RequestOptions options) async {
        if (options.uri.toString().contains('iana.org')) {
          return _json(_bootstrap);
        }
        return _json('{"errorCode":404}', 404);
      });
      final Dio dio = Dio()..httpClientAdapter = adapter;
      final RdapService service = RdapService(dio: dio);

      final RdapOutcome outcome = await service.lookup('never-registered.com');

      expect(outcome.isSuccess, isFalse);
      expect(outcome.error!.failure, RdapFailure.notFound);
      expect(outcome.error!.userMessage, contains('no record'));
    });

    test('a timeout becomes a timeout failure', () async {
      final _FakeAdapter adapter = _FakeAdapter((RequestOptions options) async {
        if (options.uri.toString().contains('iana.org')) {
          return _json(_bootstrap);
        }
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      });
      final Dio dio = Dio()..httpClientAdapter = adapter;
      final RdapService service = RdapService(dio: dio);

      final RdapOutcome outcome = await service.lookup('slow-registry.com');

      expect(outcome.error!.failure, RdapFailure.timeout);
    });

    test('a connection error becomes a network failure', () async {
      final _FakeAdapter adapter = _FakeAdapter((RequestOptions options) async {
        if (options.uri.toString().contains('iana.org')) {
          return _json(_bootstrap);
        }
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      });
      final Dio dio = Dio()..httpClientAdapter = adapter;
      final RdapService service = RdapService(dio: dio);

      final RdapOutcome outcome = await service.lookup('offline-test.com');

      expect(outcome.error!.failure, RdapFailure.network);
      expect(outcome.error!.userMessage, contains('No connection'));
    });

    test('an unlisted TLD is reported as unsupported', () async {
      final _FakeAdapter adapter = _FakeAdapter((RequestOptions options) async {
        return _json(_bootstrap);
      });
      final Dio dio = Dio()..httpClientAdapter = adapter;
      final RdapService service = RdapService(dio: dio);

      final RdapOutcome outcome = await service.lookup('something.zz');

      expect(outcome.error!.failure, RdapFailure.unsupportedTld);
    });

    test('a bare IP address is rejected before any request', () async {
      final _FakeAdapter adapter = _FakeAdapter((RequestOptions options) async {
        return _json(_bootstrap);
      });
      final Dio dio = Dio()..httpClientAdapter = adapter;
      final RdapService service = RdapService(dio: dio);

      final RdapOutcome outcome = await service.lookup('192.168.1.10');

      expect(outcome.isSuccess, isFalse);
      expect(adapter.calls, 0);
    });

    test('lookupAll keeps successes and failures separate', () async {
      final _FakeAdapter adapter = _FakeAdapter((RequestOptions options) async {
        if (options.uri.toString().contains('iana.org')) {
          return _json(_bootstrap);
        }
        if (options.uri.toString().contains('missing.com')) {
          return _json('{}', 404);
        }
        return _json(_domain);
      });
      final Dio dio = Dio()..httpClientAdapter = adapter;
      final RdapService service = RdapService(dio: dio);

      final Map<String, RdapOutcome> outcomes =
          await service.lookupAll(<String>['github.com', 'missing.com']);

      expect(outcomes['github.com']!.isSuccess, isTrue);
      expect(outcomes['missing.com']!.isSuccess, isFalse);
    });
  });

  group('normaliseHost', () {
    test('strips scheme, www, path and case', () {
      expect(RdapService.normaliseHost('HTTPS://WWW.Example.COM/a/b'),
          'example.com');
    });

    test('takes the host out of an e-mail domain', () {
      expect(RdapService.normaliseHost('alerts@bank.example.com'),
          'bank.example.com');
    });

    test('leaves a plain host alone', () {
      expect(RdapService.normaliseHost('github.com.'), 'github.com');
    });
  });
}
