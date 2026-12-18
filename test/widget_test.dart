import 'package:duma_desktop/features/hub/hub_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';
import 'support/restaurant_fixtures.dart';

void main() {
  testWidgets('overview shows real counts, no invented figures',
      (tester) async {
    await pumpHub(tester);
    expect(find.text('Today at a glance'), findsOneWidget);
    // testNow is Friday 18 December 2026.
    expect(find.text('Friday 18 December'), findsOneWidget);
    expect(textOf(tester, 'page-subtitle'), 'Mphika Kitchen · Owner · Area 47');
    expect(find.text('1 active'), findsOneWidget);
    expect(find.text('1 published'), findsOneWidget);
    expect(find.text('1 invitations pending'), findsOneWidget);
    expect(find.text('Orders are coming soon'), findsOneWidget);
    expect(find.byKey(const ValueKey('overview-current-branch')),
        findsOneWidget);
    expect(find.textContaining('MWK 842k'), findsNothing);
    expect(find.text('SW-2841'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sidebar shows the signed-in user, restaurant and branch',
      (tester) async {
    await pumpHub(tester);
    expect(find.text('Chikondi Banda'), findsOneWidget);
    expect(find.text('chikondi@example.test'), findsOneWidget);
    expect(find.text('CB'), findsOneWidget);
    expect(textOf(tester, 'workspace-name'), 'Mphika Kitchen');
    expect(find.text('Restaurant · Owner'), findsOneWidget);
    expect(textOf(tester, 'branch-name'), 'Area 47');
  });

  testWidgets('Duma branding, no SWIVT wordmark', (tester) async {
    await pumpHub(tester);
    expect(find.text('Duma'), findsOneWidget);
    expect(find.text('SWIVT'), findsNothing);
  });

  testWidgets('an account with no restaurant says so', (tester) async {
    await pumpHub(tester, api: restaurantApi(restaurants: []));
    expect(find.text('You are not part of a restaurant yet'), findsOneWidget);
    expect(textOf(tester, 'workspace-name'), 'No restaurant yet');
    // Only sections that need no membership are offered.
    expect(find.byKey(const ValueKey(HubSection.overview)), findsOneWidget);
    expect(find.byKey(const ValueKey(HubSection.settings)), findsOneWidget);
    expect(find.byKey(const ValueKey(HubSection.menu)), findsNothing);
    expect(find.byKey(const ValueKey(HubSection.team)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every offered section opens without layout errors',
      (tester) async {
    await pumpHub(tester);
    for (final s in HubSection.values) {
      await tester.tap(find.byKey(ValueKey(s)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: s.name);
      if (s != HubSection.overview) {
        expect(textOf(tester, 'page-title'), s.label, reason: s.name);
        expect(textOf(tester, 'page-subtitle'), s.subtitle, reason: s.name);
      }
    }
    expect(find.text('Restaurant details'), findsOneWidget);
    expect(find.text('Malawian'), findsOneWidget);
  });

  testWidgets('menu lists real items with prices and filters by status',
      (tester) async {
    await pumpHub(tester);
    await tester.tap(find.byKey(const ValueKey(HubSection.menu)));
    await tester.pumpAndSettle();
    expect(find.text('Nsima and chambo'), findsOneWidget);
    expect(find.text('MWK 12,500'), findsOneWidget);
    expect(find.text('MWK 9,800.50'), findsOneWidget);
    expect(find.text('Page 1 of 1 · 2 items'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('menu-filter-Draft')));
    await tester.pumpAndSettle();
    expect(find.text('Nsima and chambo'), findsNothing);
    expect(find.text('Goat stew'), findsOneWidget);
  });

  testWidgets('team lists members and pending invitations', (tester) async {
    await pumpHub(tester);
    await tester.tap(find.byKey(const ValueKey(HubSection.team)));
    await tester.pumpAndSettle();
    expect(find.text('Chikondi Banda (you)'), findsOneWidget);
    expect(find.text('kondwani@example.test'), findsOneWidget);
    expect(find.text('Cashier'), findsOneWidget);
  });

  testWidgets('a failed load offers a retry', (tester) async {
    final api = restaurantApi();
    var fail = true;
    final ok = api.routes['GET restaurants/3/branches']!;
    api.on('GET restaurants/3/branches',
        (r) => fail ? FakeReply.json(500, {'message': 'x'}) : ok(r));
    await pumpHub(tester, api: api);
    await tester.tap(find.byKey(const ValueKey(HubSection.branches)));
    await tester.pumpAndSettle();
    expect(find.text('Could not load this'), findsOneWidget);
    expect(textOf(tester, 'branch-name'), 'Could not load branches');
    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('City Centre'), findsWidgets);
    expect(textOf(tester, 'branch-name'), 'Area 47');
  });
}
