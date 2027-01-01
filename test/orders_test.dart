import 'package:duma_desktop/data/api.dart';
import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/main.dart';
import 'package:duma_desktop/screens/sections/money.dart';
import 'package:duma_desktop/widgets/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const _path = 'restaurants/1/branches/7/orders';
const _openQuery =
    '$_path?status[]=pending&status[]=accepted&status[]=preparing&status[]=ready&per_page=50';
const _outQuery = '$_path?status[]=picked_up&per_page=50';

Json order(String code, String status,
        {String channel = 'delivery',
        String pay = 'cash',
        Json? schedule,
        bool prices = true}) =>
    {
      'reference': 'REF$code',
      'display_code': code,
      'status': status,
      'channel': channel,
      'payment_method': pay,
      if (prices) ...{
        'subtotal_minor': 980000,
        'delivery_fee_minor': 150000,
        'total_minor': 1130000,
        'amount_to_collect_minor': pay == 'cash' ? 1130000 : 0,
      },
      'lines': [
        {
          'quantity': 2,
          'item': {'id': 1, 'name': 'Chambo'},
          'variant': {'id': 1, 'name': 'Large'},
          'modifiers': [
            {
              'group': {'id': 1, 'name': 'Side'},
              'options': [
                {'id': 1, 'name': 'Nsima'},
              ],
            },
          ],
          if (prices) 'line_total_minor': 980000,
          'instructions': 'No salt',
        },
      ],
      'note': 'Ring the bell',
      'contact': {
        'name': 'Thoko Banda',
        'display_name': 'Thoko',
        'phone': '+265991234567',
      },
      'delivery': channel == 'delivery'
          ? {'address_line': 'House 4', 'area': 'Area 10', 'city': 'Lilongwe'}
          : null,
      'events': [
        {
          'event': 'placed',
          'status': 'pending',
          'actor': 'customer',
          'occurred_at': '2026-12-24T08:00:00Z',
        },
      ],
      'placed_at': '2026-12-24T08:00:00Z',
      'schedule': schedule,
    };

