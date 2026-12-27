import 'package:duma_desktop/data/api.dart';
import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/main.dart';
import 'package:duma_desktop/widgets/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const _charge = 'CHARGE00000000000000000001';

const _again = ApiException(
    403, 'Confirm your password and authenticator code first.',
    code: 'strong_authentication_required');

Json list(List<Json> all) => {
      'data': all,
      'meta': {'last_page': 1, 'total': all.length},
    };

Json payment(String status, {String timing = 'unverified'}) => {
      'reference': 'PAY1',
      'status': status,
      'close_reason': null,
      'amount_minor': 1130000,
      'window_started_at': '2026-12-20T08:00:00Z',
      'expires_at': '2026-12-20T08:15:00Z',
      'closable_at': '2026-12-21T08:15:00Z',
      'order': {'reference': 'ORD1', 'status': 'awaiting_payment'},
      'charges': [
        {
          'reference': _charge,
          'provider': 'fake',
          'provider_mode': 'test',
          'provider_reference': 'P-1',
          'network': 'airtel_money',
          'phone_last4': '4567',
          'amount_minor': 1130000,
          'status': 'succeeded',
          'applied_as': null,
          'timing': timing,
          'timing_problem': null,
          'provider_time': null,
          'paid_at': null,
          'failure_code': null,
          'created_at': '2026-12-20T08:01:00Z',
        },
      ],
      'reviews': <Object>[],
      'history': <Object>[],
    };

