import 'dart:io';

import 'package:duma_desktop/data/api.dart';
import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/data/session_store.dart';
import 'package:duma_desktop/main.dart';
import 'package:duma_desktop/widgets/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
  });

  Finder field(String label) => find.descendant(
      of: find.ancestor(
          of: find.text(label), matching: find.byType(SwivtInput)),
      matching: find.byType(TextFormField));
  Finder button(String label) => find.widgetWithText(FormSubmit, label);

  Future<void> pump(WidgetTester tester, Session session) async {
    await session.restore();
    await tester.pumpWidget(SwivtDesktopApp(session: session));
    await tester.pumpAndSettle();
  }

  testWidgets('signs in, remembers it, and signs out', (tester) async {
    final api = FakeApi();
    final store = MemoryStore();
    await pump(tester, Session(api: api, store: store));
    expect(find.text('Sign in to Restaurant Hub'), findsOneWidget);

    await tester.tap(button('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Please fill in this field'), findsNWidgets(2));
    expect(api.sent, isEmpty);

    await tester.enterText(
        field('Email or phone number'), ' thandi@example.com ');
    await tester.enterText(field('Password'), 'secret123');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final (_, body, token) = api.sent.first;
    expect(body!['identifier'], 'thandi@example.com');
    expect(body['phone_country'], 'MW');
    expect(token, isNull);
    expect(find.text('Today at Basil & Bloom'), findsOneWidget);
    expect(find.text('Thandi Moyo'), findsOneWidget);
    expect(find.text('Owner'), findsOneWidget);
    expect(store.values['token'], 'token-1');
    expect(store.values.values, isNot(contains('secret123')));

    await tester.tap(find.byKey(const ValueKey('sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to Restaurant Hub'), findsOneWidget);
    expect(store.values, isEmpty);
    expect(api.sent.last.$1, 'POST auth/logout');
    expect(api.sent.last.$3, 'token-1');
  });

  testWidgets('a refused sign-in says why and keeps the form', (tester) async {
    final api = FakeApi({
      'POST auth/login': const ApiException(422, 'These details do not match.'),
    });
    await pump(tester, Session(api: api, store: MemoryStore()));
    await tester.enterText(field('Email or phone number'), '0991234567');
    await tester.enterText(field('Password'), 'wrong');
    await tester.tap(button('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('These details do not match.'), findsOneWidget);
    expect(find.text('0991234567'), findsOneWidget);
  });

  testWidgets('a forgotten password is reset with a code', (tester) async {
    final api = FakeApi({
      'POST auth/password/forgot': <String, dynamic>{},
      'POST auth/password/reset': <String, dynamic>{},
    });
    await pump(tester, Session(api: api, store: MemoryStore()));
    await tester.tap(find.text('Forgot your password?'));
    await tester.pumpAndSettle();
    await tester.enterText(
        field('Email or phone number'), 'thandi@example.com');
    await tester.tap(button('Send code'));
    await tester.pumpAndSettle();
    await tester.enterText(field('6-digit code'), '123');
    await tester.enterText(field('New password'), 'lettersonly');
    await tester.tap(button('Change password'));
    await tester.pumpAndSettle();
    expect(find.text('The code has 6 digits'), findsOneWidget);
    expect(find.text('Use at least 8 characters, with a letter and a number'),
        findsOneWidget);
    await tester.enterText(field('6-digit code'), '012345');
    await tester.enterText(field('New password'), 'newsecret1');
    await tester.tap(button('Change password'));
    await tester.pumpAndSettle();
    expect(api.sent.last.$2, {
      'identifier': 'thandi@example.com',
      'phone_country': 'MW',
      'code': '012345',
      'password': 'newsecret1',
      'password_confirmation': 'newsecret1',
    });
    expect(find.text('Password changed. Sign in with your new one.'),
        findsOneWidget);
  });

  testWidgets('a session the API has ended closes dialogs and signs out',
      (tester) async {
    final api = FakeApi();
    final store = MemoryStore({'token': 'token-1'});
    final session = Session(api: api, store: store);
    await pump(tester, session);
    await tester.tap(find.byKey(const ValueKey('nav-Restaurants')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add restaurant'));
    await tester.pumpAndSettle();
    expect(find.text('Add a restaurant'), findsOneWidget);
    api.replies['GET me'] = const ApiException(401, 'Unauthenticated.');
    await session.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Add a restaurant'), findsNothing);
    expect(find.text('Sign in to Restaurant Hub'), findsOneWidget);
    expect(store.values, isEmpty);
  });

  testWidgets('offline, the saved session opens and can retry',
      (tester) async {
    final api = FakeApi({
      'GET me': const SocketException('offline'),
      'GET restaurants': const SocketException('offline'),
    });
    final store = MemoryStore({'token': 'token-1', 'name': 'Thandi Moyo'});
    await pump(tester, Session(api: api, store: store));
    expect(find.text('Thandi Moyo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-Restaurants')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Can’t reach DumaBuy'), findsOneWidget);
    api.replies.addAll(FakeApi().replies);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Can’t reach DumaBuy'), findsNothing);
    expect(find.text('Basil & Bloom'), findsNWidgets(2));
  });

  test('the saved session is encrypted on disk', () async {
    final dir = Directory.systemTemp.createTempSync('duma_session');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/a/session.dat');
    final store = WindowsSessionStore(file);
    expect(await store.read(), isEmpty);
    await store.write({'token': 'token-1', 'name': 'Zoë'});
    expect(String.fromCharCodes(file.readAsBytesSync()),
        isNot(contains('token-1')));
    expect(await WindowsSessionStore(file).read(),
        {'token': 'token-1', 'name': 'Zoë'});
    await store.clear();
    expect(await store.read(), isEmpty);
  }, skip: !Platform.isWindows);
}
