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
    expect(find.text('Sign in to DumaBuy'), findsOneWidget);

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
    expect(find.text('Restaurant · Owner'), findsOneWidget);
    expect(store.values['token'], 'token-1');
    expect(store.values.values, isNot(contains('secret123')));

    await tester.tap(find.byKey(const ValueKey('sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('Sign out of DumaBuy?'), findsOneWidget);
    expect(store.values['token'], 'token-1');
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(find.text('Sign in to DumaBuy'), findsOneWidget);
    expect(store.values, isEmpty);
    expect(api.sent.last.$1, 'POST auth/logout');
    expect(api.sent.last.$3, 'token-1');
  });

  testWidgets('each password can be shown and hidden', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Column(children: [
          SwivtInput(label: 'Name'),
          SwivtInput(label: 'New password', obscure: true),
          SwivtInput(label: 'New password again', obscure: true),
        ]),
      ),
    ));
    List<bool> hidden() => [
          for (final f in tester.widgetList<EditableText>(
              find.byType(EditableText)))
            f.obscureText,
        ];
    expect(hidden(), [false, true, true]);

    await tester.enterText(field('New password'), 'secret123');
    await tester.tap(find.byTooltip('Show password').first);
    await tester.pumpAndSettle();
    expect(hidden(), [false, false, true]);
    expect(find.text('secret123'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide password'));
    await tester.pumpAndSettle();
    expect(hidden(), [false, true, true]);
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

  Future<FakeApi> signUp(WidgetTester tester, MemoryStore store,
      Map<String, Object> replies) async {
    final api = FakeApi({
      'POST auth/register': {
        'data': {
          'user': FakeApi.user,
          'token': {'access_token': 'token-9'},
        },
      },
      ...replies,
    });
    await pump(tester, Session(api: api, store: store));
    await tester.tap(find.text('New here? Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Your name'), 'Thandi Moyo');
    await tester.enterText(
        field('Email or phone number'), 'thandi@example.com');
    await tester.enterText(field('Password'), 'newsecret1');
    await tester.tap(button('Create account'));
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('a new account is verified with a code, then opens',
      (tester) async {
    final store = MemoryStore();
    final api = await signUp(tester, store, {
      'POST me/email/verification': <String, dynamic>{},
      'POST me/email/verify': {'data': FakeApi.user},
    });
    expect(api.sent.firstWhere((s) => s.$1 == 'POST auth/register').$2, {
      'name': 'Thandi Moyo',
      'email': 'thandi@example.com',
      'password': 'newsecret1',
      'password_confirmation': 'newsecret1',
      'device_name': 'DumaBuy for Windows',
    });
    expect(store.values, isEmpty);
    await tester.enterText(field('6-digit code'), '123456');
    await tester.tap(button('Confirm'));
    await tester.pumpAndSettle();
    expect(api.sent.firstWhere((s) => s.$1 == 'POST me/email/verify').$3,
        'token-9');
    expect(find.text('Enter your code'), findsNothing);
    expect(store.values['token'], 'token-9');
  });

  testWidgets('a new account opens even if no code could be sent',
      (tester) async {
    final store = MemoryStore();
    await signUp(tester, store, {
      'POST me/email/verification':
          const ApiException(503, 'We could not send the code.'),
    });
    expect(find.text('Create your account'), findsNothing);
    expect(store.values['token'], 'token-9');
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
    expect(find.text('Sign in to DumaBuy'), findsOneWidget);
    expect(find.text('Your session has ended. Sign in again.'), findsOneWidget);
    expect(store.values, isEmpty);
  });

  testWidgets('a suspended account is signed out and told why',
      (tester) async {
    final api = FakeApi({
      'GET me': const ApiException(403, 'This account has been suspended.',
          code: 'account_suspended'),
    });
    final store = MemoryStore({'token': 'token-1'});
    await pump(tester, Session(api: api, store: store));
    expect(find.text('This account has been suspended.'), findsOneWidget);
    expect(store.values, isEmpty);
  });

  test('only a read is tried again when the API is busy', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final calls = <String>[];
    server.listen((request) {
      calls.add(request.method);
      final response = request.response;
      if (calls.where((m) => m == request.method).length == 1) {
        response.statusCode = 429;
        response.headers.set('Retry-After', '0');
        response.write('{"message":"Too many requests."}');
      } else {
        response.write('{"data":[]}');
      }
      response.close();
    });
    // Widget tests answer every request with 400 unless real ones are allowed.
    await HttpOverrides.runZoned(() async {
      final api = Api(baseUrl: 'http://127.0.0.1:${server.port}');
      expect(await api.send('GET', 'x'), {'data': <Object>[]});
      await expectLater(api.send('POST', 'x'),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 429)));
    }, createHttpClient: (c) => _RealHttp().createHttpClient(c));
    expect(calls, ['GET', 'GET', 'POST']);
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

class _RealHttp extends HttpOverrides {}
