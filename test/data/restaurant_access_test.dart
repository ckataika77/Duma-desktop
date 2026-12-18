import 'package:duma_desktop/data/models/restaurant.dart';
import 'package:duma_desktop/features/hub/hub_section.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('role hints match RestaurantRole::ABILITIES', () {
    final owner = RestaurantAccess.resolve(role: 'owner');
    expect(owner.source, AbilitySource.roleHint);
    expect(owner.abilities, RestaurantAbility.values.toSet());

    final kitchen = RestaurantAccess.resolve(role: 'kitchen');
    expect(kitchen.abilities, {
      RestaurantAbility.view,
      RestaurantAbility.prepareOrders,
      RestaurantAbility.manageMenuAvailability,
    });
    expect(RestaurantAccess.resolve(role: 'manager')
        .can(RestaurantAbility.viewFinance), isFalse);
  });

  test('unknown roles get view only', () {
    expect(RestaurantAccess.resolve(role: 'auditor').abilities,
        {RestaurantAbility.view});
  });

  test('backend abilities win and unknown names are ignored', () {
    final access = RestaurantAccess.resolve(
        role: 'owner', apiAbilities: ['view', 'manage_menu', 'fly']);
    expect(access.source, AbilitySource.backend);
    expect(access.abilities,
        {RestaurantAbility.view, RestaurantAbility.manageMenu});
  });

  test('membership parses abilities and branch scope', () {
    final m = Membership.fromJson({
      'id': 1,
      'role': 'cashier',
      'branch_ids': [4, 5],
    });
    expect(m.access.source, AbilitySource.roleHint);
    expect(m.coversBranch(4), isTrue);
    expect(m.coversBranch(6), isFalse);
    expect(Membership.fromJson({'id': 1, 'role': 'owner', 'branch_ids': []})
        .coversBranch(6), isTrue);
  });

  test('no membership is offered Overview and Settings only', () {
    expect(HubSection.offeredTo(RestaurantAccess.none),
        [HubSection.overview, HubSection.settings]);
  });

  test('every section has a label and a group', () {
    for (final s in HubSection.values) {
      expect(s.label, isNotEmpty);
      expect(s.subtitle.isNotEmpty || s == HubSection.overview, isTrue);
    }
  });
}