Json suspense(String status, {List<Json> decisions = const []}) => {
      'reference': 'SUS1',
      'kind': 'unmatched',
      'status': status,
      'amount_minor': 500000,
      'provider': 'fake',
      'provider_reference': 'P-9',
      'found_at': '2026-12-20T08:00:00Z',
      'resolved_at': null,
      'charge': null,
      'decisions': decisions,
      'returns': <Object>[],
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

  /// For when a form still turns its spinner behind the password dialog.
  Future<void> tapBusy(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Finder input(String label) => find.descendant(
      of: find.widgetWithText(SwivtInput, label),
      matching: find.byType(TextFormField));
  Finder submit(String label) => find.widgetWithText(FormSubmit, label);
  List<Object?> all(FakeApi api, String key) =>
      [for (final s in api.sent) if (s.$1 == key) s.$2];

  testWidgets('a money decision asks for a password and code, then goes on',
      (tester) async {
    const review = 'POST admin/payments/PAY1/reviews';
    final api = await open(tester, 'Payments', {
      'GET admin/payments?status=verifying&per_page=25&page=1':
          list([payment('verifying')]),
      'GET admin/payments/PAY1': {'data': payment('verifying')},
      review: _again,
      'POST admin/administrators/step-up':
          const ApiException(422, 'The code is incorrect or was already used.'),
    });
    await tap(tester, find.text('MWK 11,300'));
    expect(find.text('Close the order'), findsOneWidget);
    await tap(tester, find.text('Confirm the time of payment'));
    await tester.enterText(
        input('Time of payment, in this computer’s time'), '2026-02-31 08:05');
    await tester.enterText(input('What you found, and where'), 'Portal');
    await tester.enterText(input('Reason'), 'In time');
    await tap(tester, submit('Confirm the time'));
    expect(find.textContaining('Enter a date and time'), findsOneWidget);
    await tester.enterText(input('Time of payment, in this computer’s time'),
        '2026-12-20 08:05:00');
    await tapBusy(tester, submit('Confirm the time'));

    expect(find.text('Confirm it’s you'), findsOneWidget);
    await tester.enterText(input('Your password'), 'secret123');
    await tester.enterText(input('Code from your app'), '123456');
    await tapBusy(tester, submit('Confirm'));
    expect(find.text('The code is incorrect or was already used.'),
        findsOneWidget);
    api.replies['POST admin/administrators/step-up'] = <String, dynamic>{};
    api.replies[review] = <String, dynamic>{};
    await tapBusy(tester, submit('Confirm'));
    await tester.pumpAndSettle();
    expect(find.byType(FormSubmit), findsNothing);
    final sent = all(api, review);
    expect(sent, hasLength(2));
    expect(sent.last, {
      'decision': 'confirm_time',
      'charge_reference': _charge,
      'paid_at': isA<String>().having((s) => s.endsWith('Z'), 'UTC', isTrue),
      'evidence': 'Portal',
      'reason': 'In time',
    });
  });

  testWidgets('giving up the password step keeps the form and sends nothing',
      (tester) async {
    const review = 'POST admin/payments/PAY1/reviews';
    final api = await open(tester, 'Payments', {
      'GET admin/payments?status=verifying&per_page=25&page=1':
          list([payment('verifying')]),
      'GET admin/payments/PAY1': {'data': payment('verifying')},
      review: _again,
    });
    await tap(tester, find.text('MWK 11,300'));
    await tap(tester, find.text('Keep waiting'));
    await tester.enterText(input('What you found, and where'), 'Portal');
    await tester.enterText(input('Reason'), 'Slow');
    await tapBusy(tester, submit('Keep waiting'));
    await tapBusy(tester, find.byTooltip('Close').last);
    await tester.pumpAndSettle();
    expect(all(api, review), hasLength(1));
    expect(find.text('Slow'), findsOneWidget);
    expect(find.textContaining('Confirm your password'), findsOneWidget);
  });

  testWidgets('unmatched money is proposed, then answered', (tester) async {
    final api = await open(tester, 'Unmatched money', {
      'GET admin/suspense-items?per_page=25&page=1': list([suspense('open')]),
      'GET admin/suspense-items/SUS1': {'data': suspense('open')},
      'POST admin/suspense-items/SUS1/decisions': <String, dynamic>{},
      'POST admin/suspense-items/SUS1/decisions/5/answer': <String, dynamic>{},
    });
    await tap(tester, find.text('MWK 5,000'));
    await tap(tester, find.text('Decide'));
    // Nobody was charged, so there is no number to have checked.
    expect(find.textContaining('customer’s number'), findsNothing);
    await tap(tester, find.text('Send it back to the payer'));
    expect(find.text('Refund the second payment'), findsNothing);
    await tap(tester, find.text('It belongs to a charge').last);
    await tester.enterText(input('Charge it belongs to'), _charge);
    await tester.enterText(input('What you found, and where'), 'Portal');
    await tester.enterText(input('Reason'), 'Same amount');
    api.replies['GET admin/suspense-items/SUS1'] = {
      'data': suspense('awaiting_second_approval', decisions: [
        {
          'id': 5,
          'action': 'proposed',
          'outcome': 'match_to_charge',
          'charge_reference': _charge,
          'evidence': 'Portal',
          'reason': 'Same amount',
          'administrator': 'Thandi Moyo',
          'decided_at': '2026-12-20T09:00:00Z',
        },
      ]),
    };
    await tap(tester, submit('Send'));
    expect(all(api, 'POST admin/suspense-items/SUS1/decisions').single, {
      'outcome': 'match_to_charge',
      'charge_reference': _charge,
      'evidence': 'Portal',
      'reason': 'Same amount',
    });
    await tap(tester, find.text('Turn down'));
    await tester.enterText(input('What you found, and where'), 'Portal');
    await tester.enterText(input('Reason'), 'Not the same');
    await tap(tester, submit('Turn down'));
    expect(
        all(api, 'POST admin/suspense-items/SUS1/decisions/5/answer').single,
        {'evidence': 'Portal', 'reason': 'Not the same', 'approve': false});
  });

  testWidgets('a refund sent by hand is recorded and checked', (tester) async {
    Json refund(String status) => list([
          {
            'reference': 'REF1',
            'status': status,
            'method': 'manual',
            'reason': 'order_rejected',
            'amount_minor': 1130000,
            'is_excess': false,
            'order_reference': 'ORD1',
            'recipient_last4': '4567',
            'provider_reference': null,
            'created_at': '2026-12-20T08:00:00Z',
          },
        ]);
    final api = await open(tester, 'Refunds', {
      'GET admin/refunds?status=created&per_page=25&page=1': refund('created'),
      'GET admin/refunds?status=processing&per_page=25&page=1':
          refund('processing'),
      'POST admin/refunds/REF1/recipient': {
        'data': {'phone': '+265991234567'},
      },
      'POST admin/refunds/REF1/sent': <String, dynamic>{},
      'POST admin/refunds/REF1/check': <String, dynamic>{},
    });
    await tap(tester, find.text('Money going back'));
    await tap(tester, find.text('Show number'));
    expect(find.text('+265991234567'), findsOneWidget);
    await tap(tester, find.byTooltip('Close'));
    await tap(tester, find.text('I sent it'));
    await tester.enterText(input('Reference of the transfer'), 'TX 1');
    await tap(tester, submit('Record'));
    expect(find.textContaining('Use letters, digits'), findsOneWidget);
    await tester.enterText(input('Reference of the transfer'), 'TX-1');
    await tap(tester, submit('Record'));
    expect(all(api, 'POST admin/refunds/REF1/sent').single,
        {'transfer_reference': 'TX-1'});
    await tap(tester, find.byKey(const ValueKey('tab-On its way')));
    await tap(tester, find.text('Not there'));
    await tap(tester, find.text('It isn’t there'));
    expect(
        all(api, 'POST admin/refunds/REF1/check').single, {'found': false});
  });

  testWidgets('a second person answers a proposed refund', (tester) async {
    final proposed = {
      'id': 4,
      'kind': 'dispute',
      'status': 'awaiting_second_approval',
      'order': {'reference': 'ORD1', 'status': 'delivery_failed'},
      'payment_reference': 'PAY1',
      'charged_minor': 1130000,
      'refundable_minor': 1130000,
      'amount_minor': null,
      'opening_reason': 'I was home',
      'created_at': '2026-12-20T08:00:00Z',
      'decisions': [
        {
          'id': 6,
          'action': 'proposed',
          'amount_minor': 500000,
          'reason': 'Half',
          'by': 'administrator',
          'name': 'Mphatso',
          'decided_at': '2026-12-20T09:00:00Z',
        },
      ],
    };
    final api = await open(tester, 'Refunds', {
      'GET admin/refund-cases?status=awaiting_second_approval&per_page=25&page=1':
          list([proposed]),
      'GET admin/refund-cases/4': {'data': proposed},
      'POST admin/refund-cases/4/decisions/6/answer': const ApiException(
          403, 'Another verified administrator must answer this proposal.'),
    });
    await tap(tester, find.byKey(const ValueKey('tab-Second person')));
    await tap(tester, find.text('Customer’s dispute'));
    await tap(tester, find.text('Approve MWK 5,000'));
    await tap(tester, submit('Approve'));
    expect(all(api, 'POST admin/refund-cases/4/decisions/6/answer').single,
        {'approve': true, 'reason': null});
    expect(
        find.text('Another verified administrator must answer this proposal.'),
        findsOneWidget);
  });

  testWidgets('an administrator sets up the authenticator and verifies another',
      (tester) async {
    final api = await open(tester, 'Administrators', {
      'POST admin/administrators/authenticator': {
        'data': {'secret': 'ABCDEF', 'uri': 'otpauth://x'},
      },
      'POST admin/administrators/authenticator/confirm': <String, dynamic>{},
      'POST admin/administrators': <String, dynamic>{},
    });
    await tap(tester, find.text('Set up my authenticator'));
    await tester.enterText(input('Your password'), 'secret123');
    await tap(tester, submit('Continue'));
    expect(find.text('ABCDEF'), findsOneWidget);
    await tester.enterText(input('Code from your app'), '123456');
    await tap(tester, submit('Finish'));
    expect(
        all(api, 'POST admin/administrators/authenticator/confirm').single,
        {'code': '123456'});

    await tap(tester, find.text('Verify an administrator'));
    await tester.enterText(input('Email of their account'), 'm@example.com');
    await tester.enterText(input('Document number'), 'AB1234');
    await tester.enterText(input('How you checked it'), 'In person');
    await tap(tester, submit('Verify them'));
    expect(all(api, 'POST admin/administrators').single, {
      'email': 'm@example.com',
      'document_type': 'national_id',
      'document_number': 'AB1234',
      'note': 'In person',
    });
  });

  testWidgets('alerts open what they are about', (tester) async {
    Json alert(int id, {String? payment, String? money}) => {
          'id': id,
          'kind': money == null ? 'payment_unresolved' : 'money_unmatched',
          'urgency': 'urgent',
          'payment_reference': payment,
          'suspense_reference': money,
          'occurrences': 1,
          'raised_at': '2026-12-20T08:00:00Z',
          'last_raised_at': '2026-12-20T08:00:00Z',
        };
    final api = await open(tester, 'Alerts', {
      'GET admin/payment-alerts?per_page=25&page=1':
          list([alert(1, payment: 'PAY1'), alert(2, money: 'SUS1')]),
      'GET admin/payments/PAY1': {'data': payment('paid', timing: 'timely')},
      'GET admin/suspense-items/SUS1': {'data': suspense('open')},
      'POST admin/payment-alerts/1/take': <String, dynamic>{},
    });
    await tap(tester, find.text('Take').first);
    expect(all(api, 'POST admin/payment-alerts/1/take'), hasLength(1));
    await tap(tester, find.text('Open').at(1));
    expect(find.text('Propose a refund'), findsOneWidget);
    await tap(tester, find.text('Back'));
    await tap(tester, find.text('Open').last);
    expect(find.text('Decide'), findsOneWidget);
  });

  testWidgets('reports list balances, differences and compared days',
      (tester) async {
    final api = await open(tester, 'Reports', {
      'GET admin/ledger-balances': {
        'data': [
          {
            'provider_account': 'fake_main',
            'provider_mode': 'test',
            'account': 'customer_funds_held',
            'balance_minor': -1130000,
          },
        ],
      },
      'GET admin/payment-differences?per_page=25&page=1': list([
        {
          'id': 8,
          'kind': 'different_amount',
          'day': '2026-12-20',
          'duma_amount_minor': 100,
          'provider_amount_minor': 200,
          'duma_reference': 'A',
          'provider_reference': 'B',
          'resolved_at': null,
        },
      ]),
      'POST admin/payment-differences/8/explain': <String, dynamic>{},
      // This one puts its page beside the data, not in `meta`.
      'GET admin/payment-reconciliations?per_page=25&page=1': {
        'current_page': 1,
        'last_page': 3,
        'data': [
          {
            'account': 'fake_main',
            'day': '2026-12-20',
            'status': 'compared',
            'matched': 4,
            'open_differences': 0,
            'compared_at': '2026-12-21T01:00:00Z',
          },
        ],
      },
    });
    Finder tab(String name) => find.byKey(ValueKey('tab-$name'));
    await tap(tester, tab('Balances'));
    expect(find.text('−MWK 11,300'), findsOneWidget);
    await tap(tester, tab('Differences'));
    await tap(tester, find.text('Explain'));
    await tester.enterText(input('Explanation'), 'Rounding');
    await tap(tester, submit('Close it'));
    expect(all(api, 'POST admin/payment-differences/8/explain').single,
        {'explanation': 'Rounding'});
    await tap(tester, tab('Days compared'));
    expect(find.text('Page 1 of 3'), findsOneWidget);
  });
}
