import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:duma_desktop/core/auth/token_store.dart';
import 'package:duma_desktop/core/network/api_exception.dart';
import 'package:duma_desktop/data/models/user.dart';
import 'package:duma_desktop/providers/core_providers.dart';
import 'package:duma_desktop/providers/session_provider.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  late FakeApi api;
  late MemoryTokenStore store;

  ProviderContainer container() => ProviderContainer.test(
        overrides: testOverrides(api: api, store: store),
        retry: (_, _) => null,
      );

  /// The restored session. Any restore error fails the test: an unexpected
  /// error must never pass as "signed out" (L7).
  Future<Session> settle(ProviderContainer c) => c.read(sessionProvider.future);

  /// For tests where restoring is expected to fail: returns the error, and
  /// fails the test if restoring succeeds or fails differently.
  Future<ApiException> settleWithError(ProviderContainer c) async {
    try {
      final session = await c.read(sessionProvider.future);
      fail('Expected the session restore to fail, got $session');
    } on ApiException catch (e) {
      expect(c.read(sessionProvider).hasError, isTrue);
      return e;
    }
  }

  /// Signs in through the real login flow with [token].
  Future<void> loginWith(ProviderContainer c, String token) async {
    api.on('POST auth/login',
        (_) => FakeReply.json(200, loginJson(token: token)));
    await c
        .read(sessionProvider.notifier)
        .login(identifier: 'chikondi@example.test', password: 'secret');
  }

  Future<ProviderContainer> signedInWith(String token) async {
    final c = container();
    expect(await settle(c), isA<SignedOut>());
    await loginWith(c, token);
    expect(c.read(sessionProvider).value, isA<SignedIn>());
    return c;
  }

  setUp(() {
    api = FakeApi();
    store = MemoryTokenStore();
  });

  group('login', () {
    test('posts identifier, password and device name without a token',
        () async {
      store.token = null;
      api.on('POST auth/login', (_) => FakeReply.json(200, loginJson()));
      final c = container();
      await settle(c);

      await c
          .read(sessionProvider.notifier)
          .login(identifier: ' chikondi@example.test ', password: 'secret');

      final request = api.sent('POST auth/login').single;
      expect(request.data, {
        'identifier': 'chikondi@example.test',
        'password': 'secret',
        'device_name': testDeviceName,
      });
      expect(request.headers.containsKey('Authorization'), isFalse);
    });

    test('success stores the token and signs in with the returned user',
        () async {
      api.on('POST auth/login', (_) => FakeReply.json(200, loginJson()));
      final c = container();
      await settle(c);

      await c
          .read(sessionProvider.notifier)
          .login(identifier: 'chikondi@example.test', password: 'secret');

      final session = c.read(sessionProvider).value;
      expect(session, isA<SignedIn>());
      expect((session as SignedIn).user.name, 'Chikondi Banda');
      expect(session.token.accessToken, '12|swivt_newtoken');
      expect(session.token.expiresAt, DateTime.utc(2027, 1, 17, 9));
      expect(store.token!.accessToken, '12|swivt_newtoken');
      expect(c.read(currentUserProvider)!.email, 'chikondi@example.test');
    });

    test('validation failure throws with field errors and stays signed out',
        () async {
      api.on(
          'POST auth/login',
          (_) => FakeReply.json(
              422,
              envelope('validation_failed',
                  'Enter a valid email address or mobile number.', {
                'identifier': ['Enter a valid email address or mobile number.']
              })));
      final c = container();
      await settle(c);

      await expectLater(
        c.read(sessionProvider.notifier).login(identifier: 'x', password: 'y'),
        throwsA(isA<ApiException>().having((e) => e.fieldError('identifier'),
            'identifier error', 'Enter a valid email address or mobile number.')),
      );
      expect(c.read(sessionProvider).value, isA<SignedOut>());
      expect(store.token, isNull);
    });

    test('invalid credentials throw invalid_credentials', () async {
      api.on(
          'POST auth/login',
          (_) => FakeReply.json(422,
              envelope('invalid_credentials', 'These credentials do not match our records.')));
      final c = container();
      await settle(c);

      await expectLater(
        c
            .read(sessionProvider.notifier)
            .login(identifier: 'chikondi@example.test', password: 'wrong'),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'invalid_credentials')),
      );
      expect(store.token, isNull);
      expect(c.read(sessionProvider).value, isA<SignedOut>());
    });

    test('network failure throws a network error', () async {
      api.on('POST auth/login', offline);
      final c = container();
      await settle(c);

      await expectLater(
        c
            .read(sessionProvider.notifier)
            .login(identifier: 'chikondi@example.test', password: 'secret'),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.network)),
      );
    });
  });

  group('session restoration', () {
    test('no stored token means signed out, without any request', () async {
      final session = await settle(container());
      expect(session, isA<SignedOut>());
      expect((session as SignedOut).notice, isNull);
      expect(api.requests, isEmpty);
    });

    test('a valid stored token is checked with GET /me', () async {
      store.token = storedToken();
      api.on('GET me', (_) => FakeReply.json(200, {'data': userJson()}));

      final session = await settle(container());

      expect(session, isA<SignedIn>());
      expect((session as SignedIn).user.id, 7);
      expect(api.sent('GET me').single.headers['Authorization'],
          'Bearer 5|swivt_stored');
    });

    test('an expired token is discarded without a request', () async {
      store.token = storedToken(expiresAt: testNow.subtract(const Duration(minutes: 1)));

      final session = await settle(container());

      expect(session, isA<SignedOut>());
      expect((session as SignedOut).notice, contains('expired'));
      expect(store.token, isNull);
      expect(api.requests, isEmpty);
    });

    test('a token rejected with 401 is cleared', () async {
      store.token = storedToken();
      api.on('GET me',
          (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.')));

      final session = await settle(container());

      expect(session, isA<SignedOut>());
      expect((session as SignedOut).notice, contains('sign in again'));
      expect(store.token, isNull);
    });

    test('a suspended account is cleared with a notice', () async {
      store.token = storedToken();
      api.on(
          'GET me',
          (_) => FakeReply.json(
              403, envelope('account_suspended', 'This account has been suspended.')));

      final session = await settle(container());

      expect((session as SignedOut).notice, contains('suspended'));
      expect(store.token, isNull);
    });

    test('a closed account is cleared', () async {
      store.token = storedToken();
      api.on('GET me',
          (_) => FakeReply.json(403, envelope('account_closed', 'This account is closed.')));

      final session = await settle(container());

      expect((session as SignedOut).notice, contains('closed'));
      expect(store.token, isNull);
    });

    test('a network failure keeps the token and reports an error', () async {
      store.token = storedToken();
      api.on('GET me', offline);
      final c = container();

      final error = await settleWithError(c);
      expect(error.kind, ApiErrorKind.network);
      expect(store.token, isNotNull, reason: 'a dropped connection must not sign the user out');
    });

    test('a server error keeps the token and can be retried', () async {
      store.token = storedToken();
      var calls = 0;
      api.on('GET me', (_) {
        calls++;
        return calls == 1
            ? FakeReply.json(500, envelope('server_error', 'Something went wrong.'))
            : FakeReply.json(200, {'data': userJson()});
      });
      final c = container();
      expect((await settleWithError(c)).kind, ApiErrorKind.server);

      c.invalidate(sessionProvider);
      final session = await settle(c);
      expect(session, isA<SignedIn>());
      expect(calls, 2);
    });
  });

  group('logout', () {
    Future<ProviderContainer> signedIn() async {
      store.token = storedToken();
      api.on('GET me', (_) => FakeReply.json(200, {'data': userJson()}));
      final c = container();
      expect(await settle(c), isA<SignedIn>());
      return c;
    }

    test('revokes the token on the server and clears it here', () async {
      final c = await signedIn();
      api.on('POST auth/logout', (_) => FakeReply(204));

      await c.read(sessionProvider.notifier).logout();

      final request = api.sent('POST auth/logout').single;
      expect(request.headers['Authorization'], 'Bearer 5|swivt_stored');
      expect(store.token, isNull);
      final session = c.read(sessionProvider).value;
      expect(session, isA<SignedOut>());
      expect((session as SignedOut).notice, isNull);
    });

    test('still signs out locally when the server is unreachable', () async {
      final c = await signedIn();
      api.on('POST auth/logout', offline);

      await c.read(sessionProvider.notifier).logout();

      expect(store.token, isNull);
      final session = c.read(sessionProvider).value as SignedOut;
      expect(session.notice, contains('could not be reached'));
    });

    test('a token that was already revoked just signs out', () async {
      final c = await signedIn();
      api.on('POST auth/logout',
          (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.')));

      await c.read(sessionProvider.notifier).logout();

      expect(store.token, isNull);
      expect(c.read(sessionProvider).value, isA<SignedOut>());
    });
  });

  group('automatic logout', () {
    test('any authenticated 401 after sign-in ends the session', () async {
      store.token = storedToken();
      var meCalls = 0;
      api.on('GET me', (_) {
        meCalls++;
        return meCalls == 1
            ? FakeReply.json(200, {'data': userJson()})
            : FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.'));
      });
      final c = container();
      expect(await settle(c), isA<SignedIn>());

      // Any later request (here GET /me again) whose token is rejected.
      await expectLater(
          c.read(authRepositoryProvider).me(), throwsA(isA<ApiException>()));
      await pumpEventQueue();

      expect(store.token, isNull);
      final session = c.read(sessionProvider).value;
      expect(session, isA<SignedOut>());
      expect((session as SignedOut).notice, contains('sign in again'));
    });

    test('a suspension during use ends the session', () async {
      store.token = storedToken();
      var meCalls = 0;
      api.on('GET me', (_) {
        meCalls++;
        return meCalls == 1
            ? FakeReply.json(200, {'data': userJson()})
            : FakeReply.json(403,
                envelope('account_suspended', 'This account has been suspended.'));
      });
      final c = container();
      expect(await settle(c), isA<SignedIn>());

      await expectLater(c.read(authRepositoryProvider).me(),
          throwsA(isA<ApiException>()));
      await pumpEventQueue();

      expect((c.read(sessionProvider).value as SignedOut).notice,
          contains('suspended'));
    });
  });

  group('L7: the test helpers do not hide failures', () {
    test('settle surfaces an unexpected restore error', () async {
      store.token = storedToken();
      api.on('GET me', offline);
      await expectLater(settle(container()), throwsA(isA<ApiException>()));
    });

    test('settleWithError fails when restore unexpectedly succeeds', () async {
      store.token = storedToken();
      api.on('GET me', (_) => FakeReply.json(200, {'data': userJson()}));
      await expectLater(
          settleWithError(container()), throwsA(isA<TestFailure>()));
    });
  });

  group('M2: stale 401s cannot end a newer session', () {
    test('a late 401 for token A leaves the token B session signed in',
        () async {
      // 1. Authenticate using token A.
      final c = await signedInWith('21|swivt_token_a');

      // 2. Start an authenticated request (held in flight).
      final release = Completer<void>();
      api.on('GET me', (_) async {
        await release.future;
        return FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.'));
      });
      final pending = c.read(authRepositoryProvider).me();
      await pumpEventQueue();
      expect(api.sent('GET me').single.headers['Authorization'],
          'Bearer 21|swivt_token_a');

      // 3. Sign out.
      api.on('POST auth/logout', (_) => FakeReply(204));
      await c.read(sessionProvider.notifier).logout();
      expect(store.token, isNull);

      // 4. Authenticate using token B.
      await loginWith(c, '22|swivt_token_b');
      final clearsBefore = store.clears;

      // 5. The original token A request now returns 401.
      release.complete();
      await expectLater(pending, throwsA(isA<ApiException>()));
      await pumpEventQueue();

      // 6. Token B is still stored and the user is still signed in.
      expect(store.token!.accessToken, '22|swivt_token_b');
      expect(store.clears, clearsBefore, reason: 'nothing was cleared');
      final session = c.read(sessionProvider).value;
      expect(session, isA<SignedIn>());
      expect((session as SignedIn).token.accessToken, '22|swivt_token_b');
    });

    test('a 401 for the current token still signs out', () async {
      final c = await signedInWith('23|swivt_current');
      api.on('GET me',
          (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.')));

      await expectLater(
          c.read(authRepositoryProvider).me(), throwsA(isA<ApiException>()));
      await pumpEventQueue();

      expect(c.read(sessionProvider).value, isA<SignedOut>());
      expect(store.token, isNull);
    });

    test('an invalidation naming another token is ignored', () async {
      final c = await signedInWith('24|swivt_current');
      c
          .read(sessionProvider.notifier)
          .sessionInvalidated('unauthenticated', '1|swivt_old');
      await pumpEventQueue();
      expect(c.read(sessionProvider).value, isA<SignedIn>());
      expect(store.token, isNotNull);
    });
  });

  group('M3: storage failures', () {
    test('login: a failed save throws SignInNotSavedException, revokes the '
        'new token and stays signed out', () async {
      final c = container();
      expect(await settle(c), isA<SignedOut>());
      store.failWrite = true;
      api
        ..on('POST auth/login',
            (_) => FakeReply.json(200, loginJson(token: '30|swivt_unsaved')))
        ..on('POST auth/logout', (_) => FakeReply(204));

      await expectLater(
        c
            .read(sessionProvider.notifier)
            .login(identifier: 'chikondi@example.test', password: 'secret'),
        throwsA(isA<SignInNotSavedException>()
            .having((e) => e.cause, 'cause', isA<PlatformException>())),
      );

      final revoke = api.sent('POST auth/logout').single;
      expect(revoke.headers['Authorization'], 'Bearer 30|swivt_unsaved');
      expect(c.read(sessionProvider).value, isA<SignedOut>());
      expect(store.token, isNull);
    });

    test('login: clean-up failures do not hide the original error', () async {
      final c = container();
      expect(await settle(c), isA<SignedOut>());
      store
        ..failWrite = true
        ..failClear = true;
      api
        ..on('POST auth/login', (_) => FakeReply.json(200, loginJson()))
        ..on('POST auth/logout', offline);

      await expectLater(
        c
            .read(sessionProvider.notifier)
            .login(identifier: 'chikondi@example.test', password: 'secret'),
        throwsA(isA<SignInNotSavedException>()),
      );
      expect(c.read(sessionProvider).value, isA<SignedOut>());
    });

    test('logout: a failed delete still signs out, with a notice', () async {
      final c = await signedInWith('31|swivt_a');
      store.failClear = true;
      api.on('POST auth/logout', (_) => FakeReply(204));

      await c.read(sessionProvider.notifier).logout();

      final session = c.read(sessionProvider).value;
      expect(session, isA<SignedOut>());
      expect((session as SignedOut).notice, contains('blocked'));
      expect(c.read(currentUserProvider), isNull);
    });

    test('logout: says so when the leftover copy could not be blocked',
        () async {
      final c = await signedInWith('32|swivt_a');
      store
        ..failClear = true
        ..markerWorks = false;
      api.on('POST auth/logout', (_) => FakeReply(204));

      await c.read(sessionProvider.notifier).logout();

      expect((c.read(sessionProvider).value as SignedOut).notice,
          contains("couldn't delete the saved sign-in"));
    });

    test('logout: never throws, even when storage throws a raw error',
        () async {
      store = _RawErrorClearStore();
      final c = await signedInWith('33|swivt_a');
      api.on('POST auth/logout', (_) => FakeReply(204));

      await c.read(sessionProvider.notifier).logout();

      final session = c.read(sessionProvider).value as SignedOut;
      expect(session.notice, contains("couldn't delete the saved sign-in"));
    });

    test('forced sign-out: a failed delete still reaches signed out, with no '
        'unhandled error', () async {
      final c = await signedInWith('35|swivt_a');
      store.failClear = true;
      api.on('GET me',
          (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.')));

      await expectLater(
          c.read(authRepositoryProvider).me(), throwsA(isA<ApiException>()));
      await pumpEventQueue();

      final session = c.read(sessionProvider).value as SignedOut;
      expect(session.notice, contains('sign in again'));
      expect(session.notice, contains('blocked'));
    });

    test('restore: a failed delete of an expired token still signs out',
        () async {
      store
        ..token = storedToken(expiresAt: testNow.subtract(const Duration(days: 1)))
        ..failClear = true;
      final session = await settle(container()) as SignedOut;
      expect(session.notice, contains('expired'));
      expect(session.notice, contains('blocked'));
    });

    test('restore: a failed delete of a rejected token still signs out',
        () async {
      store
        ..token = storedToken()
        ..failClear = true;
      api.on('GET me',
          (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.')));
      expect(await settle(container()), isA<SignedOut>());
    });
  });

  group('concurrent sign-outs', () {
    test('forced sign-outs and logout at the same time run one clear and end '
        'in one state', () async {
      final c = await signedInWith('40|swivt_a');
      final gate = store.clearGate = Completer<void>();
      api.on('POST auth/logout', (_) => FakeReply(204));
      final notifier = c.read(sessionProvider.notifier);

      notifier.sessionInvalidated('account_suspended', '40|swivt_a');
      notifier.sessionInvalidated('unauthenticated', '40|swivt_a');
      final logout = notifier.logout();
      await pumpEventQueue();

      // The UI is already signed out while the delete is still running.
      expect(c.read(sessionProvider).value, isA<SignedOut>());
      expect(store.clears, 1);

      gate.complete();
      await logout;
      await pumpEventQueue();

      expect(store.clears, 1);
      expect(store.token, isNull);
      expect((c.read(sessionProvider).value as SignedOut).notice,
          contains('suspended'), reason: 'the first sign-out notice is kept');
    });

    test('a sign-in waits for a sign-out still deleting the old token',
        () async {
      final c = await signedInWith('41|swivt_a');
      final gate = store.clearGate = Completer<void>();
      final forget = c.read(sessionProvider.notifier).forgetLocally();
      await pumpEventQueue();

      final login = loginWith(c, '42|swivt_b');
      await pumpEventQueue();
      gate.complete();
      await Future.wait([forget, login]);

      expect(store.token!.accessToken, '42|swivt_b',
          reason: 'the old sign-out must not delete the new token');
      expect(c.read(sessionProvider).value, isA<SignedIn>());
    });
  });

  group('Defect 1: an in-flight logout cannot end a newer session', () {
    for (final (outcome, FakeHandler reply) in <(String, FakeHandler)>[
      ('succeeds', (_) => FakeReply(204)),
      ('fails (network)', offline),
      ('is rejected with 401',
          (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.'))),
    ]) {
      test("token A's delayed logout that $outcome leaves token B signed in",
          () async {
        // 1. The user is signed in with token A.
        final c = await signedInWith('50|swivt_token_a');
        final notifier = c.read(sessionProvider.notifier);

        // 2. The user starts a manual logout.
        // 3. The server request stays in flight.
        final release = Completer<void>();
        api.on('POST auth/logout', (request) async {
          await release.future;
          return reply(request);
        });
        final logout = notifier.logout();
        await pumpEventQueue();
        expect(api.sent('POST auth/logout').single.headers['Authorization'],
            'Bearer 50|swivt_token_a');
        expect(c.read(sessionProvider).value, isA<SignedIn>());

        // 4. Another request invalidates token A.
        api.on('GET me',
            (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.')));
        await expectLater(
            c.read(authRepositoryProvider).me(), throwsA(isA<ApiException>()));
        await pumpEventQueue();
        expect(c.read(sessionProvider).value, isA<SignedOut>());
        expect(store.token, isNull, reason: 'token A is gone locally');

        // 5. The user signs in again with token B.
        await loginWith(c, '51|swivt_token_b');
        final clearsAfterB = store.clears;

        // 6. The original logout request completes.
        release.complete();
        await logout;
        await pumpEventQueue();

        // 7. Token A's late logout changed nothing for token B.
        expect(store.token!.accessToken, '51|swivt_token_b');
        expect(store.clears, clearsAfterB,
            reason: 'nothing was deleted after B signed in');
        final session = c.read(sessionProvider).value;
        expect(session, isA<SignedIn>());
        expect((session as SignedIn).token.accessToken, '51|swivt_token_b');
        expect(api.sent('POST auth/logout'), hasLength(1),
            reason: 'token B was never revoked');
      });
    }

    test('an in-flight logout whose session was force-ended keeps the '
        'forced notice and leaves token A cleared', () async {
      final c = await signedInWith('52|swivt_token_a');
      final release = Completer<void>();
      api.on('POST auth/logout', (_) async {
        await release.future;
        return FakeReply(204);
      });
      final logout = c.read(sessionProvider.notifier).logout();
      await pumpEventQueue();

      api.on('GET me',
          (_) => FakeReply.json(403, envelope('account_suspended', 'Suspended.')));
      await expectLater(
          c.read(authRepositoryProvider).me(), throwsA(isA<ApiException>()));
      release.complete();
      await logout;
      await pumpEventQueue();

      expect(store.token, isNull);
      expect(store.clears, 1);
      expect((c.read(sessionProvider).value as SignedOut).notice,
          contains('suspended'));
    });

    test('a logout that completes on the same session still signs out',
        () async {
      final c = await signedInWith('53|swivt_token_a');
      final release = Completer<void>();
      api.on('POST auth/logout', (_) async {
        await release.future;
        return FakeReply(204);
      });
      final logout = c.read(sessionProvider.notifier).logout();
      await pumpEventQueue();
      release.complete();
      await logout;

      expect(c.read(sessionProvider).value, isA<SignedOut>());
      expect(store.token, isNull, reason: 'the old token is not left active');
    });
  });

  group('Defect 2: restart after a failed logout and a damaged marker', () {
    late Directory dir;
    late FakeSecretStore secrets;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('duma_session_restart');
      secrets = FakeSecretStore();
    });
    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    File markerFile() =>
        File('${dir.path}/${FileRevokedTokenMarker.fileName}');

    /// One app launch, with the real token store on shared "disk".
    ProviderContainer launch() => ProviderContainer.test(
          overrides: testOverrides(
            api: api,
            store: SecureTokenStore(
              secrets: secrets,
              marker: FileRevokedTokenMarker(directory: () async => dir),
            ),
          ),
          retry: (_, _) => null,
        );

    /// First launch: sign in with token A, then sign out while the server
    /// is unreachable and the saved token cannot be deleted.
    Future<void> failedLogout() async {
      final first = launch();
      expect(await first.read(sessionProvider.future), isA<SignedOut>());
      api.on('POST auth/login',
          (_) => FakeReply.json(200, loginJson(token: '60|swivt_old')));
      await first
          .read(sessionProvider.notifier)
          .login(identifier: 'chikondi@example.test', password: 'secret');

      api.on('POST auth/logout', offline);
      secrets.failDelete = true;
      await first.read(sessionProvider.notifier).logout();
      expect((first.read(sessionProvider).value as SignedOut).notice,
          contains('blocked'));
      expect(secrets.values, contains(SecureTokenStore.key),
          reason: 'token A is still on disk');
      first.dispose();

      // Before the next launch: the server works again (token A is still
      // valid there), the delete works again.
      api.requests.clear();
      api
        ..on('GET me', (_) => FakeReply.json(200, {'data': userJson()}))
        ..on('POST auth/logout', (_) => FakeReply(204));
      secrets.failDelete = false;
    }

    test('5/6. a damaged marker: not restored, GET /me never sees token A, '
        'token A revoked and deleted', () async {
      await failedLogout();
      await markerFile().writeAsString('{corrupt');

      final second = launch();
      final session = await second.read(sessionProvider.future);
      await pumpEventQueue();

      expect(session, isA<SignedOut>());
      expect((session as SignedOut).notice,
          SessionController.restoreBlockedNotice);
      expect(api.sent('GET me'), isEmpty,
          reason: 'the old token must not be sent to GET /me');
      expect(api.sent('POST auth/logout').single.headers['Authorization'],
          'Bearer 60|swivt_old',
          reason: 'the token that was not used is revoked');
      expect(secrets.values, isNot(contains(SecureTokenStore.key)));
      expect(second.read(currentUserProvider), isNull);

      // Recovery: a fresh sign-in, then the next launch restores it.
      api.on('POST auth/login',
          (_) => FakeReply.json(200, loginJson(token: '61|swivt_fresh')));
      await second
          .read(sessionProvider.notifier)
          .login(identifier: 'chikondi@example.test', password: 'secret');
      second.dispose();
      final third = launch();
      final restored = await third.read(sessionProvider.future);
      expect((restored as SignedIn).token.accessToken, '61|swivt_fresh');
    });

    test('5/6. a damaged marker while the token still cannot be deleted: '
        'blocked at every launch', () async {
      await failedLogout();
      await markerFile().writeAsString('{corrupt');
      secrets.failDelete = true;

      for (var i = 0; i < 2; i++) {
        final next = launch();
        expect(await next.read(sessionProvider.future), isA<SignedOut>());
        next.dispose();
      }
      expect(api.sent('GET me'), isEmpty);
    });

    test('an intact marker: not restored, no request with token A',
        () async {
      await failedLogout();
      final second = launch();
      expect(await second.read(sessionProvider.future), isA<SignedOut>());
      expect(api.sent('GET me'), isEmpty);
      expect(secrets.values, isNot(contains(SecureTokenStore.key)));
    });
  });

  test('User parses the documented UserResource fields', () {
    final user = User.fromJson(userJson(name: 'chikondi  wa banda'));
    expect(user.initials, 'CB');
    expect(user.roles, ['restaurant_staff']);
    expect(user.hasVerifiedContact, isTrue);
    expect(user.emailVerifiedAt, DateTime.utc(2026, 12, 11, 8));
    expect(User.fromJson(userJson(email: null)).primaryContact, isNull);
  });

  test('the login request can be cancelled', () async {
    api.on('POST auth/login', (_) => FakeReply.json(200, loginJson()));
    final c = container();
    await settle(c);
    final cancel = CancelToken()..cancel('screen closed');

    await expectLater(
      c.read(sessionProvider.notifier).login(
          identifier: 'chikondi@example.test',
          password: 'secret',
          cancelToken: cancel),
      throwsA(isA<ApiException>()
          .having((e) => e.kind, 'kind', ApiErrorKind.cancelled)),
    );
    expect(store.token, isNull);
  });
}

/// A store whose delete fails with the plugin's raw exception rather than a
/// [TokenStorageException].
class _RawErrorClearStore extends MemoryTokenStore {
  @override
  Future<void> clear() async {
    clears++;
    throw storageFailure();
  }
}
