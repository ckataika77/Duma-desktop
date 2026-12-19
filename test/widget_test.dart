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

  testWidgets('overview renders', (tester) async {
    await pumpHub(tester);
    expect(find.text('Today at Basil & Bloom'), findsOneWidget);
    expect(find.text('Order activity'), findsOneWidget);
    expect(find.text('In the kitchen now'), findsOneWidget);
    expect(find.text('SW-2841'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('activity chart switches period', (tester) async {
    await pumpHub(tester);
    expect(find.text('Orders per day, last 7 days'), findsOneWidget);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Orders per hour, 8 AM to now'), findsOneWidget);
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(find.text('Orders per week, June so far'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every sidebar section opens without layout errors',
      (tester) async {
    await pumpHub(tester);
    const sections = [
      'Orders',
      'Menu',
      'Analytics',
      'Payouts',
      'Team',
      'Restaurants',
      'Branches',
      'Promotions',
      'Reviews',
      'Reports',
    ];
    for (final s in sections) {
      await tester.tap(find.byKey(ValueKey('nav-$s')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: s);
      expect(
          find.text('Manage ${s.toLowerCase()} across your restaurant workspace'),
          findsOneWidget,
          reason: s);
    }
    await tester.tap(find.byKey(const ValueKey('nav-Settings')));
    await tester.pumpAndSettle();
    expect(find.text('Signed-in devices'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tab-Account')));
    await tester.pumpAndSettle();
    expect(find.text('thandi@example.com'), findsNWidgets(2));
  });

  testWidgets('orders table filters and opens the record dialog',
      (tester) async {
    await pumpHub(tester);
    await tester.tap(find.byKey(const ValueKey('nav-Orders')));
    await tester.pumpAndSettle();
    expect(find.text('#SW-2838'), findsOneWidget);
    await tester.tap(find.text('Pending'));
    await tester.pumpAndSettle();
    expect(find.text('#SW-2838'), findsNothing);
    expect(find.text('#SW-2841'), findsOneWidget);
    await tester.tap(find.text('#SW-2841'));
    await tester.pumpAndSettle();
    expect(find.text('Details · #SW-2841'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
