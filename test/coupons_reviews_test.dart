import 'package:duma_desktop/data/api.dart';
import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/main.dart';
import 'package:duma_desktop/widgets/forms.dart';
import 'package:duma_desktop/screens/sections/phone_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Json coupon({Json more = const {}}) => {
      'id': 4,
      'version': 3,
      'code': 'CHAMBO20',
      'type': 'percent',
      'percent': 20,
      'amount_minor': null,
      'max_discount_minor': 500000,
      'minimum_order_minor': 1000000,
      'starts_at': '2026-01-01T06:30:00Z',
      'ends_at': null,
      'max_uses': 50,
      'max_uses_per_customer': 1,
      'uses': 7,
      'is_listed': true,
      'is_active': true,
      'stopped': null,
      'created_at': '2026-01-01T06:00:00Z',
      ...more,
    };

Json review({Json more = const {}}) => {
      'id': 9,
      'version': 2,
      'author': 'Thoko',
      'restaurant_rating': 2,
      'food_rating': 3,
      'delivery_rating': null,
      'comment': 'The chips were cold',
      'reply': null,
      'created_at': '2026-12-24T10:00:00Z',
      'order': {'reference': 'REF1', 'display_code': 'A7K2'},
      'branch': {'id': 7, 'name': 'Area 10'},
      'status': 'visible',
      'hidden_reason': null,
      'report': null,
      ...more,
    };

