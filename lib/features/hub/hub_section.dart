import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/restaurant_access.dart';

/// Sidebar groups, in order.
enum HubGroup {
  kitchen('Kitchen'),
  business('Business'),
  team('Team'),
  footer('');

  const HubGroup(this.label);
  final String label;
}

/// Every Restaurant Hub section. Navigation uses these values, never
/// strings.
///
/// [requires] decides whether the section is offered to a member. It is a
/// navigation hint from [RestaurantAccess], **not** authorization: the
/// backend checks every request, and pages still handle 403 responses.
enum HubSection {
  overview(
    label: 'Overview',
    icon: LucideIcons.layoutDashboard,
    group: HubGroup.kitchen,
    subtitle: '',
  ),
  orders(
    label: 'Orders',
    icon: LucideIcons.shoppingBag,
    group: HubGroup.kitchen,
    subtitle: 'Incoming and past orders',
    requires: {
      RestaurantAbility.manageOrders,
      RestaurantAbility.prepareOrders,
      RestaurantAbility.dispatchOrders,
    },
  ),
  menu(
    label: 'Menu',
    icon: LucideIcons.utensilsCrossed,
    group: HubGroup.kitchen,
    subtitle: 'Categories, items and prices from your live menu',
    requires: {RestaurantAbility.view},
  ),
  reviews(
    label: 'Reviews',
    icon: LucideIcons.star,
    group: HubGroup.kitchen,
    subtitle: 'What customers say about you',
    requires: {RestaurantAbility.view},
  ),
  analytics(
    label: 'Analytics',
    icon: LucideIcons.chartColumn,
    group: HubGroup.business,
    subtitle: 'How your restaurant is performing',
    requires: {RestaurantAbility.viewFinance},
  ),
  payouts(
    label: 'Payouts',
    icon: LucideIcons.walletCards,
    group: HubGroup.business,
    subtitle: 'Money paid out to your restaurant',
    requires: {RestaurantAbility.viewFinance},
  ),
  promotions(
    label: 'Promotions',
    icon: LucideIcons.zap,
    group: HubGroup.business,
    subtitle: 'Offers and discounts',
    requires: {RestaurantAbility.manageMenu},
  ),
  reports(
    label: 'Reports',
    icon: LucideIcons.packageCheck,
    group: HubGroup.business,
    subtitle: 'Exports for your records',
    requires: {RestaurantAbility.viewFinance},
  ),
  team(
    label: 'Team',
    icon: LucideIcons.usersRound,
    group: HubGroup.team,
    subtitle: 'People with access to your restaurant',
    requires: {RestaurantAbility.manageStaff},
  ),
  branches(
    label: 'Branches',
    icon: LucideIcons.store,
    group: HubGroup.team,
    subtitle: 'Your locations and their status',
    requires: {RestaurantAbility.view},
  ),
  settings(
    label: 'Settings',
    icon: LucideIcons.settings,
    group: HubGroup.footer,
    subtitle: 'Restaurant profile and your account',
  );

  const HubSection({
    required this.label,
    required this.icon,
    required this.group,
    required this.subtitle,
    this.requires,
  });

  final String label;
  final IconData icon;
  final HubGroup group;

  /// Under the page title. Overview builds its own.
  final String subtitle;

  /// Any one of these abilities offers the section; null means every
  /// signed-in user (Overview and Settings, which also cover accounts with
  /// no restaurant).
  final Set<RestaurantAbility>? requires;

  bool isOfferedTo(RestaurantAccess access) {
    final needed = requires;
    return needed == null || access.canAny(needed);
  }

  /// Sections offered to [access], in sidebar order.
  static List<HubSection> offeredTo(RestaurantAccess access) =>
      values.where((s) => s.isOfferedTo(access)).toList(growable: false);
}
