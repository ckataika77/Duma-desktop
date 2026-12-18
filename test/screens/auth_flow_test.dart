import 'package:duma_desktop/core/network/api_exception.dart';
import 'package:duma_desktop/main.dart';
import 'package:duma_desktop/providers/core_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  late FakeApi api;
  late MemoryTokenStore store;

  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    api = FakeApi();
    store = MemoryTokenStore();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: testOverrides(api: api, store: store),
      child: const SwivtDesktopApp(),
    ));
    await tester.pumpAndSettle();
  }

  Finder identifierField() => find.descendant(
      of: find.byKey(const ValueKey('login-identifier')),
      matching: find.byType(TextFormField));
  Finder passwordField() => find.descendant(
      of: find.byKey(const ValueKey('login-password')),
      matching: find.byType(TextFormField));

  Future<void> signIn(WidgetTester tester, String identifier, String password) async {
    await tester.enterText(identifierField(), identifier);
    await tester.enterText(passwordField(), password);
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
  }

  testWidgets('signed out: the hub is not reachable, the sign-in screen is',
      (tester) async {
    await pumpApp(tester);
    expect(find.text('Sign in to Restaurant Hub'), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-Overview')), findsNothing);
    expect(find.textContaining('api.duma.test'), findsOneWidget);
  });

  testWidgets('client-side validation blocks an empty or malformed form',
      (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Please fill in this field'), findsNWidgets(2));

    await signIn(tester, 'not-an-email@', 'secret');
    expect(find.text('Enter a valid email address or mobile number'),
        findsOneWidget);
    expect(api.requests, isEmpty);
  });

  testWidgets('successful sign-in opens the hub with the real user',
      (tester) async {
    api.on('POST auth/login', (_) => FakeReply.json(200, loginJson()));
    await pumpApp(tester);

    await signIn(tester, 'chikondi@example.test', 'secret');

    expect(find.text('Today at a glance'), findsOneWidget);
    expect(find.text('Chikondi Banda'), findsOneWidget);
    expect(store.token!.accessToken, '12|swivt_newtoken');
    expect(api.sent('POST auth/login').single.data,
        containsPair('device_name', testDeviceName));
  });

  testWidgets('a phone number is accepted as the identifier', (tester) async {
    api.on('POST auth/login', (_) => FakeReply.json(200, loginJson()));
    await pumpApp(tester);
    await signIn(tester, '0991 234 567', 'secret');
    expect(api.sent('POST auth/login').single.data,
        containsPair('identifier', '0991 234 567'));
  });

  testWidgets('invalid credentials show an error and clear the password',
      (tester) async {
    api.on(
        'POST auth/login',
        (_) => FakeReply.json(422,
            envelope('invalid_credentials', 'These credentials do not match our records.')));
    await pumpApp(tester);

    await signIn(tester, 'chikondi@example.test', 'wrong');

    expect(find.textContaining('do not match an account'), findsOneWidget);
    expect(find.text('Sign in to Restaurant Hub'), findsOneWidget);
    expect(tester.widget<TextFormField>(passwordField()).controller!.text, isEmpty);
    expect(store.token, isNull);
  });

  testWidgets('server validation errors appear on the field', (tester) async {
    api.on(
        'POST auth/login',
        (_) => FakeReply.json(
            422,
            envelope('validation_failed', 'Enter a valid email address or mobile number.', {
              'identifier': ['Enter a valid email address or mobile number.']
            })));
    await pumpApp(tester);

    await signIn(tester, '+265 991 234 567', 'secret');

    expect(find.text('Enter a valid email address or mobile number.'),
        findsOneWidget);
  });

  testWidgets('a network failure is reported on the sign-in screen',
      (tester) async {
    api.on('POST auth/login', offline);
    await pumpApp(tester);
    await signIn(tester, 'chikondi@example.test', 'secret');
    expect(find.textContaining("Can't reach the Duma server"), findsOneWidget);
  });

  testWidgets('rate limiting tells the user when to retry', (tester) async {
    api.on(
        'POST auth/login',
        (_) => FakeReply.json(
            429,
            envelope('too_many_requests', 'Too many login attempts. Please try again later.'),
            {'Retry-After': '37'}));
    await pumpApp(tester);
    await signIn(tester, 'chikondi@example.test', 'secret');
    expect(find.textContaining('Try again in 37 seconds'), findsOneWidget);
  });

  testWidgets('a restored session goes straight to the hub', (tester) async {
    store.token = storedToken();
    api.on('GET me', (_) => FakeReply.json(200, {'data': userJson()}));
    await pumpApp(tester);
    expect(find.text('Chikondi Banda'), findsOneWidget);
    expect(find.text('Sign in to Restaurant Hub'), findsNothing);
  });

  testWidgets('an invalid stored token returns to sign-in with a notice',
      (tester) async {
    store.token = storedToken();
    api.on('GET me',
        (_) => FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.')));
    await pumpApp(tester);
    expect(find.text('Sign in to Restaurant Hub'), findsOneWidget);
    expect(find.textContaining('sign in again'), findsOneWidget);
  });

  testWidgets('a network failure while restoring offers retry and sign out',
      (tester) async {
    store.token = storedToken();
    var calls = 0;
    api.on('GET me', (r) {
      calls++;
      return calls == 1 ? offline(r) : FakeReply.json(200, {'data': userJson()});
    });
    await pumpApp(tester);

    expect(find.text("We couldn't check your session"), findsOneWidget);
    expect(store.token, isNotNull);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Chikondi Banda'), findsOneWidget);
  });

  group('M3: storage failures in the UI', () {
    testWidgets('a sign-in that cannot be saved shows an error and leaves '
        'the loading state', (tester) async {
      store.failWrite = true;
      api
        ..on('POST auth/login', (_) => FakeReply.json(200, loginJson()))
        ..on('POST auth/logout', (_) => FakeReply(204));
      await pumpApp(tester);

      await signIn(tester, 'chikondi@example.test', 'secret');

      expect(find.textContaining("couldn't save your sign-in"), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget, reason: 'not "Signing in…"');
      expect(find.text('Signing in…'), findsNothing);
      expect(find.byKey(const ValueKey('nav-Overview')), findsNothing);
      expect(api.sent('POST auth/logout'), hasLength(1),
          reason: 'the unsaved token was revoked');

      // The form is usable again: a second attempt can succeed.
      store.failWrite = false;
      await signIn(tester, 'chikondi@example.test', 'secret');
      expect(find.text('Today at a glance'), findsOneWidget);
    });

    testWidgets('sign out still returns to sign-in when the saved token '
        'cannot be deleted', (tester) async {
      store
        ..token = storedToken()
        ..failClear = true;
      api
        ..on('GET me', (_) => FakeReply.json(200, {'data': userJson()}))
        ..on('POST auth/logout', (_) => FakeReply(204));
      await pumpApp(tester);
      expect(find.text('Chikondi Banda'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('sign-out')));
      await tester.pumpAndSettle();

      expect(find.text('Sign in to Restaurant Hub'), findsOneWidget);
      expect(find.text('Chikondi Banda'), findsNothing);
      expect(find.textContaining('blocked and will not be used again'),
          findsOneWidget);
    });

    testWidgets('a forced sign-out with a failing delete leaves the hub',
        (tester) async {
      store
        ..token = storedToken()
        ..failClear = true;
      var meCalls = 0;
      api.on('GET me', (_) {
        meCalls++;
        return meCalls == 1
            ? FakeReply.json(200, {'data': userJson()})
            : FakeReply.json(401, envelope('unauthenticated', 'Unauthenticated.'));
      });
      await pumpApp(tester);
      expect(find.text('Chikondi Banda'), findsOneWidget);

      final container = ProviderScope.containerOf(
          tester.element(find.byType(SwivtDesktopApp)));
      await tester.runAsync(() async {
        try {
          await container.read(authRepositoryProvider).me();
        } on ApiException {
          // Expected: the token was rejected.
        }
      });
      await tester.pumpAndSettle();

      expect(find.text('Sign in to Restaurant Hub'), findsOneWidget);
      expect(find.textContaining('sign in again'), findsOneWidget);
    });
  });

  testWidgets('sign out from the sidebar revokes the token and returns to sign-in',
      (tester) async {
    store.token = storedToken();
    api
      ..on('GET me', (_) => FakeReply.json(200, {'data': userJson()}))
      ..on('POST auth/logout', (_) => FakeReply(204));
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('sign-out')));
    await tester.pumpAndSettle();

    expect(api.sent('POST auth/logout'), hasLength(1));
    expect(store.token, isNull);
    expect(find.text('Sign in to Restaurant Hub'), findsOneWidget);
  });
}
