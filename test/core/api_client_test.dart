import 'dart:async';

import 'package:dio/dio.dart';
import 'package:duma_desktop/core/network/api_client.dart';
import 'package:duma_desktop/core/network/api_exception.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  late FakeApi api;
  late List<String> invalidated;
  late List<String> rejectedTokens;
  late List<Duration> waits;
  String? token;

  ApiClient client() => ApiClient(
        config: testConfig,
        adapter: api,
        readToken: () async => token,
        onSessionInvalid: (code, rejected) {
          invalidated.add(code);
          rejectedTokens.add(rejected);
        },
        delay: (d) async => waits.add(d),
      );

  setUp(() {
    api = FakeApi();
    invalidated = [];
    rejectedTokens = [];
    waits = [];
    token = '5|swivt_stored';
  });

  group('M1: the token only goes to the API origin', () {
    void replyOk(String route) =>
        api.on(route, (_) => FakeReply.json(200, {'data': <String, Object>{}}));

    test('a relative API path gets the token', () async {
      replyOk('GET me');
      await client().getJson('me');
      expect(api.requests.single.uri.host, 'api.duma.test');
      expect(api.requests.single.headers['Authorization'],
          'Bearer 5|swivt_stored');
    });

    test('an absolute URL on the API origin gets the token', () async {
      const url = 'https://api.duma.test/api/v1/restaurants/1/menu/items/2/image';
      replyOk('GET $url');
      await client().getJson(url);
      expect(api.requests.single.headers['Authorization'],
          'Bearer 5|swivt_stored');
    });

    test('the explicit default port counts as the same origin', () async {
      const url = 'https://api.duma.test:443/api/v1/me';
      replyOk('GET $url');
      await client().getJson(url);
      expect(api.requests.single.headers['Authorization'],
          'Bearer 5|swivt_stored');
    });

    for (final (name, url) in [
      ('a different HTTPS host', 'https://cdn.example.test/logo.webp'),
      ('an object-storage URL', 'https://bucket.s3.amazonaws.com/menu/2.webp'),
      ('a look-alike subdomain', 'https://api.duma.test.evil.test/api/v1/me'),
      ('a different port', 'https://api.duma.test:8443/api/v1/me'),
      ('plain http on the same host', 'http://api.duma.test/api/v1/me'),
    ]) {
      test('$name gets no token', () async {
        replyOk('GET $url');
        await client().getJson(url);
        final request = api.requests.single;
        expect(request.headers.containsKey('Authorization'), isFalse);
        expect(request.extra[kSentToken], isNull);
      });
    }

    test('a 401 from a foreign host never ends the session', () async {
      const url = 'https://cdn.example.test/private.webp';
      api.on('GET $url',
          (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.')));
      await expectLater(client().getJson(url), throwsA(isA<ApiException>()));
      expect(invalidated, isEmpty);
    });

    test('a token override is also limited to the API origin', () async {
      const url = 'https://cdn.example.test/hook';
      api.on('POST $url', (_) => FakeReply(204));
      await client().postNoContent(url, bearerToken: '9|swivt_override');
      expect(api.requests.single.headers.containsKey('Authorization'), isFalse);
    });

    test('a token override replaces the stored token on the API', () async {
      api.on('POST auth/logout', (_) => FakeReply(204));
      await client().postNoContent('auth/logout', bearerToken: '9|swivt_new');
      expect(api.requests.single.headers['Authorization'], 'Bearer 9|swivt_new');
    });
  });

  test('uses the configured base URL, JSON accept header and timeouts',
      () async {
    api.on('GET me', (_) => FakeReply.json(200, {'data': userJson()}));
    await client().getJson('me');

    final request = api.requests.single;
    expect(request.uri.toString(), 'https://api.duma.test/api/v1/me');
    expect(request.headers['Accept'], 'application/json');
    expect(request.connectTimeout, testConfig.connectTimeout);
    expect(request.receiveTimeout, testConfig.receiveTimeout);
  });

  test('attaches the bearer token to authenticated requests', () async {
    api.on('GET me', (_) => FakeReply.json(200, {'data': userJson()}));
    await client().getJson('me');
    expect(api.requests.single.headers['Authorization'],
        'Bearer 5|swivt_stored');
  });

  test('never attaches a token to guest requests', () async {
    api.on('POST auth/login', (_) => FakeReply.json(200, loginJson()));
    await client().postJson('auth/login',
        data: {'identifier': 'a@b.test'}, authenticated: false);
    expect(api.requests.single.headers.containsKey('Authorization'), isFalse);
  });

  test('converts error responses into ApiException', () async {
    api.on(
        'GET me',
        (_) => FakeReply.json(
            404, envelope('not_found', 'The requested resource was not found.')));
    await expectLater(
      client().getJson('me'),
      throwsA(isA<ApiException>()
          .having((e) => e.kind, 'kind', ApiErrorKind.notFound)
          .having((e) => e.code, 'code', 'not_found')),
    );
  });

  test('reports a rejected token as an invalid session', () async {
    api.on('GET me',
        (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.')));
    await expectLater(client().getJson('me'), throwsA(isA<ApiException>()));
    expect(invalidated, ['unauthenticated']);
    expect(rejectedTokens, ['5|swivt_stored'],
        reason: 'M2: the rejected token is reported with the event');
  });

  test('the token used is recorded per request, even if it changes later',
      () async {
    final release = Completer<void>();
    api.on('GET me', (_) async {
      await release.future;
      return FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.'));
    });
    final pending = client().getJson('me');
    await pumpEventQueue();
    token = '6|swivt_newer'; // signed out and in again meanwhile
    release.complete();

    await expectLater(pending, throwsA(isA<ApiException>()));
    expect(rejectedTokens, ['5|swivt_stored']);
  });

  test('reports suspended and closed accounts as invalid sessions', () async {
    api.on(
        'GET me',
        (_) => FakeReply.json(
            403, envelope('account_suspended', 'This account has been suspended.')));
    await expectLater(client().getJson('me'), throwsA(isA<ApiException>()));
    expect(invalidated, ['account_suspended']);
  });

  test('a plain 403 does not end the session', () async {
    api.on('GET me',
        (_) => FakeReply.json(403, envelope('forbidden', 'This action is unauthorized.')));
    await expectLater(client().getJson('me'), throwsA(isA<ApiException>()));
    expect(invalidated, isEmpty);
  });

  test('a 401 on a request without a token is not a lost session', () async {
    token = null;
    api.on('GET me',
        (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.')));
    await expectLater(client().getJson('me'), throwsA(isA<ApiException>()));
    expect(invalidated, isEmpty);
  });

  test('retries a GET once after a short Retry-After', () async {
    var calls = 0;
    api.on('GET me', (_) {
      calls++;
      return calls == 1
          ? FakeReply.json(429, envelope('too_many_requests', 'Too many requests.'),
              {'Retry-After': '2'})
          : FakeReply.json(200, {'data': userJson()});
    });
    final json = await client().getJson('me');
    expect(json['data'], isNotNull);
    expect(calls, 2);
    expect(waits, [const Duration(seconds: 2)]);
  });

  test('gives up after one retry', () async {
    api.on(
        'GET me',
        (_) => FakeReply.json(429, envelope('too_many_requests', 'Too many requests.'),
            {'Retry-After': '1'}));
    await expectLater(
        client().getJson('me'),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.rateLimited)));
    expect(api.requests, hasLength(2));
  });

  test('does not wait for a long Retry-After', () async {
    api.on(
        'GET me',
        (_) => FakeReply.json(429, envelope('too_many_requests', 'Too many requests.'),
            {'Retry-After': '120'}));
    await expectLater(
        client().getJson('me'),
        throwsA(isA<ApiException>().having(
            (e) => e.retryAfter, 'retryAfter', const Duration(seconds: 120))));
    expect(api.requests, hasLength(1));
    expect(waits, isEmpty);
  });

  test('never retries a POST on 429', () async {
    api.on(
        'POST auth/login',
        (_) => FakeReply.json(429, envelope('too_many_requests', 'Too many requests.'),
            {'Retry-After': '1'}));
    await expectLater(
        client().postJson('auth/login', data: {}, authenticated: false),
        throwsA(isA<ApiException>().having(
            (e) => e.retryAfter, 'retryAfter', const Duration(seconds: 1))));
    expect(api.requests, hasLength(1));
    expect(waits, isEmpty);
  });

  test('network failures become network ApiExceptions', () async {
    api.on('GET me', offline);
    await expectLater(
        client().getJson('me'),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.network)));
  });

  test('timeouts become timeout ApiExceptions', () async {
    api.on('GET me', (_) => FakeReply.fail(DioExceptionType.receiveTimeout));
    await expectLater(
        client().getJson('me'),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.timeout)));
  });

  test('a cancelled request fails as cancelled', () async {
    api.on('GET me', (_) => FakeReply.json(200, {'data': userJson()}));
    final cancel = CancelToken()..cancel('test');
    await expectLater(
        client().getJson('me', cancelToken: cancel),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.cancelled)));
  });

  test('a success body that is not JSON is an unexpected response', () async {
    api.on('GET me', (_) => FakeReply.raw(200, '<html>maintenance</html>'));
    await expectLater(
        client().getJson('me'),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'unexpected_response')));
  });
}
