/// What a restaurant member may do, used only to shape navigation and
/// actions. **Not authorization**: the backend enforces every request
/// (`RestaurantRole::ABILITIES` and policies in swivt-api), and a hidden
/// button is never treated as protection.
library;

/// Backend ability names (`RestaurantRole` constants in swivt-api).
enum RestaurantAbility {
  view('view'),
  updateProfile('update_profile'),
  manageBranches('manage_branches'),
  manageStaff('manage_staff'),
  manageMenu('manage_menu'),
  manageMenuAvailability('manage_menu_availability'),
  manageOrders('manage_orders'),
  prepareOrders('prepare_orders'),
  dispatchOrders('dispatch_orders'),
  pauseOrderIntake('pause_order_intake'),
  viewFinance('view_finance');

  const RestaurantAbility(this.apiName);
  final String apiName;

  static RestaurantAbility? fromApi(String name) {
    for (final a in values) {
      if (a.apiName == name) return a;
    }
    return null;
  }
}

/// Where a member's abilities came from.
enum AbilitySource {
  /// `my_membership.abilities` sent by the backend (preferred; not yet
  /// exposed, see the Stage 1 report).
  backend,

  /// Inferred from `my_membership.role` with [_roleHints]. A navigation
  /// hint only.
  roleHint,
}

/// Role → abilities, copied from `RestaurantRole::ABILITIES` on 2026-12-18.
/// Used only until the API returns abilities itself. An unknown role gets
/// `view` alone, so new roles never see more than they should.
const _roleHints = <String, Set<RestaurantAbility>>{
  'owner': {
    RestaurantAbility.view,
    RestaurantAbility.updateProfile,
    RestaurantAbility.manageBranches,
    RestaurantAbility.manageStaff,
    RestaurantAbility.manageMenu,
    RestaurantAbility.manageMenuAvailability,
    RestaurantAbility.manageOrders,
    RestaurantAbility.prepareOrders,
    RestaurantAbility.dispatchOrders,
    RestaurantAbility.pauseOrderIntake,
    RestaurantAbility.viewFinance,
  },
  'manager': {
    RestaurantAbility.view,
    RestaurantAbility.manageBranches,
    RestaurantAbility.manageStaff,
    RestaurantAbility.manageMenu,
    RestaurantAbility.manageMenuAvailability,
    RestaurantAbility.manageOrders,
    RestaurantAbility.prepareOrders,
    RestaurantAbility.dispatchOrders,
    RestaurantAbility.pauseOrderIntake,
  },
  'cashier': {
    RestaurantAbility.view,
    RestaurantAbility.manageOrders,
    RestaurantAbility.pauseOrderIntake,
    RestaurantAbility.manageMenuAvailability,
  },
  'kitchen': {
    RestaurantAbility.view,
    RestaurantAbility.prepareOrders,
    RestaurantAbility.manageMenuAvailability,
  },
  'dispatcher': {
    RestaurantAbility.view,
    RestaurantAbility.dispatchOrders,
  },
};

/// A member's abilities in one restaurant.
class RestaurantAccess {
  const RestaurantAccess._(this.abilities, this.source);

  /// No membership: nothing beyond the account itself.
  static const none = RestaurantAccess._({}, AbilitySource.roleHint);

  /// Uses [apiAbilities] when the backend sent them, else the role hint.
  factory RestaurantAccess.resolve({
    required String role,
    List<String>? apiAbilities,
  }) {
    if (apiAbilities != null) {
      return RestaurantAccess._(
        Set.unmodifiable(
            apiAbilities.map(RestaurantAbility.fromApi).nonNulls),
        AbilitySource.backend,
      );
    }
    return RestaurantAccess._(
      _roleHints[role] ?? const {RestaurantAbility.view},
      AbilitySource.roleHint,
    );
  }

  final Set<RestaurantAbility> abilities;
  final AbilitySource source;

  bool can(RestaurantAbility ability) => abilities.contains(ability);

  bool canAny(Iterable<RestaurantAbility> any) => any.any(abilities.contains);
}
