import 'package:duma_desktop/data/api.dart';
import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/main.dart';
import 'package:duma_desktop/widgets/forms.dart';
import 'package:duma_desktop/widgets/live.dart';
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

  Future<(FakeApi, Session)> open(WidgetTester tester, String page,
      {Map<String, Object> replies = const {}, String role = 'owner'}) async {
    final api = FakeApi({
      'GET restaurants': {
        'data': [
          restaurant(1, 'Basil & Bloom', role: role),
          restaurant(2, 'Lake Grill', role: role),
        ],
      },
      ...replies,
    });
    final session = Session(api: api, store: MemoryStore({'token': 'token-1'}));
    await session.restore();
    await tester.pumpWidget(SwivtDesktopApp(session: session));
    await tester.tap(find.byKey(ValueKey('nav-$page')));
    await tester.pumpAndSettle();
    return (api, session);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
      of: find.ancestor(
          of: find.text(label), matching: find.byType(SwivtInput)),
      matching: find.byType(TextFormField));

  test('money is whole tambala', () {
    expect(parseKwacha('9,800'), 980000);
    expect(parseKwacha('0.5'), 50);
    expect(parseKwacha('19.99'), 1999);
    expect(parseKwacha('1.234'), isNull);
    expect(parseKwacha('-1'), isNull);
    expect(parseKwacha(''), isNull);
    expect(kwachaText(980000), '9800');
    expect(kwachaText(1905), '19.05');
    expect(moneyText(980050), 'MWK 9,800.50');
  });

  test('a list is read to its last page', () async {
    final api = FakeApi({
      'GET things?per_page=2': {
        'data': [
          {'id': 1}
        ],
        'meta': {'last_page': 2},
      },
      'GET things?per_page=2&page=2': {
        'data': [
          {'id': 2}
        ],
        'meta': {'last_page': 2},
      },
    });
    final session = Session(api: api, store: MemoryStore({'token': 't'}));
    await session.restore();
    expect((await session.list('things?per_page=2')).map((x) => x['id']),
        [1, 2]);
  });

  testWidgets('a branch is added, and an error keeps the form',
      (tester) async {
    final (api, _) = await open(tester, 'Branches', replies: {
      'POST restaurants/1/branches':
          const ApiException(422, 'Enter a valid mobile number.'),
    });
    await tap(tester, find.text('Add branch'));
    await tester.enterText(field('Branch name'), 'Area 47');
    await tester.enterText(field('Latitude'), '-13.9');
    await tap(tester, find.widgetWithText(FormSubmit, 'Add branch'));
    expect(find.text('Add both, or neither'), findsOneWidget);
    await tester.enterText(field('Longitude'), '33.7');
    await tap(tester, find.widgetWithText(FormSubmit, 'Add branch'));
    expect(find.text('Enter a valid mobile number.'), findsOneWidget);

    api.replies['POST restaurants/1/branches'] = <String, dynamic>{};
    await tap(tester, find.widgetWithText(FormSubmit, 'Add branch'));
    expect(find.text('Add a branch'), findsNothing);
    final (_, body, _) =
        api.sent.lastWhere((s) => s.$1 == 'POST restaurants/1/branches');
    expect(body, {
      'name': 'Area 47',
      'address': null,
      'city': null,
      'phone': null,
      'latitude': -13.9,
      'longitude': 33.7,
    });
  });

  testWidgets('opening hours copy to every day and save', (tester) async {
    final (api, _) = await open(tester, 'Branches', replies: {
      'GET restaurants/1/branches': {
        'data': [branch],
      },
      'GET restaurants/1/branches/7/opening-hours': {
        'data': {
          'days': [
            {
              'day_of_week': 1,
              'periods': [
                {'opens_at': '08:00', 'closes_at': '21:00', 'overnight': false}
              ],
            },
          ],
        },
      },
      'PUT restaurants/1/branches/7/opening-hours': <String, dynamic>{},
    });
    await tap(tester, find.text('Area 10'));
    await tap(tester, find.byKey(const ValueKey('tab-Opening hours')));
    final opens = find.widgetWithText(TextFormField, '08:00');
    await tester.enterText(opens, '8:03');
    await tap(tester, find.text('Save hours'));
    expect(find.text('Such as 08:30'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, '8:03'), '8:30');
    await tap(tester, find.text('Copy Monday to every day'));
    await tap(tester, find.text('Save hours'));
    final (_, body, _) = api.sent.last;
    expect(body!['periods'], [
      for (var d = 1; d <= 7; d++)
        {'day_of_week': d, 'opens_at': '08:30', 'closes_at': '21:00'},
    ]);
  });

  testWidgets('a cashier sees branches and stock but cannot edit the menu',
      (tester) async {
    await open(tester, 'Branches', role: 'cashier', replies: {
      'GET restaurants/1/branches': {
        'data': [branch],
      },
    });
    expect(find.text('Area 10'), findsOneWidget);
    expect(find.text('Add branch'), findsNothing);
    await tap(tester, find.byKey(const ValueKey('nav-Team')));
    expect(find.text('Only owners and managers can see the team.'),
        findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('nav-Menu')));
    expect(find.text('Add item'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching restaurant reloads the page and is remembered',
      (tester) async {
    final (api, session) = await open(tester, 'Branches');
    await tap(tester, find.byTooltip('Switch restaurant'));
    await tap(tester, find.text('Lake Grill').last);
    expect(session.restaurant!.id, 2);
    expect(api.sent.last.$1, 'GET restaurants/2/branches');
    final again = Session(api: api, store: session.store);
    await again.restore();
    expect(again.restaurant!.id, 2);
  });

  testWidgets('a session ended in the middle of a page signs out',
      (tester) async {
    await open(tester, 'Menu', replies: {
      'GET restaurants/1/menu/items?per_page=100':
          const ApiException(401, 'Unauthenticated.'),
    });
    expect(find.text('Sign in to Restaurant Hub'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an application without a business type cannot be sent',
      (tester) async {
    final application = {
      'id': 5,
      'status': 'draft',
      'business_name': 'Lake Grill',
      'business_structure': null,
      'contact_email': 'lake@example.com',
      'city': 'Mangochi',
      'address': 'Shore Road',
      'branch': {'name': null},
      'requirements': <Object>[],
      'documents': <Object>[],
    };
    final (api, _) = await open(tester, 'Restaurants', replies: {
      'POST restaurant-applications': {'data': application},
      'GET restaurant-applications/5': {'data': application},
    });
    await tap(tester, find.text('Add restaurant'));
    await tap(tester, find.widgetWithText(FormSubmit, 'Save'));
    expect(find.text('Please fill in this field'), findsNWidgets(3));
    expect(find.text('Add a phone number or an email'), findsOneWidget);
    await tester.enterText(field('Restaurant name'), 'Lake Grill');
    await tester.enterText(field('Business email'), 'lake@example.com');
    await tester.enterText(field('City'), 'Mangochi');
    await tester.enterText(field('Street address'), 'Shore Road');
    await tap(tester, find.widgetWithText(FormSubmit, 'Save'));
    expect(find.text('Send for review'), findsNothing);
    expect(find.textContaining('can’t be sent for review yet'), findsOneWidget);
    expect(
        api.sent
            .firstWhere((s) => s.$1 == 'POST restaurant-applications')
            .$2!['registration_number'],
        isNull);
  });
}
