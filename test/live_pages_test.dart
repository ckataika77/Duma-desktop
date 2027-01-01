import 'dart:typed_data';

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
    await tap(tester, find.text('Area 10').last);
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

    // Now every day has hours, so taking some away asks first.
    await tap(tester, find.byTooltip('Remove').first);
    expect(find.text('Remove 8:30 to 21:00 from Monday?'), findsOneWidget);
    await tap(tester, find.text('Keep hours'));
    expect(find.byTooltip('Remove'), findsNWidgets(7));
    await tap(tester, find.byTooltip('Remove').first);
    await tap(tester, find.text('Remove hours'));
    expect(find.byTooltip('Remove'), findsNWidgets(6));
    await tap(tester, find.text('Copy Monday to every day'));
    await tap(tester, find.text('Keep the hours'));
    expect(find.byTooltip('Remove'), findsNWidgets(6));

    // A row nobody filled in goes without a question.
    await tap(tester, find.text('Add hours').at(1));
    expect(find.byTooltip('Remove'), findsNWidgets(7));
    await tap(tester, find.byTooltip('Remove').at(1));
    expect(find.byTooltip('Remove'), findsNWidgets(6));
  });

  testWidgets('what happens at once asks first, and keeping sends nothing',
      (tester) async {
    final (api, _) = await open(tester, 'Branches', replies: {
      'GET restaurants/1/branches': {
        'data': [branch],
      },
      'GET restaurants/1/branches/7/special-hours': {
        'data': {
          'dates': [
            {'date': '2027-01-01', 'closed': true, 'reason': 'New Year'},
          ],
        },
      },
      'GET restaurants/1/invitations': {
        'data': [
          {
            'id': 3,
            'status': 'pending',
            'target': 'grace@example.com',
            'role': 'cashier',
            'expires_at': '2027-01-05T10:00:00Z',
          },
        ],
      },
      'DELETE restaurants/1/branches/7/special-hours/2027-01-01':
          <String, dynamic>{},
      'DELETE restaurants/1/invitations/3': <String, dynamic>{},
    });
    Iterable<String> deleted() =>
        api.sent.map((s) => s.$1).where((s) => s.startsWith('DELETE'));

    await tap(tester, find.text('Area 10').last);
    await tap(tester, find.byKey(const ValueKey('tab-Special days')));
    await tap(tester, find.byTooltip('Go back to the weekly hours'));
    await tap(tester, find.text('Keep it'));
    expect(deleted(), isEmpty);
    await tap(tester, find.byTooltip('Go back to the weekly hours'));
    await tap(tester, find.text('Remove special day'));
    expect(deleted(), hasLength(1));

    await tap(tester, find.byKey(const ValueKey('nav-Team')));
    await tap(tester, find.byTooltip('Cancel this invitation'));
    await tap(tester, find.text('Keep invitation'));
    expect(deleted(), hasLength(1));
    await tap(tester, find.byTooltip('Cancel this invitation'));
    await tap(tester, find.text('Cancel invitation'));
    expect(deleted(), hasLength(2));
  });

  testWidgets('a cashier sees branches and stock but cannot edit the menu',
      (tester) async {
    await open(tester, 'Branches', role: 'cashier', replies: {
      'GET restaurants/1/branches': {
        'data': [branch],
      },
    });
    expect(find.text('Area 10'), findsWidgets);
    expect(find.text('Add branch'), findsNothing);
    for (final hidden in [
      'Team', 'Payouts', 'Analytics', 'Coupons', 'Reviews', //
    ]) {
      expect(find.byKey(ValueKey('nav-$hidden')), findsNothing);
    }
    expect(find.text('Business'), findsNothing);
    expect(find.byKey(const ValueKey('nav-Orders')), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('nav-Menu')));
    expect(find.text('Add item'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('a new menu item', () {
    const menu = 'restaurants/1/menu';
    final before = pickFile;
    tearDown(() => pickFile = before);

    Future<FakeApi> add(WidgetTester tester, UploadFile? photo,
        {Object? answer}) async {
      final (api, _) = await open(tester, 'Menu', replies: {
        'GET $menu/categories': {
          'data': [
            {'id': 3, 'name': 'Mains'}
          ],
        },
        'POST $menu/items': {
          'data': {'id': 9, 'version': 1},
        },
        'POST $menu/items/9/image':
            answer ?? {'data': {'id': 9, 'version': 2}},
        'GET $menu/items/9': const ApiException(404, 'Not here'),
      });
      pickFile = (_) async => photo;
      await tap(tester, find.text('Add item'));
      await tester.enterText(field('Name'), 'Chambo');
      await tester.enterText(field('Price (MWK)'), '9800');
      if (photo != null) await tap(tester, find.text('Choose'));
      return api;
    }

    Iterable<String> posts(FakeApi api) =>
        api.sent.map((s) => s.$1).where((s) => s.startsWith('POST $menu'));
    final submit = find.widgetWithText(FormSubmit, 'Add item');
    final photo = UploadFile('chambo.jpg', Uint8List(10));

    testWidgets('is sent, and then its photo', (tester) async {
      final api = await add(tester, photo);
      expect(find.text('chambo.jpg'), findsOneWidget);
      await tap(tester, submit);
      expect(posts(api), ['POST $menu/items', 'POST $menu/items/9/image']);
      expect(
          api.sent.firstWhere((s) => s.$1.endsWith('/9/image')).$2,
          {'version': '1', 'image': 'chambo.jpg'});
      expect(submit, findsNothing);
    });

    testWidgets('needs no photo', (tester) async {
      final api = await add(tester, null);
      await tap(tester, submit);
      expect(posts(api), ['POST $menu/items']);
      expect(submit, findsNothing);
    });

    testWidgets('stays when its photo is refused', (tester) async {
      final api = await add(tester, photo,
          answer: const ApiException(422, 'The photo is too small.'));
      await tester.tap(submit);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
          find.text(
              'The item was added, but not its photo. The photo is too small.'),
          findsOneWidget);
      expect(submit, findsNothing);
      expect(posts(api).where((s) => s.endsWith('items')), hasLength(1));
      await tester.pumpAndSettle();
    });

    testWidgets('can’t have a photo over 5 MB', (tester) async {
      await add(
          tester, UploadFile('big.jpg', Uint8List(5 * 1024 * 1024 + 1)));
      expect(find.text('That photo is over 5 MB. Pick a smaller one'),
          findsOneWidget);
      expect(find.text('big.jpg'), findsNothing);
    });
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

  test('abilities from the API win over the role', () {
    final mine = MyRestaurant.fromApi({
      ...restaurant(1, 'Basil & Bloom'),
      'my_membership': {
        'role': 'cashier',
        'branch_ids': <int>[],
        'abilities': ['view', 'manage_staff'],
      },
    });
    expect(mine.can(Can.manageStaff), isTrue);
    expect(mine.can(Can.orders), isFalse);
  });

  test('a restaurant opens at its Blantyre branch until one is chosen',
      () async {
    Future<Session> at(List<Json> branches) async {
      final session = Session(
          api: FakeApi({
            'GET restaurants/1/branches': {'data': branches},
          }),
          store: MemoryStore({'token': 'token-1'}));
      await session.restore();
      await session.refresh();
      await session.loadBranches();
      return session;
    }

    final blantyre = {...branch, 'id': 8, 'city': 'Blantyre'};
    final session = await at([branch, blantyre]);
    expect(session.branch!['id'], 8);
    await session.chooseBranch(7);
    expect(session.branch!['id'], 7);
    // One that is off, or none at all, leaves the first that is open.
    expect((await at([branch, {...blantyre, 'is_active': false}])).branch!['id'],
        7);
    expect((await at([branch])).branch!['id'], 7);
  });

  testWidgets('the branch picked in the sidebar is used and remembered',
      (tester) async {
    final second = {...branch, 'id': 8, 'name': 'Old Town'};
    final (api, session) = await open(tester, 'Menu', replies: {
      'GET restaurants/1/branches': {
        'data': [branch, second],
      },
    });
    expect(session.branch!['id'], 7);
    await tap(tester, find.byKey(const ValueKey('tab-Branch stock')));
    await tap(tester, find.byTooltip('Switch branch'));
    await tap(tester, find.text('Old Town').last);
    expect(session.branch!['id'], 8);
    expect(
        api.sent.map((s) => s.$1),
        contains(
            'GET restaurants/1/branches/8/menu/items?status=published&per_page=100'));
    final again = Session(api: api, store: session.store);
    await again.restore();
    expect(again.branch!['id'], 8);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the overview counts what the API has', (tester) async {
    final api = FakeApi({
      'GET restaurants/1/menu/items?per_page=100': {
        'data': [
          {'id': 1, 'status': 'published'},
          {'id': 2, 'status': 'draft'},
        ],
      },
      'GET restaurants/1/invitations': {
        'data': [
          {'id': 1, 'status': 'pending'},
        ],
      },
    });
    final session = Session(api: api, store: MemoryStore({'token': 't'}));
    await session.restore();
    await tester.pumpWidget(SwivtDesktopApp(session: session));
    await tester.pumpAndSettle();
    expect(find.text('of 2 items'), findsOneWidget);
    expect(find.text('people, 1 invited'), findsOneWidget);
  });

  testWidgets('menu items are searched, filtered and paged', (tester) async {
    await open(tester, 'Menu', replies: {
      'GET restaurants/1/menu/categories': {
        'data': [
          {'id': 1, 'name': 'Mains'},
        ],
      },
      'GET restaurants/1/menu/items?per_page=100': {
        'data': [
          for (var i = 1; i <= 14; i++)
            {
              'id': i,
              'name': 'Dish $i',
              'category_id': 1,
              'status': i == 14 ? 'draft' : 'published',
              'version': 1,
              'image': null,
              'variants': <Object>[],
            },
        ],
      },
    });
    expect(find.text('Dish 12'), findsOneWidget);
    expect(find.text('Dish 13'), findsNothing);
    await tap(tester, find.byTooltip('Next page'));
    expect(find.text('Dish 13'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('tab-Draft')));
    expect(find.text('Dish 14'), findsOneWidget);
    expect(find.text('Dish 13'), findsNothing);
    await tester.enterText(field('Search'), 'dish 2');
    await tester.pumpAndSettle();
    expect(find.text('No items match. Try another word or filter.'),
        findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('tab-All')));
    expect(find.text('Dish 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a category someone else changed opens again on their version',
      (tester) async {
    Map<String, Object?> category(String name, int version) => {
          'id': 3,
          'name': name,
          'description': null,
          'is_visible': true,
          'version': version,
          'windows': <Object>[],
        };
    final (api, _) = await open(tester, 'Menu', replies: {
      'GET restaurants/1/menu/categories': {
        'data': [category('Mains', 1)],
      },
      'GET restaurants/1/menu/categories/3': {'data': category('Grills', 2)},
      'PATCH restaurants/1/menu/categories/3': const ApiException(
          409, 'This was changed by someone else.',
          code: 'stale_resource'),
    });
    await tap(tester, find.byKey(const ValueKey('tab-Categories')));
    await tap(tester, find.text('Mains'));
    await tester.enterText(field('Name'), 'Main dishes');
    await tap(tester, find.widgetWithText(FormSubmit, 'Save'));
    await tap(tester, find.text('Load the latest version'));
    expect(find.widgetWithText(TextFormField, 'Grills'), findsOneWidget);
    api.replies['PATCH restaurants/1/menu/categories/3'] = <String, dynamic>{};
    await tap(tester, find.widgetWithText(FormSubmit, 'Save'));
    final (_, body, _) = api.sent.lastWhere((s) => s.$1.startsWith('PATCH'));
    expect(body!['name'], 'Grills');
    expect(body['version'], 2);
  });

  testWidgets('an item someone else changed is never saved over',
      (tester) async {
    Map<String, Object?> item(String name, int version) => {
          'id': 5,
          'name': name,
          'category_id': 1,
          'description': null,
          'allergen_info': null,
          'status': 'published',
          'version': version,
          'image': null,
          'variants': [
            {
              'id': 9,
              'name': 'Regular',
              'description': null,
              'price_minor': 450000,
              'is_default': true,
            },
          ],
        };
    const path = 'restaurants/1/menu/items/5';
    final (api, _) = await open(tester, 'Menu', replies: {
      'GET restaurants/1/menu/categories': {
        'data': [
          {'id': 1, 'name': 'Mains'},
        ],
      },
      'GET restaurants/1/menu/items?per_page=100': {
        'data': [item('Chambo', 1)],
      },
      'GET $path': {'data': item('Chambo', 1)},
      'GET $path/modifier-groups': {
        'data': {'modifier_groups': <Object>[]},
      },
      'PATCH $path': const ApiException(
          409, 'This was changed by someone else.',
          code: 'stale_resource'),
    });
    await tap(tester, find.text('Chambo'));
    await tester.enterText(field('Name'), 'My chambo');
    await tap(tester, find.widgetWithText(FormSubmit, 'Save details'));
    api.replies['GET $path'] = {'data': item('Grilled chambo', 2)};
    await tap(tester, find.text('Load the latest version'));
    expect(
        find.widgetWithText(TextFormField, 'Grilled chambo'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'My chambo'), findsNothing);
    api.replies['PATCH $path'] = {'data': item('Grilled chambo', 3)};
    await tap(tester, find.widgetWithText(FormSubmit, 'Save details'));
    final (_, body, _) = api.sent.lastWhere((s) => s.$1.startsWith('PATCH'));
    expect(body!['version'], 2);
  });

  testWidgets('a session ended in the middle of a page signs out',
      (tester) async {
    await open(tester, 'Menu', replies: {
      'GET restaurants/1/menu/items?per_page=100':
          const ApiException(401, 'Unauthenticated.'),
    });
    expect(find.text('Sign in to DumaBuy'), findsOneWidget);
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
    await tester.enterText(field('Branch latitude (optional)'), '-14.4781');
    await tap(tester, find.widgetWithText(FormSubmit, 'Save'));
    expect(find.text('Add both, or neither'), findsOneWidget);
    await tester.enterText(field('Branch longitude (optional)'), '35.2645');
    await tap(tester, find.widgetWithText(FormSubmit, 'Save'));
    expect(find.text('Send for review'), findsNothing);
    expect(find.textContaining('can’t be sent for review yet'), findsOneWidget);
    expect(
        api.sent
            .firstWhere((s) => s.$1 == 'POST restaurant-applications')
            .$2!,
        allOf(
          containsPair('registration_number', null),
          containsPair('branch_address', null),
          containsPair('branch_latitude', '-14.4781'),
          containsPair('branch_longitude', '35.2645'),
        ));
  });
}
