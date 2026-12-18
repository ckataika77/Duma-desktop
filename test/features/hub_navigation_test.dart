import 'package:duma_desktop/core/storage/workspace_selection_store.dart';
import 'package:duma_desktop/features/hub/hub_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/restaurant_fixtures.dart';

Set<HubSection> offeredIn(WidgetTester tester) => {
      for (final s in HubSection.values)
        if (find.byKey(ValueKey(s)).evaluate().isNotEmpty) s,
    };

Future<void> pickBranch(WidgetTester tester, int id) async {
  await tester.tap(find.byKey(const ValueKey('branch-picker')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('branch-option-$id')).last);
  await tester.pumpAndSettle();
}

void main() {
  group('role-aware navigation', () {
    testWidgets('owner is offered every section', (tester) async {
      await pumpHub(tester);
      expect(offeredIn(tester), HubSection.values.toSet());
    });

    testWidgets('manager: no finance sections', (tester) async {
      await pumpHub(tester,
          api: restaurantApi(restaurants: [restaurantJson(role: 'manager')]));
      final offered = offeredIn(tester);
      expect(offered, containsAll([HubSection.team, HubSection.menu]));
      expect(offered,
          isNot(anyElement(isIn([HubSection.payouts, HubSection.analytics]))));
    });

    testWidgets('cashier: orders, no team or promotions', (tester) async {
      final api =
          restaurantApi(restaurants: [restaurantJson(role: 'cashier')]);
      await pumpHub(tester, api: api);
      final offered = offeredIn(tester);
      expect(offered, contains(HubSection.orders));
      expect(offered, isNot(contains(HubSection.team)));
      expect(offered, isNot(contains(HubSection.promotions)));
      expect(offered, isNot(contains(HubSection.payouts)));
      // The overview does not ask for the team, so no 403 is provoked.
      expect(api.sent('GET restaurants/3/members'), isEmpty);
      expect(find.text('Not visible to your role'), findsOneWidget);
    });

    testWidgets('dispatcher: overview, orders, menu, reviews, branches, settings',
        (tester) async {
      await pumpHub(tester,
          api: restaurantApi(
              restaurants: [restaurantJson(role: 'dispatcher')]));
      expect(offeredIn(tester), {
        HubSection.overview,
        HubSection.orders,
        HubSection.menu,
        HubSection.reviews,
        HubSection.branches,
        HubSection.settings,
      });
    });

    testWidgets('an unknown role only gets view-level sections',
        (tester) async {
      await pumpHub(tester,
          api: restaurantApi(restaurants: [restaurantJson(role: 'auditor')]));
      final offered = offeredIn(tester);
      expect(offered, isNot(contains(HubSection.orders)));
      expect(offered, isNot(contains(HubSection.team)));
      expect(offered, contains(HubSection.menu));
    });

    testWidgets('backend abilities, when sent, win over the role hint',
        (tester) async {
      await pumpHub(tester,
          api: restaurantApi(restaurants: [
            restaurantJson(
                role: 'owner', abilities: ['view', 'manage_menu']),
          ]));
      final offered = offeredIn(tester);
      expect(offered, contains(HubSection.promotions));
      expect(offered, isNot(contains(HubSection.team)));
      expect(offered, isNot(contains(HubSection.payouts)));
    });

    testWidgets(
        'switching to a restaurant with a narrower role leaves a hidden '
        'section for Overview', (tester) async {
      await pumpHub(tester,
          api: restaurantApi(restaurants: [
            restaurantJson(id: 3, name: 'Mphika Kitchen'),
            restaurantJson(id: 4, name: 'Zomba Grill', role: 'kitchen'),
          ], branches: {
            4: [branchJson(41, 'Zomba', restaurantId: 4)],
          }));
      await tester.tap(find.byKey(const ValueKey(HubSection.team)));
      await tester.pumpAndSettle();
      expect(textOf(tester, 'page-title'), 'Team');

      await tester.tap(find.byKey(const ValueKey('restaurant-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('restaurant-option-4')).last);
      await tester.pumpAndSettle();

      expect(textOf(tester, 'workspace-name'), 'Zomba Grill');
      expect(textOf(tester, 'page-title'), 'Today at a glance');
      expect(find.byKey(const ValueKey(HubSection.team)), findsNothing);
      expect(textOf(tester, 'branch-name'), 'Zomba');
    });
  });

  group('branch selection', () {
    testWidgets('defaults to the first active branch', (tester) async {
      await pumpHub(tester,
          api: restaurantApi(branches: {
            3: [
              branchJson(30, 'Old Town', active: false),
              branchJson(31, 'Area 47'),
            ]
          }));
      expect(textOf(tester, 'branch-name'), 'Area 47');
    });

    testWidgets('one branch: shown, no switcher', (tester) async {
      await pumpHub(tester,
          api: restaurantApi(branches: {3: [branchJson(31, 'Area 47')]}));
      expect(textOf(tester, 'branch-name'), 'Area 47');
      expect(find.byKey(const ValueKey('branch-picker')), findsNothing);
    });

    testWidgets('no branches: says so and branch pages show an empty state',
        (tester) async {
      await pumpHub(tester, api: restaurantApi(branches: {3: []}));
      expect(textOf(tester, 'branch-name'), 'No accessible branch');
      await tester.tap(find.byKey(const ValueKey(HubSection.branches)));
      await tester.pumpAndSettle();
      expect(find.text('No branches you can work at'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('switching updates sidebar, header and pages, and persists',
        (tester) async {
      final store = MemoryWorkspaceSelectionStore();
      await pumpHub(tester,
          selectionStore: store,
          api: restaurantApi(branches: {
            3: [branchJson(31, 'Area 47'), branchJson(33, 'Old Town')],
          }));
      expect(textOf(tester, 'branch-name'), 'Area 47');

      await pickBranch(tester, 33);
      expect(textOf(tester, 'branch-name'), 'Old Town');
      expect(textOf(tester, 'page-subtitle'), 'Mphika Kitchen · Owner · Old Town');
      expect(store.saved[7]!.branchIds, {3: 33});

      await tester.tap(find.byKey(const ValueKey(HubSection.branches)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('branch-selected-33')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('branch-select-31')));
      await tester.pumpAndSettle();
      expect(textOf(tester, 'branch-name'), 'Area 47');
      expect(find.text('Now working at Area 47'), findsOneWidget);
      expect(store.saved[7]!.branchIds, {3: 31});
    });

    testWidgets('a remembered branch is restored', (tester) async {
      final store = MemoryWorkspaceSelectionStore()
        ..saved[7] = const WorkspaceSelection(branchIds: {3: 33});
      await pumpHub(tester,
          selectionStore: store,
          api: restaurantApi(branches: {
            3: [branchJson(31, 'Area 47'), branchJson(33, 'Old Town')],
          }));
      expect(textOf(tester, 'branch-name'), 'Old Town');
    });

    testWidgets('a remembered branch that is no longer accessible is ignored',
        (tester) async {
      final store = MemoryWorkspaceSelectionStore()
        ..saved[7] = const WorkspaceSelection(restaurantId: 99, branchIds: {
          3: 999,
        });
      await pumpHub(tester, selectionStore: store);
      expect(textOf(tester, 'workspace-name'), 'Mphika Kitchen');
      expect(textOf(tester, 'branch-name'), 'Area 47');
    });

    testWidgets('another account\'s selection is never applied',
        (tester) async {
      final store = MemoryWorkspaceSelectionStore()
        ..saved[8] = const WorkspaceSelection(branchIds: {3: 33});
      await pumpHub(tester,
          selectionStore: store,
          api: restaurantApi(branches: {
            3: [branchJson(31, 'Area 47'), branchJson(33, 'Old Town')],
          }));
      expect(textOf(tester, 'branch-name'), 'Area 47');
    });

    testWidgets('a branch-scoped member only sees their branches',
        (tester) async {
      await pumpHub(tester,
          api: restaurantApi(
            restaurants: [
              restaurantJson(role: 'cashier', branchIds: [33])
            ],
            // Even if the API returned more, the membership scope narrows it.
            branches: {
              3: [branchJson(31, 'Area 47'), branchJson(33, 'Old Town')],
            },
          ));
      expect(textOf(tester, 'branch-name'), 'Old Town');
      expect(find.byKey(const ValueKey('branch-picker')), findsNothing);
      await tester.tap(find.byKey(const ValueKey(HubSection.branches)));
      await tester.pumpAndSettle();
      expect(find.text('Area 47'), findsNothing);
    });

    testWidgets('branches reload per restaurant; no branch leaks across',
        (tester) async {
      final api = restaurantApi(restaurants: [
        restaurantJson(id: 3, name: 'Mphika Kitchen'),
        restaurantJson(id: 4, name: 'Zomba Grill'),
      ], branches: {
        3: [branchJson(31, 'Area 47'), branchJson(33, 'Old Town')],
        4: [branchJson(41, 'Zomba', restaurantId: 4)],
      });
      await pumpHub(tester, api: api);
      await pickBranch(tester, 33);

      await tester.tap(find.byKey(const ValueKey('restaurant-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('restaurant-option-4')).last);
      await tester.pumpAndSettle();
      expect(textOf(tester, 'branch-name'), 'Zomba');
      expect(api.sent('GET restaurants/4/branches'), hasLength(1));
      await tester.tap(find.byKey(const ValueKey(HubSection.branches)));
      await tester.pumpAndSettle();
      expect(find.text('Old Town'), findsNothing);

      // Back to the first restaurant: its own choice is remembered.
      await tester.tap(find.byKey(const ValueKey('restaurant-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('restaurant-option-3')).last);
      await tester.pumpAndSettle();
      expect(textOf(tester, 'branch-name'), 'Old Town');
    });
  });
}
