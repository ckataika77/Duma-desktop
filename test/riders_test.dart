import 'package:duma_desktop/data/api.dart';
import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/main.dart';
import 'package:duma_desktop/widgets/forms.dart';
import 'package:duma_desktop/widgets/live.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const _again = ApiException(
    403, 'Confirm your password and authenticator code first.',
    code: 'strong_authentication_required');

Json list(List<Json> all, {Json more = const {}}) => {
      'data': all,
      'meta': {'last_page': 1, 'total': all.length},
      ...more,
    };

const _row = {
  'reference': 'RID1',
  'status': 'pending',
  'display_name': 'Chikondi',
  'area': 'Area 25',
  'city': 'Lilongwe',
  'vehicle_type': 'motorcycle',
  'submitted_at': '2026-12-26T08:00:00Z',
  'decided_at': null,
};

Json rider(String status,
        {List<String> left = const [], String paper = 'accepted'}) =>
    {
      ..._row,
      'status': status,
      'legal_name': 'Chikondi Banda',
      'date_of_birth': '1998-04-02',
      'vehicle': {'type': 'motorcycle', 'registration': 'LL 4521'},
      'availability': 'offline',
      'is_busy': false,
      'is_account_active': true,
      'reason': null,
      'legal_hold': null,
      'required_documents': ['national_id'],
      'documents_to_accept': left,
      'documents': [
        {
          'reference': 'DOC1',
          'type': 'national_id',
          'mime_type': 'image/png',
          'size_bytes': 100,
          'expires_on': '2030-01-01',
          'is_expired': false,
          'status': paper,
          'rejection_reason': null,
          'is_used_by_another_rider': true,
          'uploaded_at': '2026-12-26T07:00:00Z',
          'reviewed_at': null,
        },
      ],
      'history': [
        {
          'event': 'submitted',
          'actor': 'rider',
          'administrator': null,
          'reason': null,
          'details': null,
          'occurred_at': '2026-12-26T08:00:00Z',
        },
      ],
    };

Json delivery(String status, {String order = 'picked_up'}) => {
      'reference': 'JOB1',
      'status': status,
      'order': {
        'reference': 'ORD1',
        'status': order,
        'payment_method': 'cash',
      },
      'restaurant': {'id': 4, 'name': 'Steers', 'branch': 'City Centre'},
      'rider': {
        'reference': 'RID1',
        'display_name': 'Chikondi',
        'vehicle_type': 'motorcycle',
      },
      'offered_at': '2026-12-27T08:01:25Z',
      'accepted_at': '2026-12-27T08:01:29Z',
      'arrived_at_restaurant_at': null,
      'picked_up_at': null,
      'arrived_at_customer_at': null,
      'returning_at': null,
      'closed_at': status == 'delivered' ? '2026-12-27T08:31:29Z' : null,
      'close_reason': null,
      'failure_code': null,
      'pickup_proof': 'code',
      'delivery_proof': null,
      'wrong_codes': 2,
      'distance_m': 1562,
      'events': <Object>[],
      'location_flags': [
        {
          'kind': 'impossible_speed',
          'value': 190,
          'flagged_at': '2026-12-27T08:05:00Z',
        },
      ],
      'looked_at_by': <Object>[],
    };