Json page(List<Json> all) => {
      'data': all,
      'meta': {'last_page': 1},
    };

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1440, 1400)
      ..devicePixelRatio = 1;
  });

  Future<FakeApi> open(WidgetTester tester, String section,
      {Map<String, Object> replies = const {},
      String role = 'owner',
      List<int> branches = const [],
      bool admin = false}) async {
    final api = FakeApi({
      if (admin)
        'GET me': {
          'data': {
            ...FakeApi.user,
            'roles': ['admin'],
          },
        },
      'GET restaurants': {
        'data': [
          if (!admin) {
            ...restaurant(1, 'Basil & Bloom'),
            'my_membership': {'role': role, 'branch_ids': branches},
          },
        ],
      },
      ...replies,
    });
    final session = Session(api: api, store: MemoryStore({'token': 't'}));
    await session.restore();
    await tester.pumpWidget(SwivtDesktopApp(session: session));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(ValueKey('nav-$section')));
    await tester.tap(find.byKey(ValueKey('nav-$section')));
    await tester.pumpAndSettle();
    return api;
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

  Json? sent(FakeApi api, String what) =>
      api.sent.where((s) => s.$1 == what).lastOrNull?.$2;

  const coupons = 'restaurants/1/coupons';
  const list = 'GET $coupons?per_page=25&page=1';

  testWidgets('a coupon is added with a code, a percentage and no end',
      (tester) async {
    final api = await open(tester, 'Coupons',
        replies: {'POST $coupons': <String, dynamic>{}});
    await tap(tester, find.text('Add coupon'));
    await tester.enterText(field('Code'), 'chambo20');
    await tester.enterText(field('Percent off'), '95');
    await tap(tester, find.text('Add coupon').last);
    expect(find.text('Enter a number from 1 to 90'), findsOneWidget);
    expect(sent(api, 'POST $coupons'), isNull);
    await tester.enterText(field('Percent off'), '20');
    await tester.enterText(field('At most (MWK) (optional)'), '5,000');
    await tap(tester, find.text('Add coupon').last);
    final body = sent(api, 'POST $coupons')!;
    expect(body['starts_at'], endsWith('Z'));
    expect(body..remove('starts_at'), {
      'code': 'CHAMBO20',
      'type': 'percent',
      'percent': 20,
      'max_discount_minor': 500000,
      'menu_item_ids': <int>[],
      'minimum_order_minor': 0,
      'ends_at': null,
      'max_uses': null,
      'max_uses_per_customer': null,
      'is_listed': true,
      'is_active': true,
    });
    expect(api.sent.where((s) => s.$1 == list), hasLength(2));
  });

  const menu = 'GET restaurants/1/menu/items?per_page=100';
  Json dish(int id, String name, [String status = 'published']) =>
      {'id': id, 'name': name, 'status': status};

  Future<void> choose(WidgetTester tester, String from, String to) async {
    await tap(tester, find.text(from));
    await tap(tester, find.text(to).last);
  }

  testWidgets('a coupon is for the dishes that are picked', (tester) async {
    final api = await open(tester, 'Coupons', replies: {
      menu: page([
        dish(5, 'Chambo'),
        dish(6, 'Chips'),
        dish(7, 'Secret', 'draft'),
      ]),
      'POST $coupons': <String, dynamic>{},
    });
    await tap(tester, find.text('Add coupon'));
    await tester.enterText(field('Code'), 'chambo20');
    await tester.enterText(field('Percent off'), '20');
    await choose(tester, 'All food', 'Dishes I choose');
    expect(find.text('Secret'), findsNothing);
    final save = find.widgetWithText(FormSubmit, 'Add coupon');
    await tap(tester, save);
    expect(find.text('Choose at least one dish'), findsOneWidget);
    expect(sent(api, 'POST $coupons'), isNull);
    await tester.enterText(field('Find a dish'), 'chi');
    await tester.pumpAndSettle();
    expect(find.text('Chambo'), findsNothing);
    await tap(tester, find.text('Chips'));
    expect(find.text('Choose at least one dish'), findsNothing);
    await tap(tester, save);
    expect(sent(api, 'POST $coupons')!['menu_item_ids'], [6]);
  });

  testWidgets('a menu that can’t be read never makes it one for all food',
      (tester) async {
    final api = await open(tester, 'Coupons', replies: {
      menu: const ApiException(500, 'Down'),
      'POST $coupons': <String, dynamic>{},
    });
    await tap(tester, find.text('Add coupon'));
    await tester.enterText(field('Code'), 'chambo20');
    await tester.enterText(field('Percent off'), '20');
    await choose(tester, 'All food', 'Dishes I choose');
    expect(find.text('Try again'), findsOneWidget);
    await tap(tester, find.widgetWithText(FormSubmit, 'Add coupon'));
    expect(find.text('Choose at least one dish'), findsOneWidget);
    expect(sent(api, 'POST $coupons'), isNull);
  });

  testWidgets('a coupon keeps a dish that left the menu until it is unticked',
      (tester) async {
    final json = coupon(more: {
      'menu_items': [
        {'id': 5, 'name': 'Chambo', 'on_menu': true},
        {'id': 8, 'name': 'Goat', 'on_menu': false},
      ],
    });
    final api = await open(tester, 'Coupons', replies: {
      list: page([json]),
      menu: page([dish(5, 'Chambo'), dish(8, 'Goat', 'archived')]),
      'PUT $coupons/4': <String, dynamic>{},
    });
    expect(find.text('Only on Chambo, Goat (off the menu)'), findsOneWidget);
    await tap(tester, find.text('Edit'));
    expect(find.text('2 chosen'), findsOneWidget);
    await tap(tester, find.text('Chambo'));
    await tap(tester, find.text('Save coupon'));
    expect(sent(api, 'PUT $coupons/4')!['menu_item_ids'], [8]);
  });

  testWidgets('an amount off needs a larger order, in whole kwacha',
      (tester) async {
    final api = await open(tester, 'Coupons', replies: {
      list: page([
        coupon(more: {
          'type': 'fixed',
          'percent': null,
          'amount_minor': 200000,
          'max_discount_minor': null,
        }),
      ]),
      'PUT $coupons/4': <String, dynamic>{},
    });
    await tap(tester, find.text('Edit'));
    expect(find.text('Code'), findsNothing);
    await tester.enterText(field('Smallest food total (MWK)'), '2000');
    await tester.enterText(field('Amount off (MWK)'), '2000.50');
    await tap(tester, find.text('Save coupon'));
    expect(find.text('Enter whole kwacha such as 2000'), findsOneWidget);
    await tester.enterText(field('Amount off (MWK)'), '2000');
    await tap(tester, find.text('Save coupon'));
    expect(find.text('This must be more than the amount off'), findsOneWidget);
    await tester.enterText(field('Smallest food total (MWK)'), '8000');
    await tap(tester, find.text('Save coupon'));
    final body = sent(api, 'PUT $coupons/4')!;
    expect(body, containsPair('version', 3));
    expect(body, containsPair('minimum_order_minor', 800000));
    expect(body, containsPair('amount_minor', 200000));
    // What wasn't touched stays as it was.
    expect(body, containsPair('starts_at', '2026-01-01T06:30:00Z'));
    expect(body.keys, isNot(contains('percent')));
    expect(body.keys, isNot(contains('code')));
  });

  testWidgets('a long coupon form scrolls, and shows a mistake out of view',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    final api = await open(tester, 'Coupons');
    await tap(tester, find.text('Add coupon'));
    final save = find.widgetWithText(FormSubmit, 'Add coupon');
    final title = find.text('New coupon');
    final at = (tester.getRect(title), tester.getRect(save));
    expect(at.$2.bottom, lessThan(720));
    await tester.ensureVisible(find.text('Customers can use it'));
    await tester.pumpAndSettle();
    expect((tester.getRect(title), tester.getRect(save)), at);
    expect(field('Code').hitTestable(), findsNothing);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(field('Code').hitTestable(), findsOneWidget);
    expect(sent(api, 'POST $coupons'), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a coupon says why it can’t be used', (tester) async {
    await open(tester, 'Coupons', replies: {
      list: page([
        coupon(),
        coupon(more: {'uses': 50}),
        coupon(more: {'ends_at': '2026-01-02T00:00:00Z'}),
        coupon(more: {'starts_at': '2099-01-02T00:00:00Z'}),
        coupon(more: {'is_active': false}),
        coupon(more: {
          'stopped': {'at': '2026-02-01T00:00:00Z', 'reason': 'Misused'},
        }),
      ]),
    });
    for (final s in ['On', 'Used up', 'Ended', 'Not started', 'Off']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.text('Stopped by DumaBuy'), findsOneWidget);
    expect(find.text('Why: Misused'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a manager of one branch answers reviews but sets no coupons',
      (tester) async {
    await open(tester, 'Coupons', role: 'manager', branches: [7]);
    expect(find.textContaining('people who cover all branches'),
        findsOneWidget);
    expect(find.text('Add coupon'), findsNothing);
    await tap(tester, find.byKey(const ValueKey('nav-Reviews')));
    expect(find.text('No reviews here.'), findsOneWidget);
  });

  testWidgets('the logo is for managers of every branch, the name is not',
      (tester) async {
    final replies = {
      'GET restaurants/1': {
        'data': {'id': 1, 'name': 'KFC', 'cuisines': <Json>[]},
      },
    };
    await open(tester, 'Settings', role: 'manager', replies: replies);
    expect(find.textContaining('You can change the logo'), findsOneWidget);
    expect(find.text('Add'), findsNWidgets(2));
    expect(find.text('Save'), findsNothing);

    await open(tester, 'Settings',
        role: 'manager', branches: [7], replies: replies);
    expect(find.text('Only an owner can change these details.'),
        findsOneWidget);
    expect(find.text('Add'), findsNothing);
  });

  group('the phone view', () {
    const menu = 'catalog/restaurants/kfc/branches/7/menu';
    Json dish(String name, int price, {bool available = true}) => {
          'name': name,
          'description': 'Hot',
          'image': null,
          'available': available,
          'variants': [
            {'price_minor': price + 50000, 'available': true},
            {'price_minor': price, 'available': true},
            {'price_minor': 100, 'available': false},
          ],
        };
    final replies = <String, Object>{
      'GET restaurants/1': {
        'data': {
          'id': 1,
          'name': 'KFC',
          'slug': 'kfc',
          'description': 'Fried chicken',
          'cuisines': <Json>[],
        },
      },
      'GET restaurants/1/branches': {
        'data': [branch],
      },
      'GET $menu': {
        'data': {
          'branch': {
            'name': 'Area 10',
            'preparation_minutes': 15,
            'availability': {
              'status': 'open',
              'closes_at': '2026-12-24T19:00:00Z',
              'next_opens_at': null,
            },
          },
          'categories': [
            {
              'name': 'Buckets',
              'in_window': true,
              'items': [
                dish('Streetwise', 650000),
                dish('Wings', 300000, available: false),
              ],
            },
          ],
        },
      },
    };
    final phone = find.byType(PhoneView);
    Finder on(String text) =>
        find.descendant(of: phone, matching: find.text(text));

    testWidgets('shows the branch and what is typed, before it is saved',
        (tester) async {
      await open(tester, 'Settings', replies: replies);
      expect(on('Open · closes 21:00'), findsOneWidget);
      expect(on('15–25 min'), findsOneWidget);
      // The lowest price that can be had.
      expect(on('MK 6,500'), findsOneWidget);
      expect(on('Sold out today'), findsOneWidget);

      await tester.enterText(
          find.widgetWithText(TextFormField, 'KFC'), 'KFC Malawi');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Fried chicken'), 'Crispy');
      await tester.pump();
      expect(on('KFC Malawi'), findsOneWidget);
      expect(on('Crispy'), findsOneWidget);
    });

    testWidgets('stays in the window, and is behind a button in a narrow one',
        (tester) async {
      final view = tester.view..physicalSize = const Size(1440, 700);
      await open(tester, 'Settings', replies: replies);
      final page = tester.state<ScrollableState>(
          find.ancestor(of: phone, matching: find.byType(Scrollable)).first);
      page.position.jumpTo(300);
      await tester.pump();
      final top = tester.getTopLeft(on('KFC')).dy;
      page.position.jumpTo(340);
      await tester.pump();
      expect(tester.getTopLeft(on('KFC')).dy, top);

      await tester.enterText(
          find.widgetWithText(TextFormField, 'KFC'), 'KFC Malawi');
      view.physicalSize = const Size(1000, 700);
      await tester.pumpAndSettle();
      expect(phone, findsNothing);
      await tap(tester, find.text('Phone view'));
      expect(on('KFC Malawi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('says when customers can’t see the branch', (tester) async {
      await open(tester, 'Settings', replies: {
        ...replies,
        'GET $menu': const ApiException(404, 'Not found'),
      });
      expect(
          find.descendant(
              of: phone,
              matching: find.textContaining('can’t see this branch')),
          findsOneWidget);
    });
  });

  testWidgets('a review is answered and reported', (tester) async {
    const reviews = 'restaurants/1/reviews';
    final api = await open(tester, 'Reviews', replies: {
      'GET $reviews?show=unanswered&per_page=25&page=1': page([review()]),
      'GET $reviews?per_page=25&page=1': page([
        review(more: {
          'reply': {'body': 'Sorry', 'at': '2026-12-24T12:00:00Z'},
          'report': {'status': 'open', 'reason': 'Abusive', 'at': ''},
        }),
      ]),
      'PUT $reviews/9/reply': <String, dynamic>{},
      'POST $reviews/9/report': <String, dynamic>{},
    });
    expect(find.text('The chips were cold'), findsOneWidget);
    await tap(tester, find.text('Reply'));
    await tester.enterText(field('Your reply'), 'We are sorry');
    await tap(tester, find.text('Post reply'));
    expect(sent(api, 'PUT $reviews/9/reply'),
        {'reply': 'We are sorry', 'version': 2});
    await tap(tester, find.text('Report'));
    await tester.enterText(field('Reason'), 'Abusive');
    await tap(tester, find.text('Report').last);
    expect(sent(api, 'POST $reviews/9/report'), {'reason': 'Abusive'});

    await tap(tester, find.byKey(const ValueKey('tab-All')));
    expect(
        find.text('Reported, waiting for DumaBuy: Abusive'), findsOneWidget);
    expect(find.text('Report'), findsNothing);
    await tap(tester, find.text('Remove reply'));
    await tap(tester, find.text('Remove reply').last);
    expect(sent(api, 'PUT $reviews/9/reply'), {'reply': null, 'version': 2});
  });

  testWidgets('an administrator hides a reported review, or keeps it',
      (tester) async {
    final api = await open(tester, 'Reviews', admin: true, replies: {
      'GET admin/reviews?show=reported&per_page=25&page=1': page([
        review(more: {
          'restaurant': {'id': 1, 'name': 'Basil & Bloom'},
          'report': {'status': 'open', 'reason': 'Abusive', 'at': ''},
        }),
      ]),
      'POST admin/reviews/9/hide': <String, dynamic>{},
      'POST admin/reviews/9/dismiss-report': <String, dynamic>{},
    });
    expect(find.text('Reported by the restaurant: Abusive'), findsOneWidget);
    await tap(tester, find.text('Hide'));
    await tester.enterText(field('Reason'), 'Insults');
    await tap(tester, find.text('Hide review'));
    expect(sent(api, 'POST admin/reviews/9/hide'), {'reason': 'Insults'});
    await tap(tester, find.text('Keep it'));
    expect(api.sent.map((s) => s.$1),
        contains('POST admin/reviews/9/dismiss-report'));
  });

  testWidgets('an administrator finds a coupon and stops it', (tester) async {
    final json = coupon(more: {
      'restaurant': {'id': 1, 'name': 'Basil & Bloom', 'currency': 'MWK'},
    });
    final api = await open(tester, 'Coupons', admin: true, replies: {
      'GET admin/coupons?status=on&per_page=25&page=1': page([]),
      'GET admin/coupons?status=on&per_page=25&page=1&q=Basil+%26':
          page([json]),
      'POST admin/coupons/4/stop': <String, dynamic>{},
    });
    expect(find.text('No coupons here.'), findsOneWidget);
    await tester.enterText(field('Search'), 'Basil & ');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Stop'));
    await tester.enterText(field('Reason'), 'Misused');
    await tap(tester, find.text('Stop coupon'));
    expect(sent(api, 'POST admin/coupons/4/stop'), {'reason': 'Misused'});
  });
}
