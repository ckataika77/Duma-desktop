import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:duma_desktop/core/auth/token_store.dart';
import 'package:duma_desktop/core/config/app_config.dart';
import 'package:duma_desktop/data/models/auth_token.dart';
import 'package:duma_desktop/core/storage/workspace_selection_store.dart';
import 'package:duma_desktop/providers/core_providers.dart';
import 'package:duma_desktop/providers/restaurant_providers.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/misc.dart' show Override;

/// Fixed "now" for expiry checks.
final testNow = DateTime.utc(2026, 12, 18, 9);

final testConfig = AppConfig.parse(
  environment: 'production',
  apiBaseUrl: 'https://api.duma.test/api/v1',
);

const testDeviceName = 'Duma Desktop (Windows) - TEST-PC';

/// A `UserResource` body, as the API returns it.
Map<String, dynamic> userJson({
  int id = 7,
  String name = 'Chikondi Banda',
  String? email = 'chikondi@example.test',
}) =>
    {
      'id': id,
      'name': name,
      'email': email,
      'email_verified_at': '2026-12-11T08:00:00Z',
      'phone': null,
      'phone_country': null,
      'phone_verified_at': null,
      'has_password': true,
      'has_verified_contact': true,
      'roles': ['restaurant_staff'],
      'linked_providers': <String>[],
      'created_at': '2026-12-11T08:00:00Z',
    };

/// The `POST /auth/login` 200 body.
Map<String, dynamic> loginJson({
  String token = '12|swivt_newtoken',
  String expiresAt = '2027-01-17T09:00:00Z',
}) =>
    {
      'data': {
        'user': userJson(),
        'token': {
          'access_token': token,
          'token_type': 'Bearer',
          'expires_at': expiresAt,
        },
      },
    };

/// A Laravel error envelope.
Map<String, dynamic> envelope(String code, String message,
        [Map<String, List<String>>? errors]) =>
    {'message': message, 'code': code, 'errors': ?errors};

AuthToken storedToken({
  String accessToken = '5|swivt_stored',
  DateTime? expiresAt,
}) =>
    AuthToken(
      accessToken: accessToken,
      expiresAt: expiresAt ?? DateTime.utc(2027, 1, 10),
    );

/// One mocked reply.
class FakeReply {
  FakeReply(this.status, [this.body, this.headers = const {}]) : error = null;
  FakeReply.json(this.status, Map<String, dynamic> json,
      [this.headers = const {}])
      : body = jsonEncode(json),
        error = null;
  FakeReply.raw(this.status, String text, {String contentType = 'text/html'})
      : body = text,
        headers = {'content-type': contentType},
        error = null;

  /// The request fails before any response, e.g. no network.
  FakeReply.fail(DioExceptionType type, [Object? cause])
      : status = 0,
        body = null,
        headers = const {},
        error = (type, cause);

  final int status;
  final String? body;
  final Map<String, String> headers;
  final (DioExceptionType, Object?)? error;
}

/// Returns a reply now, or later (a Future) to hold a request in flight.
typedef FakeHandler = FutureOr<FakeReply> Function(RequestOptions request);

/// [HttpClientAdapter] that answers from a route table keyed by
/// "METHOD path" (relative path, e.g. "POST auth/login") and records every
/// request. Unknown routes fail the test.
class FakeApi implements HttpClientAdapter {
  FakeApi([Map<String, FakeHandler>? routes]) : routes = {...?routes};

  final Map<String, FakeHandler> routes;

  /// Answers requests with no exact route (e.g. a stateful fake backend);
  /// returns null to fall through to the "no route" failure.
  FutureOr<FakeReply>? Function(RequestOptions request)? fallback;
  final List<RequestOptions> requests = [];

  void on(String route, FakeHandler handler) => routes[route] = handler;

  /// Requests made to [route].
  List<RequestOptions> sent(String route) => requests
      .where((r) => '${r.method} ${r.path}' == route)
      .toList(growable: false);

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final key = '${options.method} ${options.path}';
    final handler = routes[key];
    final fallbackReply = handler == null ? fallback?.call(options) : null;
    if (handler == null && fallbackReply == null) {
      throw StateError('No fake route for "$key"');
    }
    final reply = await (handler?.call(options) ?? fallbackReply!);
    final failure = reply.error;
    if (failure != null) {
      throw DioException(
          requestOptions: options, type: failure.$1, error: failure.$2);
    }
    return ResponseBody.fromString(
      reply.body ?? '',
      reply.status,
      headers: {
        'content-type': ['application/json'],
        for (final e in reply.headers.entries) e.key.toLowerCase(): [e.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Thrown by [MemoryTokenStore] to simulate the Windows plugin failing
/// (the real plugin throws `PlatformException` or `WindowsException`).
PlatformException storageFailure() =>
    PlatformException(code: 'storage', message: 'DPAPI failure (simulated)');

/// In-memory [TokenStore] for tests, with switchable failures.
///
/// [token] is what is "on disk". A failed [clear] behaves like
/// [SecureTokenStore]: the token stays on disk, and is reported as blocked
/// from restoring when [markerWorks] is true.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.token]);
  AuthToken? token;
  int writes = 0;
  int clears = 0;

  bool failWrite = false;
  bool failClear = false;
  bool markerWorks = true;

  /// When set, [clear] waits for it (to hold a sign-out in progress).
  Completer<void>? clearGate;

  @override
  Future<AuthToken?> read() async => token;

  @override
  Future<void> write(AuthToken token) async {
    writes++;
    if (failWrite) throw storageFailure();
    this.token = token;
  }

  @override
  Future<void> clear() async {
    clears++;
    await clearGate?.future;
    if (failClear) {
      throw TokenStorageException(
          restorePrevented: markerWorks, cause: storageFailure());
    }
    token = null;
  }
}

/// [SecretStore] backed by a map, with switchable failures.
class FakeSecretStore implements SecretStore {
  final Map<String, String> values = {};
  bool failRead = false;
  bool failWrite = false;
  bool failDelete = false;

  @override
  Future<String?> read(String key) async {
    if (failRead) throw storageFailure();
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrite) throw storageFailure();
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failDelete) throw storageFailure();
    values.remove(key);
  }
}

/// Provider overrides wiring the real providers to the fakes.
List<Override> testOverrides({
  required FakeApi api,
  required TokenStore store,
  WorkspaceSelectionStore? selectionStore,
}) =>
    [
      appConfigProvider.overrideWithValue(testConfig),
      httpClientAdapterProvider.overrideWithValue(api),
      tokenStoreProvider.overrideWithValue(store),
      deviceNameProvider.overrideWithValue(testDeviceName),
      clockProvider.overrideWithValue(() => testNow),
      workspaceSelectionStoreProvider.overrideWithValue(
          selectionStore ?? MemoryWorkspaceSelectionStore()),
    ];

/// A connection failure as Dio's IO adapter reports it.
FakeReply offline(RequestOptions _) => FakeReply.fail(
    DioExceptionType.connectionError,
    const SocketException('Failed host lookup'));
