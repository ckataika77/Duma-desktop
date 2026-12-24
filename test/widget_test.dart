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

  testWidgets('every sidebar section opens without layout errors',
      (tester) async {
    await pumpHub(tester);
    await tester.pumpAndSettle();
    const sections = {
      'Orders': 'Add a branch first. Its orders will show here.',
      'Menu': 'Menu items',
      'Analytics': 'Analytics aren’t available yet',
      'Payouts': 'Payouts aren’t available yet',
      'Team': 'Your team',
      'Restaurants': 'Basil & Bloom',
      'Branches': 'Your branches',
      'Promotions': 'Promotions aren’t available yet',
      'Reviews': 'Reviews aren’t available yet',
      'Payments': 'No payments in these days.',
      'Refunds': 'No refunds to decide.',
      'Overview': 'Today at Basil & Bloom',
    };
    for (final MapEntry(key: section, value: text) in sections.entries) {
      await tester.tap(find.byKey(ValueKey('nav-$section')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: section);
      expect(find.text(text), findsWidgets, reason: section);
    }
    await tester.tap(find.byKey(const ValueKey('nav-Settings')));
    await tester.pumpAndSettle();
    expect(find.text('Signed-in devices'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tab-Account')));
    await tester.pumpAndSettle();
    expect(find.text('thandi@example.com'), findsNWidgets(2));
  });
}
