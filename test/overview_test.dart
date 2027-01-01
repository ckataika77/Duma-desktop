import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/main.dart';
import 'package:duma_desktop/screens/sections/money.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const _orders = 'restaurants/1/branches/7/orders';

Map<String, Object> _count(int n) => {
      'data': <Object>[],
      'meta': {'last_page': 1, 'total': n},
    };

void main() {
  setUp(() {
    clockNow = () => DateTime(2026, 12, 24, 12);
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1440, 1000)
      ..devicePixelRatio = 1;
  });
  tearDown(() => clockNow = DateTime.now);

  Future<FakeApi> open(WidgetTester tester,
      {String role = 'owner', int fresh = 0, Object? summary}) async {
    final api = FakeApi({
      'GET restaurants': {
        'data': [restaurant(1, 'Basil & Bloom', role: role)],
      },
      'GET restaurants/1/branches': {
        'data': [branch],
      },
      'GET $_orders?status[]=pending&per_page=1': _count(fresh),
      'GET $_orders?status[]=ready&per_page=1': _count(4),
      'GET restaurants/1/payment-summary?from=2026-12-18&to=2026-12-24':
          ?summary,
    });
    final session = Session(api: api, store: MemoryStore({'token': 't'}));
    await session.restore();
    await tester.pumpWidget(SwivtDesktopApp(session: session));
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('new orders come first and open where they are answered',
      (tester) async {
    await open(tester, fresh: 3);
    expect(find.text('3 new orders waiting'), findsOneWidget);
    await tester.tap(find.text('Answer now'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No new orders. They show here'), findsOneWidget);
  });

  testWidgets('a figure opens its own tab of Orders', (tester) async {
    await open(tester);
    expect(find.text('No new orders waiting'), findsOneWidget);
    expect(find.text('Answer now'), findsNothing);
    await tester.tap(find.text('waiting to leave'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing is waiting to leave.'), findsOneWidget);
  });

  testWidgets('the week of sales puts each day’s money on that day',
      (tester) async {
    await open(tester, summary: {
      'data': {
        'group_by': 'day',
        'payments': [
          {'key': '2026-12-22', 'count': 1, 'amount_minor': 4000000},
          {'key': '2026-12-24', 'count': 2, 'amount_minor': 1250000},
        ],
        'refunds': <Object>[],
        'cash_collected': [
          {'count': 1, 'amount_minor': 900000},
        ],
      },
    });
    expect(find.text('MWK 52,500'), findsOneWidget);
    expect(find.text('and MWK 9,000 recorded in cash'), findsOneWidget);
    double across(String text) => tester.getCenter(find.text(text)).dx;
    expect(across('40,000'), across('Tue'));
    expect(across('12,500'), across('Today'));
  });

  testWidgets('sales are only for those who may see money', (tester) async {
    final api = await open(tester, role: 'kitchen');
    expect(find.textContaining('Paid online'), findsNothing);
    expect(api.sent.where((s) => s.$1.contains('payment-summary')), isEmpty);
  });
}
