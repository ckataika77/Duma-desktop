import 'package:duma_desktop/core/storage/workspace_selection_store.dart';
import 'package:duma_desktop/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// A `RestaurantResource` body with `my_membership`.
Map<String, dynamic> restaurantJson({
  int id = 3,
  String name = 'Mphika Kitchen',
  String role = 'owner',
  List<int> branchIds = const [],
  List<String>? abilities,
  String? currency = 'MWK',
}) =>
    {
      'id': id,
      'name': name,
      'slug': 'restaurant-$id',
      'phone': '+265991000000',
      'email': 'hello@restaurant$id.test',
      'status': 'active',
      'description': null,
      'logo_url': null,
      'cover_url': null,
      'currency': currency,
      'currency_locked': false,
      'business_structure': null,
      'cuisines': [
        {'id': 1, 'slug': 'malawian', 'name': 'Malawian', 'is_active': true}
      ],
      'my_membership': {
        'id': 100 + id,
        'role': role,
        'branch_ids': branchIds,
        'abilities': ?abilities,
      },
      'created_at': '2026-12-11T08:00:00Z',
    };

/// A `RestaurantBranchResource` body.
Map<String, dynamic> branchJson(int id, String name,
        {int restaurantId = 3, bool active = true, String city = 'Lilongwe'}) =>
    {
      'id': id,
      'restaurant_id': restaurantId,
      'name': name,
      'address': 'Kamuzu Procession Road',
      'latitude': null,
      'longitude': null,
      'phone': null,
      'city': city,
      'timezone': 'Africa/Blantyre',
      'has_coordinates': false,
      'is_active': active,
    };

/// A `MenuItemResource` body with one variant.
Map<String, dynamic> itemJson(int id, String name, String status, int price) =>
    {
      'id': id,
      'category_id': 21,
      'name': name,
      'description': null,
      'allergen_info': null,
      'status': status,
      'position': id,
      'version': 1,
      'image': null,
      'variants': [
        {
          'id': id * 10,
          'name': 'Regular',
          'description': null,
          'price_minor': price,
          'is_default': true,
          'position': 0,
        }
      ],
    };

/// Two branches of restaurant 3: Area 47 (active) and City Centre
/// (inactive).
final defaultBranches = [
  branchJson(31, 'Area 47'),
  branchJson(32, 'City Centre', active: false),
];

/// A signed-in user and their restaurants, with every restaurant endpoint
/// the hub reads. [branches] is keyed by restaurant ID.
FakeApi restaurantApi({
  List<Map<String, dynamic>>? restaurants,
  Map<int, List<Map<String, dynamic>>>? branches,
}) {
  final list = restaurants ?? [restaurantJson()];
  final api = FakeApi({
    'GET me': (_) => FakeReply.json(200, {'data': userJson()}),
    'GET restaurants': (_) => FakeReply.json(200, {'data': list}),
  });
  for (final r in list) {
    final id = r['id'] as int;
    final role = (r['my_membership'] as Map)['role'];
    api
      ..on(
          'GET restaurants/$id/branches',
          (_) => FakeReply.json(200, {
                'data': branches?[id] ?? (id == 3 ? defaultBranches : const []),
              }))
      ..on(
          'GET restaurants/$id/menu/categories',
          (_) => FakeReply.json(200, {
                'data': [
                  {'id': 21, 'name': 'Grills', 'position': 0, 'is_visible': true}
                ]
              }))
      ..on(
          'GET restaurants/$id/menu/items',
          (_) => FakeReply.json(200, {
                'data': [
                  itemJson(1, 'Nsima and chambo', 'published', 1250000),
                  itemJson(2, 'Goat stew', 'draft', 980050),
                ],
                'meta': {'current_page': 1, 'last_page': 1},
              }))
      // Mirrors the backend: only owners and managers may list the team.
      ..on(
          'GET restaurants/$id/members',
          (_) => role == 'owner' || role == 'manager'
              ? FakeReply.json(200, {
                  'data': [
                    {
                      'id': 11,
                      'user': {'id': 7, 'name': 'Chikondi Banda'},
                      'role': role,
                      'status': 'active',
                      'branch_ids': <int>[],
                      'joined_at': '2026-12-11T08:00:00Z',
                    }
                  ]
                })
              : FakeReply.json(
                  403, envelope('forbidden', 'This action is unauthorized.')))
      ..on(
          'GET restaurants/$id/invitations',
          (_) => FakeReply.json(200, {
                'data': [
                  {
                    'id': 5,
                    'channel': 'email',
                    'target': 'kondwani@example.test',
                    'role': 'cashier',
                    'branch_ids': <int>[],
                    'status': 'pending',
                    'expires_at': '2026-12-25T08:00:00Z',
                    'created_at': '2026-12-18T08:00:00Z',
                  }
                ]
              }));
  }
  return api;
}

/// Pumps the app from a restored session (stored token + mocked `GET /me`).
Future<void> pumpHub(
  WidgetTester tester, {
  FakeApi? api,
  WorkspaceSelectionStore? selectionStore,
  List<Override> extraOverrides = const [],
}) async {
  final view = tester.view
    ..physicalSize = const Size(1440, 900)
    ..devicePixelRatio = 1;
  addTearDown(view.reset);
  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
    ...testOverrides(
      api: api ?? restaurantApi(),
      store: MemoryTokenStore(storedToken()),
      selectionStore: selectionStore,
    ),
    ...extraOverrides,
    ],
    child: const SwivtDesktopApp(),
  ));
  await tester.pumpAndSettle();
}

/// The text of the widget with [key].
String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data!;