Json data(List<Json> all, {int last = 1}) => {
      'data': all,
      'meta': {'last_page': last, 'total': all.length},
    };

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1440, 1000)
      ..devicePixelRatio = 1;
  });

  Future<FakeApi> open(WidgetTester tester, Map<String, Object> replies,
      {String role = 'owner', String page = 'Orders'}) async {
    final api = FakeApi({
      'GET restaurants': {
        'data': [restaurant(1, 'Basil & Bloom', role: role)],
      },
      'GET restaurants/1/branches': {
        'data': [branch],
      },
      ...replies,
    });
    final session = Session(api: api, store: MemoryStore({'token': 't'}));
    await session.restore();
    await tester.pumpWidget(SwivtDesktopApp(session: session));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('nav-$page')));
    await tester.pumpAndSettle();
    return api;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder tab(String name) => find.byKey(ValueKey('tab-$name'));
  Object? sent(FakeApi api, String key) =>
      api.sent.lastWhere((s) => s.$1 == key).$2;

  test('roles may do what the API lets them', () {
    MyRestaurant as(String role) =>
        MyRestaurant.fromApi(restaurant(1, 'x', role: role));
    expect(Can.values.every(as('owner').can), isTrue);
    for (final (role, may, mayNot) in [
      ('manager', Can.reverseCash, Can.decideRefunds),
      ('cashier', Can.manageOrders, Can.prepareOrders),
      ('cashier', Can.recordCash, Can.reverseCash),
      ('kitchen', Can.prepareOrders, Can.manageOrders),
      ('dispatcher', Can.dispatchOrders, Can.stock),
    ]) {
      expect(as(role).can(may), isTrue, reason: '$role $may');
      expect(as(role).can(mayNot), isFalse, reason: '$role $mayNot');
    }
  });

  testWidgets('orders sit in the tab for their stage', (tester) async {
    await open(tester, {
      'GET $_openQuery': data([
        order('AAA', 'pending'),
        order('BBB', 'accepted'),
        order('CCC', 'accepted', schedule: {
          'scheduled_for': '2026-12-26T10:00:00Z',
          'preparation_due_at': '2026-12-26T09:00:00Z',
          'timing': 'upcoming',
          'affected': 'closed',
        }),
        order('DDD', 'ready', channel: 'pickup'),
      ]),
      // A collected pickup is over, and isn't on its way.
      'GET $_outQuery': data([
        order('EEE', 'picked_up'),
        order('FFF', 'picked_up', channel: 'pickup'),
      ]),
      'GET $_path?status[]=pending&per_page=1': data([order('AAA', 'pending')]),
    });
    expect(find.byKey(const ValueKey('badge-Orders')), findsOneWidget);
    expect(find.textContaining('CCC for 26 Dec 2026'), findsOneWidget);
    for (final (name, code) in [
      ('New', 'AAA'),
      ('Kitchen', 'BBB'),
      ('Later', 'CCC'),
      ('Ready', 'DDD'),
      ('On the way', 'EEE'),
    ]) {
      await tap(tester, tab(name));
      expect(find.text('$code · Thoko'), findsOneWidget, reason: name);
      expect(find.textContaining('· Thoko'), findsOneWidget, reason: name);
    }
  });

  testWidgets('a new order is noticed by itself', (tester) async {
    final api = await open(tester, {
      'GET $_path?status[]=pending&per_page=1': data([]),
    }, page: 'Team');
    expect(find.byKey(const ValueKey('badge-Orders')), findsNothing);
    api.replies['GET $_path?status[]=pending&per_page=1'] =
        data([order('AAA', 'pending')]);
    await tester.pump(const Duration(seconds: 16));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('badge-Orders')), findsOneWidget);
    expect(find.text('A new order has come in'), findsOneWidget);
  });

  testWidgets('delivering a cash order asks for the cash', (tester) async {
    final done = order('EEE', 'delivered');
    final api = await open(tester, {
      'GET $_outQuery': data([order('EEE', 'picked_up')]),
      'POST $_path/REFEEE/deliver': {'data': done},
      'POST $_path/REFEEE/cash-collections': <String, dynamic>{},
    });
    await tap(tester, tab('On the way'));
    await tap(tester, find.text('Mark delivered'));
    await tap(tester, find.text('Not yet'));
    expect(api.sent.where((s) => s.$1.endsWith('/deliver')), isEmpty);
    await tap(tester, find.text('Mark delivered'));
    await tap(tester, find.text('Mark delivered').last);
    expect(find.text('Cash received'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, '11,000');
    await tap(tester, find.widgetWithText(FormSubmit, 'Record cash'));
    expect(sent(api, 'POST $_path/REFEEE/cash-collections'),
        {'amount_minor': 1100000});
  });

  testWidgets('rejecting needs a reason, and a failure says what happened',
      (tester) async {
    final api = await open(tester, {
      'GET $_openQuery': data([order('AAA', 'pending')]),
      'GET $_path/REFAAA': {'data': order('AAA', 'pending')},
      'POST $_path/REFAAA/reject': <String, dynamic>{},
      'GET $_outQuery': data([order('EEE', 'picked_up', pay: 'online')]),
      'GET $_path/REFEEE': {'data': order('EEE', 'picked_up', pay: 'online')},
      'POST $_path/REFEEE/delivery-failed': <String, dynamic>{},
    });
    await tap(tester, find.text('AAA · Thoko'));
    expect(find.text('The customer says: Ring the bell'), findsOneWidget);
    expect(find.text('“No salt”'), findsOneWidget);
    await tap(tester, find.text('Reject'));
    await tap(tester, find.widgetWithText(FormSubmit, 'Reject order'));
    expect(find.text('Please fill in this field'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, 'No fish left');
    await tap(tester, find.widgetWithText(FormSubmit, 'Reject order'));
    expect(sent(api, 'POST $_path/REFAAA/reject'), {'reason': 'No fish left'});

    await tap(tester, find.text('All orders'));
    await tap(tester, tab('On the way'));
    await tap(tester, find.text('EEE · Thoko'));
    expect(find.textContaining('Paid online'), findsOneWidget);
    await tap(tester, find.text('Delivery failed'));
    await tap(tester, find.text('Couldn’t reach the customer'));
    // Nobody pays a paid order at the door.
    expect(find.text('The customer didn’t pay'), findsNothing);
    await tap(tester, find.text('Something else').last);
    await tester.enterText(find.byType(TextFormField).last, 'Road flooded');
    await tap(tester, find.widgetWithText(FormSubmit, 'End the order'));
    expect(sent(api, 'POST $_path/REFEEE/delivery-failed'),
        {'failure_code': 'other', 'note': 'Road flooded'});
  });

  testWidgets('an order shows what its coupon took off', (tester) async {
    await open(tester, {
      'GET $_openQuery': data([order('AAA', 'pending')]),
      'GET $_path/REFAAA': {
        'data': {
          ...order('AAA', 'pending'),
          'discount': {'code': 'CHAMBO20', 'amount_minor': 50000},
          'total_minor': 1080000,
        },
      },
    });
    await tap(tester, find.textContaining('AAA').first);
    expect(find.text('Coupon CHAMBO20'), findsOneWidget);
    expect(find.text('-MWK 500'), findsOneWidget);
  });

  testWidgets('the kitchen prepares, and sees no money', (tester) async {
    final api = await open(tester, {
      'GET $_openQuery': data([
        order('AAA', 'pending', prices: false),
        order('BBB', 'accepted', prices: false),
      ]),
      'POST $_path/REFBBB/start-preparing':
          const ApiException(409, 'This order cannot make that change.'),
    }, role: 'kitchen');
    expect(find.text('Accept order'), findsNothing);
    expect(tab('On the way'), findsNothing);
    expect(find.byKey(const ValueKey('nav-Payments')), findsNothing);
    await tap(tester, tab('Kitchen'));
    expect(find.textContaining('MWK'), findsNothing);
    final reads = api.sent.where((s) => s.$1 == 'GET $_openQuery').length;
    await tap(tester, find.text('Start preparing'));
    expect(find.text('This order cannot make that change.'), findsOneWidget);
    // Someone else moved it, so the list is read again.
    expect(api.sent.where((s) => s.$1 == 'GET $_openQuery').length,
        greaterThan(reads));
  });

  Json carried(String status, String job, {Json more = const {}}) => {
        'data': {
          'status': status,
          'requested_at': '2026-12-27T08:00:57Z',
          'closed_at': null,
          'rider': {
            'reference': 'JOB1',
            'status': job,
            'display_name': 'Chikondi',
            'vehicle': {'type': 'motorcycle', 'registration': 'LL 4521'},
            'phone': '+265998225456',
            'pickup_code': null,
            'position': null,
            'distance_m': 113,
            'accepted_at': '2026-12-27T08:01:00Z',
            'arrived_at_restaurant_at': null,
            'picked_up_at': null,
            'arrived_at_customer_at': null,
            'failure': null,
            ...more,
          },
          'earlier_offers': [
            {'reference': 'JOB0', 'status': 'declined'},
          ],
        },
      };

  testWidgets('a restaurant finds a rider and reads out the pickup code',
      (tester) async {
    final api = await open(tester, {
      'GET $_openQuery': data([order('CCC', 'ready')]),
      'GET $_path/REFCCC': {'data': order('CCC', 'ready')},
      'POST $_path/REFCCC/rider-search': <String, dynamic>{},
      'POST $_path/REFCCC/delivery/unassign': <String, dynamic>{},
      'POST $_path/REFCCC/hand-over': const ApiException(
          422, 'A Duma rider has this order.',
          code: 'override_reason_required'),
    });
    await tap(tester, tab('Ready'));
    await tap(tester, find.text('CCC · Thoko'));
    api.replies['GET $_path/REFCCC/delivery'] = carried(
        'rider_assigned', 'to_restaurant',
        more: {'pickup_code': '1749'});
    await tap(tester, find.text('Find a DumaBuy rider'));
    expect(find.text('Looking for a rider'), findsOneWidget);
    expect(find.text('1749'), findsOneWidget);
    expect(find.text('Chikondi is coming to collect it'), findsOneWidget);
    expect(find.text('Motorbike, LL 4521'), findsOneWidget);
    expect(find.text('1 declined'), findsOneWidget);
    expect(find.text('Deliver it ourselves'), findsNothing);

    await tap(tester, find.text('Take it from the rider'));
    await tester.enterText(find.byType(TextFormField).last, 'Too slow');
    await tap(tester, find.widgetWithText(FormSubmit, 'Take it away'));
    expect(sent(api, 'POST $_path/REFCCC/delivery/unassign'),
        {'reason': 'Too slow'});

    // Doing the rider's step takes a reason, and never asks for their cash.
    await tap(tester, find.text('Send out without the code'));
    expect(find.text('A DumaBuy rider has this order'), findsOneWidget);
    api.replies['POST $_path/REFCCC/hand-over'] = {
      'data': order('CCC', 'picked_up'),
    };
    await tester.enterText(find.byType(TextFormField).last, 'Phone broke');
    await tap(tester, find.widgetWithText(FormSubmit, 'Do it myself'));
    expect(sent(api, 'POST $_path/REFCCC/hand-over'),
        {'reason': 'Phone broke'});
    expect(find.text('Cash received'), findsNothing);
  });

  for (final (status, tabName, advice) in const [
    ('ready', 'Ready', 'Choose “Deliver it ourselves”'),
    (
      'preparing',
      'Kitchen',
      'Once it’s ready, choose “Deliver it ourselves”'
    ),
  ]) {
    testWidgets('without rider pay, a $status order says what to do instead',
        (tester) async {
      await open(tester, {
        'GET $_openQuery': data([order('CCC', status)]),
        'GET $_path/REFCCC': {'data': order('CCC', status)},
        'POST $_path/REFCCC/rider-search': const ApiException(
            409, 'Rider pay is not set for this currency.',
            code: 'rider_pay_not_configured'),
      });
      await tap(tester, tab(tabName));
      await tap(tester, find.text('CCC · Thoko'));
      await tap(tester, find.text('Find a DumaBuy rider'));
      expect(find.text('DumaBuy riders aren’t available yet. $advice'),
          findsOneWidget);
      expect(find.textContaining('currency'), findsNothing);
    });
  }

  testWidgets('a ready delivery asks who takes it, and says what that means',
      (tester) async {
    final api = await open(tester, {
      'GET $_openQuery': data([order('CCC', 'ready')]),
      'GET $_path/REFCCC': {'data': order('CCC', 'ready')},
      'POST $_path/REFCCC/hand-over': {'data': order('CCC', 'picked_up')},
    });
    await tap(tester, tab('Ready'));
    await tap(tester, find.text('Arrange delivery'));
    expect(find.text('Who delivers this order?'), findsOneWidget);
    expect(find.text('Find a DumaBuy rider'), findsOneWidget);
    await tap(tester, find.text('Deliver it ourselves'));
    expect(find.textContaining('No DumaBuy rider will come'), findsOneWidget);
    await tap(tester, find.text('Go back'));
    expect(api.sent.where((s) => s.$1.endsWith('/hand-over')), isEmpty);

    api.replies['GET $_path/REFCCC'] = {'data': order('CCC', 'picked_up')};
    await tap(tester, find.text('Deliver it ourselves'));
    await tap(tester, find.text('Yes, we deliver it'));
    expect(api.sent.where((s) => s.$1.endsWith('/hand-over')), hasLength(1));
    expect(
        find.text('You are delivering this order yourselves'), findsOneWidget);
    expect(find.text('Find a DumaBuy rider'), findsNothing);
  });

  testWidgets('an order for later says from when a rider can be asked for',
      (tester) async {
    // Within the last half hour the API calls it approaching, and still refuses.
    for (final timing in ['upcoming', 'approaching']) {
      final later = order('CCC', 'ready', schedule: {
        'scheduled_for': '2026-12-26T10:00:00Z',
        'preparation_due_at': '2026-12-26T09:00:00Z',
        'timing': timing,
      });
      await open(tester, {
        'GET $_openQuery': data([later]),
        'GET $_path/REFCCC': {'data': later},
      });
      await tap(tester, tab('Ready'));
      await tap(tester, find.text('Arrange delivery'));
      expect(find.textContaining('You can ask for a DumaBuy rider from'),
          findsOneWidget, reason: timing);
      expect(find.text('Find a DumaBuy rider'), findsNothing, reason: timing);
      expect(find.text('Deliver it ourselves'), findsOneWidget, reason: timing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('with a rider coming there is nothing more to press',
      (tester) async {
    await open(tester, {
      'GET $_openQuery': data([order('CCC', 'ready')]),
      'GET $_path/REFCCC': {'data': order('CCC', 'ready')},
      'GET $_path/REFCCC/delivery': carried('rider_assigned', 'to_restaurant',
          more: {'pickup_code': '1749'}),
    });
    await tap(tester, tab('Ready'));
    await tap(tester, find.text('CCC · Thoko'));
    expect(find.text('Chikondi is delivering this order'), findsOneWidget);
    expect(find.textContaining('nothing more to press'), findsOneWidget);
    expect(find.text('Deliver it ourselves'), findsNothing);
  });

  testWidgets('food that comes back ends the order as the rider said',
      (tester) async {
    const back = 'POST $_path/REFEEE/delivery/confirm-return';
    final api = await open(tester, {
      'GET $_outQuery': data([order('EEE', 'picked_up')]),
      'GET $_path/REFEEE': {'data': order('EEE', 'picked_up')},
      'GET $_path/REFEEE/delivery': carried('returning', 'returning', more: {
        'failure': {
          'code': 'customer_refused',
          'note': 'Changed their mind',
          'reported_at': '2026-12-27T08:01:33Z',
          'answer_by': '2026-12-27T08:31:33Z',
        },
      }),
      back: <String, dynamic>{},
      'POST $_path/REFEEE/delivery/waive-return': <String, dynamic>{},
    });
    await tap(tester, tab('On the way'));
    await tap(tester, find.text('EEE · Thoko'));
    expect(find.textContaining('“Changed their mind”'), findsOneWidget);
    // It can't be delivered any more.
    expect(find.text('Mark delivered'), findsNothing);
    expect(find.text('Delivered, without the code'), findsNothing);

    await tap(tester, find.text('The food is back'));
    await tap(tester, find.widgetWithText(FormSubmit, 'It’s back'));
    expect(sent(api, back), <String, dynamic>{});

    await tap(tester, find.text('It doesn’t come back'));
    await tester.enterText(find.byType(TextFormField).last, 'It was spilled');
    await tap(tester, find.widgetWithText(FormSubmit, 'End it'));
    expect(sent(api, 'POST $_path/REFEEE/delivery/waive-return'),
        {'reason': 'It was spilled'});
  });

  testWidgets('the kitchen sees the rider but can’t send for one',
      (tester) async {
    await open(tester, {
      'GET $_openQuery': data([order('BBB', 'preparing', prices: false)]),
      'GET $_path/REFBBB': {'data': order('BBB', 'preparing', prices: false)},
    }, role: 'kitchen');
    await tap(tester, tab('Kitchen'));
    await tap(tester, find.text('BBB · Thoko'));
    expect(find.text('DumaBuy rider'), findsOneWidget);
    expect(find.text('Find a DumaBuy rider'), findsNothing);
  });

  testWidgets('past orders come the latest first', (tester) async {
    const past =
        '$_path?status[]=delivered&status[]=picked_up&status[]=delivery_failed&status[]=rejected&status[]=cancelled&per_page=25';
    await open(tester, {
      'GET $past': data([order('OLD', 'delivered')], last: 2),
      'GET $past&page=2':
          data([order('MID', 'delivered'), order('NEW', 'cancelled')], last: 2),
    });
    await tap(tester, tab('Past'));
    expect(find.text('OLD · Thoko'), findsNothing);
    expect(tester.getTopLeft(find.text('NEW · Thoko')).dy,
        lessThan(tester.getTopLeft(find.text('MID · Thoko')).dy));
    await tap(tester, find.byTooltip('Next page'));
    expect(find.text('OLD · Thoko'), findsOneWidget);
  });

  testWidgets('the owner decides a refund within what is left',
      (tester) async {
    final api = await open(tester, page: 'Refunds', {
      'GET restaurants/1/refund-cases?per_page=25&page=1': data([
        {
          'id': 3,
          'kind': 'failed_delivery',
          'status': 'awaiting_owner',
          'order': {
            'reference': 'REFEEE',
            'delivery_failure_code': 'customer_refused',
            'branch_id': 7,
          },
          'charged_minor': 1130000,
          'refundable_minor': 1130000,
          'amount_minor': null,
          'owner_deadline_at': '2026-12-26T08:00:00Z',
          'decisions': <Object>[],
        },
      ]),
      'POST $_path/REFEEE/refund-decision': <String, dynamic>{},
    });
    await tap(tester, find.text('Decide'));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, '99999');
    await tester.enterText(fields.last, 'Food was made');
    await tap(tester, find.widgetWithText(FormSubmit, 'Decide'));
    expect(find.text('At most MWK 11,300'), findsOneWidget);
    await tester.enterText(fields.first, '0');
    await tap(tester, find.widgetWithText(FormSubmit, 'Decide'));
    expect(sent(api, 'POST $_path/REFEEE/refund-decision'),
        {'amount_minor': 0, 'reason': 'Food was made'});
  });

  testWidgets('the owner sees what was paid', (tester) async {
    Json row(int amount) => {
          'key': '2026-12-24',
          'currency': 'MWK',
          'count': 1,
          'amount_minor': amount,
        };
    final session = {
      'from': '', 'to': '', 'group_by': 'day', //
      'payments': [row(1130000)],
      'refunds': [row(50000)],
      'cash_collected': [
        {
          'currency': 'MWK',
          'count': 2,
          'amount_minor': 2000000,
          'difference_minor': -30000,
        },
      ],
    };
    final now = DateTime.now();
    String day(DateTime d) => d.toString().substring(0, 10);
    final from = day(DateTime(now.year, now.month, now.day - 29));
    await open(tester, page: 'Payments', {
      'GET restaurants/1/payment-summary?from=$from&to=${day(now)}': {
        'data': session,
      },
    });
    expect(find.text('MWK 11,300'), findsNWidgets(2));
    expect(find.text('MWK 300 less than the orders came to'), findsOneWidget);
    expect(find.text('24 Dec 2026'), findsWidgets);
  });

  testWidgets('a report is up to today when the app stays open for days',
      (tester) async {
    addTearDown(() => clockNow = DateTime.now);
    clockNow = () => DateTime(2026, 3, 10, 18);
    final api = await open(tester, page: 'Payments', const {});
    String asked() => api.sent.last.$1.split('?').last;
    expect(asked(), 'from=2026-02-09&to=2026-03-10');

    clockNow = () => DateTime(2026, 3, 11, 8);
    await tap(tester, tab('7 days'));
    expect(asked(), 'from=2026-03-05&to=2026-03-11');

    // Choosing the days starts from the ones on screen.
    await tap(tester, tab('Other days'));
    expect(asked(), 'from=2026-03-05&to=2026-03-11');
  });
}