Json riderCase(String status, {String kind = 'correction', int? amount}) => {
      'reference': 'CASE1',
      'kind': kind,
      'status': status,
      'rider': {'reference': 'RID1', 'name': 'Chikondi Banda'},
      'delivery_reference': 'JOB1',
      'order_reference': 'ORD1',
      'opened_by': 'rider',
      'reason': 'It was much further',
      'currency': 'MWK',
      'cash': null,
      'promised_minor': 150000,
      'proposed_amount_minor': amount,
      'opened_at': '2026-12-27T08:01:10Z',
      'closed_at': null,
      'events': <Object>[],
    };

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1440, 1000)
      ..devicePixelRatio = 1;
  });

  Future<FakeApi> open(
      WidgetTester tester, String page, Map<String, Object> replies) async {
    final api = FakeApi({
      'GET me': {
        'data': {
          ...FakeApi.user,
          'roles': ['admin'],
        },
      },
      'GET restaurants': {'data': <Object>[]},
      ...replies,
    });
    final session = Session(api: api, store: MemoryStore({'token': 't'}));
    await session.restore();
    await tester.pumpWidget(SwivtDesktopApp(session: session));
    await tester.pumpAndSettle();
    final nav = find.byKey(ValueKey('nav-$page'));
    await tester.scrollUntilVisible(nav, 100,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(nav);
    await tester.pumpAndSettle();
    await tester.tap(nav);
    await tester.pumpAndSettle();
    return api;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder input(String label) => find.descendant(
      of: find.widgetWithText(SwivtInput, label),
      matching: find.byType(TextFormField));
  Finder submit(String label) => find.widgetWithText(FormSubmit, label);
  List<Object?> all(FakeApi api, String key) =>
      [for (final s in api.sent) if (s.$1 == key) s.$2];

  testWidgets('a rider is approved once every document is accepted',
      (tester) async {
    const accept = 'POST admin/riders/RID1/documents/DOC1/accept';
    const approve = 'POST admin/riders/RID1/approve';
    final opened = <String>[];
    final usual = openDocument;
    openDocument = (name, _) async => opened.add(name);
    addTearDown(() => openDocument = usual);
    final api = await open(tester, 'Riders', {
      'GET admin/riders?status=pending&per_page=25&page=1': list([_row]),
      'GET admin/riders/RID1': {
        'data': rider('pending', left: ['national_id'], paper: 'pending'),
      },
      accept: <String, dynamic>{},
      approve: _again,
      'POST admin/administrators/step-up': <String, dynamic>{},
    });
    await tap(tester, find.text('Chikondi'));
    expect(find.textContaining('Still to accept'), findsOneWidget);
    expect(find.textContaining('very same file'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);

    api.replies['GET admin/riders/RID1'] = {'data': rider('pending')};
    await tap(tester, find.text('Accept'));
    expect(all(api, accept), hasLength(1));

    await tap(tester, find.text('Approve'));
    await tester.enterText(input('National ID number'), 'X-1');
    await tester.tap(submit('Approve'));
    await tester.pumpAndSettle();
    expect(all(api, approve), isEmpty);
    await tester.enterText(input('National ID number'), 'MW-12345');
    await tester.tap(submit('Approve'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Confirm it’s you'), findsOneWidget);
    await tester.enterText(input('Your password'), 'secret');
    await tester.enterText(input('Code from your app'), '123456');
    api.replies[approve] = <String, dynamic>{};
    api.replies['GET admin/riders/RID1'] = {'data': rider('approved')};
    await tester.tap(submit('Confirm'));
    await tester.pumpAndSettle();
    expect(all(api, approve).last, {'national_id_number': 'MW-12345'});
    expect(find.text('Chikondi can ride'), findsOneWidget);
    expect(find.text('Suspend'), findsOneWidget);
  });

  testWidgets('an approved rider shows earnings and cash still held',
      (tester) async {
    final api = await open(tester, 'Riders', {
      'GET admin/riders?status=pending&per_page=25&page=1': list([
        {..._row, 'status': 'approved'},
      ]),
      'GET admin/riders/RID1': {'data': rider('approved')},
      'GET admin/riders/RID1/earnings?per_page=10&page=1': list([
        {
          'reference': 'E1',
          'kind': 'adjustment',
          'delivery_reference': 'JOB1',
          'case_reference': 'CASE1',
          'currency': 'MWK',
          'amount_minor': -20000,
          'earned_at': '2026-12-27T08:31:29Z',
        },
      ], more: {
        'summary': {
          'earned': [
            {
              'currency': 'MWK',
              'today_minor': 150000,
              'this_week_minor': 150000,
              'this_month_minor': 450000,
              'total_minor': 900000,
            },
          ],
          'cash_to_hand_over': [
            {
              'delivery_reference': 'JOB1',
              'restaurant': 'Steers',
              'currency': 'MWK',
              'amount_minor': 1350000,
              'declared_minor': 1300000,
              'delivered_at': '2026-12-27T08:31:29Z',
            },
          ],
          'may_take_cash_orders': false,
        },
      }),
      'GET admin/rider-cases/CASE1': {
        'data': riderCase('approved', amount: -20000),
      },
      'POST admin/riders/RID1/suspend': <String, dynamic>{},
    });
    await tap(tester, find.text('Chikondi'));
    expect(find.text('MWK 9,000'), findsOneWidget);
    expect(find.textContaining('no more cash orders'), findsOneWidget);
    expect(find.textContaining('the rider said MWK 13,000'), findsOneWidget);
    await tap(tester, find.text('− MWK 200'));
    expect(find.text('Correction of pay'), findsOneWidget);
    await tap(tester, find.text('Back'));
    await tap(tester, find.text('Suspend'));
    await tester.enterText(find.byType(TextFormField).last, 'Unsafe riding');
    await tap(tester, submit('Suspend'));
    expect(all(api, 'POST admin/riders/RID1/suspend'),
        [{'reason': 'Unsafe riding'}]);
  });

  testWidgets('each stage of a delivery offers only what is possible',
      (tester) async {
    const query = 'GET admin/deliveries?state=active&per_page=25&page=1';
    const one = 'GET admin/deliveries/JOB1';
    final api = await open(tester, 'Deliveries', {
      query: list([delivery('to_restaurant')]),
      one: {'data': delivery('to_restaurant')},
      'POST admin/deliveries/JOB1/unassign': <String, dynamic>{},
      'GET admin/deliveries/JOB1/position': {
        'data': {
          'latitude': -13.95,
          'longitude': 33.77,
          'measured_at': '2026-12-27T08:01:52Z',
          'age_seconds': 125,
          'is_current': true,
        },
      },
      'POST admin/deliveries/JOB1/contact': {
        'data': {
          'customer_name': 'Thoko Banda',
          'phone': '+265991234567',
          'address': {
            'line': 'House 4',
            'landmark': null,
            'area': 'Area 10',
            'city': 'Lilongwe',
          },
        },
      },
    });
    await tap(tester, find.text('Steers, City Centre'));
    expect(find.text('Moved faster than anyone rides, 190 km/h'),
        findsOneWidget);
    expect(find.text('1.6 km in a straight line'), findsOneWidget);
    expect(find.text('Stop the delivery'), findsNothing);
    expect(find.text('Close the return'), findsNothing);

    await tap(tester, find.text('See where they are'));
    expect(find.text('2 min ago'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    // The customer's details are never fetched without a reason.
    await tap(tester, find.text('Customer’s details'));
    await tap(tester, submit('Show them'));
    expect(all(api, 'POST admin/deliveries/JOB1/contact'), isEmpty);
    await tester.enterText(
        find.byType(TextFormField).last, 'Rider can’t find the house');
    await tap(tester, submit('Show them'));
    expect(find.text('House 4, Area 10, Lilongwe'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    api.replies[one] = {'data': delivery('in_transit')};
    await tap(tester, find.text('Take it from the rider'));
    await tester.enterText(find.byType(TextFormField).last, 'Flat tyre');
    await tap(tester, submit('Take it away'));
    expect(all(api, 'POST admin/deliveries/JOB1/unassign'),
        [{'reason': 'Flat tyre'}]);
    expect(find.text('Stop the delivery'), findsOneWidget);
    expect(find.text('Take it from the rider'), findsNothing);

    // The restaurant answers first.
    api.replies[one] = {'data': delivery('returning')};
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
    expect(find.text('Close the return'), findsNothing);
    api.replies[one] = {
      'data': delivery('returning', order: 'delivery_failed'),
    };
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
    expect(find.text('Close the return'), findsOneWidget);
  });

  testWidgets('a delivery alert opens what it is about', (tester) async {
    const query = 'GET admin/delivery-alerts?per_page=25&page=1';
    final api = await open(tester, 'Delivery alerts', {
      query: list([
        {
          'id': 9,
          'kind': 'rider_silent_while_carrying',
          'urgency': 'normal',
          'rider_reference': 'RID1',
          'delivery_reference': 'JOB1',
          'restaurant': {'id': 4, 'name': 'Steers'},
          'occurrences': 1,
          'raised_at': '2026-12-27T08:01:25Z',
          'last_raised_at': '2026-12-27T08:01:25Z',
          'taken_by': null,
          'taken_at': null,
          'resolved_at': null,
        },
      ]),
      'GET admin/deliveries/JOB1': {'data': delivery('in_transit')},
      'POST admin/delivery-alerts/9/take': <String, dynamic>{},
    });
    expect(find.text('A rider with food has gone quiet'), findsOneWidget);
    await tap(tester, find.text('Take'));
    expect(all(api, 'POST admin/delivery-alerts/9/take'), hasLength(1));
    await tap(tester, find.text('Open').last);
    expect(find.text('Stop the delivery'), findsOneWidget);
  });

  testWidgets('money is proposed by one person and approved as they saw it',
      (tester) async {
    const query = 'GET admin/rider-cases?status=open&per_page=25&page=1';
    const one = 'GET admin/rider-cases/CASE1';
    final api = await open(tester, 'Rider cases', {
      query: list([riderCase('open')]),
      one: {'data': riderCase('open')},
      'POST admin/rider-cases/CASE1/propose': <String, dynamic>{},
      'POST admin/rider-cases/CASE1/approve': <String, dynamic>{},
    });
    await tap(tester, find.text('Correction of pay'));
    api.replies[one] = {'data': riderCase('proposed', amount: -25000)};
    await tap(tester, find.text('Propose an amount'));
    await tap(tester, find.text('Add to what the rider earned'));
    await tap(tester, find.text('Take from what the rider earned').last);
    await tester.enterText(input('Amount (MWK)'), '250');
    await tester.enterText(input('Reason'), 'Paid twice');
    await tap(tester, submit('Propose'));
    expect(all(api, 'POST admin/rider-cases/CASE1/propose'),
        [{'amount_minor': -25000, 'reason': 'Paid twice'}]);

    await tap(tester, find.text('Approve − MWK 250'));
    await tap(tester, find.text('Approve').last);
    expect(all(api, 'POST admin/rider-cases/CASE1/approve'),
        [{'amount_minor': -25000}]);
  });

  testWidgets('a pay rule follows the one that was seen', (tester) async {
    const publish = 'POST admin/rider-pay-policies';
    final api = await open(tester, 'Rider pay', {
      publish: <String, dynamic>{},
    });
    expect(find.textContaining('There is no pay rule yet'), findsOneWidget);
    await tap(tester, find.text('New rule'));
    await tester.enterText(input('Least they earn for a delivery (MWK)'), '1500');
    await tester.enterText(input('Distance included, in metres'), '3000');
    await tester.enterText(input('For every kilometre after that (MWK)'), '300');
    await tester.enterText(input('Why it changes'), 'First rule');
    await tap(tester, submit('Publish'));
    expect(all(api, publish), [
      {
        'currency': 'MWK',
        'minimum_minor': 150000,
        'included_distance_m': 3000,
        'per_km_minor': 30000,
        'note': 'First rule',
        'effective_from': null,
        'expected_reference': null,
      },
    ]);
  });
}
