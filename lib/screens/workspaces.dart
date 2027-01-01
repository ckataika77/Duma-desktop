import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/session.dart';

/// One entry in the sidebar.
class Section {
  const Section(this.icon, this.name, this.about, {this.need, this.soon});
  final IconData icon;
  final String name;

  /// The line under the title.
  final String about;

  /// What a restaurant's member needs to be offered this. Anyone gets it when
  /// null. The API still checks every request.
  final Can? need;

  /// For something the API has nothing for yet: a title, and what will be here.
  final (String, String)? soon;
}

const settingsSection = Section(
    LucideIcons.settings, 'Settings', 'Your details, account and devices');

/// Everything in a workspace that has [Section.soon], in one place, so the
/// sidebar only offers what works.
const soonSection =
    Section(LucideIcons.hourglass, 'Coming soon', 'What will be here later');

/// The sidebar groups of each workspace, as in the Duma-web redesign.
const sections = <Workspace, List<(String, List<Section>)>>{
  Workspace.restaurant: [
    (
      'Kitchen',
      [
        Section(LucideIcons.layoutDashboard, 'Overview', ''),
        Section(LucideIcons.shoppingBag, 'Orders',
            'New and past orders at the branch you work at',
            need: Can.orders),
        Section(LucideIcons.utensilsCrossed, 'Menu',
            'Items, prices, extras and what each branch has'),
        Section(LucideIcons.star, 'Reviews', 'What customers say about you',
            soon: (
              'Reviews aren’t available yet',
              'Customers can’t leave reviews yet. They will show here when they can.'
            )),
      ]
    ),
    (
      'Business',
      [
        Section(LucideIcons.walletCards, 'Payments',
            'What customers paid you, online and in cash',
            need: Can.finance),
        Section(LucideIcons.undo2, 'Refunds',
            'Paid deliveries that failed, for you to decide',
            need: Can.decideRefunds),
        Section(LucideIcons.chartColumn, 'Analytics',
            'How your restaurant is doing',
            need: Can.finance,
            soon: (
              'Analytics aren’t available yet',
              'Best sellers and busy hours will show here.'
            )),
        Section(LucideIcons.landmark, 'Payouts',
            'Money paid out to your restaurant',
            need: Can.finance,
            soon: (
              'Payouts aren’t available yet',
              'Your balance and what DumaBuy pays you will show here.'
            )),
        Section(LucideIcons.zap, 'Promotions', 'Offers and discounts',
            need: Can.manageMenu,
            soon: (
              'Promotions aren’t available yet',
              'You’ll be able to set up offers and discounts here.'
            )),
      ]
    ),
    (
      'Team',
      [
        Section(LucideIcons.usersRound, 'Team',
            'Who can work in your restaurant, and what they can do',
            need: Can.manageStaff),
        Section(LucideIcons.store, 'Restaurants',
            'The restaurants you belong to, and adding another'),
        Section(LucideIcons.mapPin, 'Branches',
            'Your locations, opening hours and delivery'),
      ]
    ),
  ],
  Workspace.operations: [
    (
      'Platform',
      [
        Section(LucideIcons.layoutDashboard, 'Overview', ''),
        Section(LucideIcons.store, 'Restaurants',
            'Every restaurant on DumaBuy, its owners and branches'),
        Section(LucideIcons.badgeCheck, 'Applications',
            'Restaurants asking to join DumaBuy'),
        Section(LucideIcons.building2, 'Institutions',
            'Companies and schools, and who manages them'),
        Section(
            LucideIcons.shoppingBag, 'Live orders', 'Orders across DumaBuy',
            soon: (
              'Live orders aren’t available yet',
              'Restaurants see their own orders. A list across DumaBuy will show here.'
            )),
        Section(LucideIcons.usersRound, 'Customers', 'Who orders on DumaBuy',
            soon: (
              'Customers aren’t available yet',
              'Customer accounts will show here once DumaBuy can list them.'
            )),
        Section(LucideIcons.chefHat, 'Catering partners', 'Caterers on DumaBuy',
            soon: (
              'Catering partners aren’t available yet',
              'Caterers will show here once catering opens.'
            )),
        Section(LucideIcons.truck, 'Suppliers', 'Who supplies DumaBuy',
            soon: (
              'Suppliers aren’t available yet',
              'Suppliers will show here once DumaBuy can manage them.'
            )),
      ]
    ),
    (
      'Delivery',
      [
        Section(LucideIcons.bike, 'Riders',
            'Who wants to deliver for DumaBuy, and who does'),
        Section(LucideIcons.route, 'Deliveries',
            'Orders riders took, under way and past'),
        Section(LucideIcons.siren, 'Delivery alerts',
            'What deliveries need a person for'),
        Section(LucideIcons.activity, 'Rider activity',
            'Who is online, and how their week went'),
        Section(LucideIcons.scale, 'Rider cases',
            'Pay and cash that people must decide about'),
        Section(LucideIcons.banknote, 'Rider pay',
            'What riders earn for a delivery'),
      ]
    ),
    (
      'Money',
      [
        Section(LucideIcons.bell, 'Alerts',
            'What payments need a person for'),
        Section(LucideIcons.walletCards, 'Payments',
            'Online payments, and the ones to check'),
        Section(LucideIcons.undo2, 'Refunds', 'Money to give back'),
        Section(LucideIcons.circleQuestionMark, 'Unmatched money',
            'Money that doesn’t fit an order'),
        Section(LucideIcons.messageSquareWarning, 'Complaints',
            'What customers need put right',
            soon: (
              'Complaints aren’t available yet',
              'Customer complaints will show here once they can be sent.'
            )),
        Section(LucideIcons.packageCheck, 'Reports',
            'Payments, balances and how they compare with the provider'),
        Section(LucideIcons.landmark, 'Payouts',
            'Commission, and what restaurants are paid',
            soon: (
              'Payouts aren’t available yet',
              'Commission and payments to restaurants will show here.'
            )),
      ]
    ),
    (
      'Setup',
      [
        Section(LucideIcons.mapPin, 'Delivery limits',
            'What restaurants’ delivery zones must stay inside'),
        Section(LucideIcons.listChecks, 'Lists',
            'Cuisines, business types and documents'),
        Section(LucideIcons.shieldCheck, 'Administrators',
            'Who may decide about money'),
        Section(LucideIcons.history, 'Audit logs',
            'What administrators have changed',
            soon: (
              'Audit logs aren’t available yet',
              'A history of administrators’ changes will show here.'
            )),
        Section(LucideIcons.plug, 'Integrations',
            'Payment and messaging connections',
            soon: (
              'Integrations aren’t available yet',
              'Payment and messaging connections will be managed here.'
            )),
      ]
    ),
  ],
  Workspace.work: [
    (
      'Meals',
      [
        Section(LucideIcons.layoutDashboard, 'Overview', ''),
        Section(LucideIcons.calendarDays, 'Meal plans',
            'What your people can order',
            soon: (
              'Meal plans aren’t available yet',
              'Your team’s meal plans will show here once organisations can order.'
            )),
        Section(LucideIcons.shoppingBag, 'Orders',
            'What your organisation ordered',
            soon: (
              'Orders aren’t available yet',
              'Your organisation’s orders will show here once organisations can order.'
            )),
        Section(LucideIcons.utensils, 'Group orders', 'One order for everyone',
            soon: (
              'Group orders aren’t available yet',
              'You’ll start shared orders here once organisations can order.'
            )),
      ]
    ),
    (
      'Organisation',
      [
        Section(LucideIcons.usersRound, 'Members',
            'Who belongs to your organisation'),
        Section(LucideIcons.walletCards, 'Billing', 'Invoices and budgets',
            soon: (
              'Billing isn’t available yet',
              'Invoices and budgets will show here once organisations can order.'
            )),
        Section(LucideIcons.mapPin, 'Locations', 'Where your food goes',
            soon: (
              'Locations aren’t available yet',
              'Your delivery locations will be managed here.'
            )),
        Section(LucideIcons.packageCheck, 'Reports', 'What meals cost you',
            soon: (
              'Reports aren’t available yet',
              'Meal spending will show here once organisations can order.'
            )),
      ]
    ),
  ],
  Workspace.catering: [
    (
      'Catering',
      [
        Section(LucideIcons.layoutDashboard, 'Overview',
            'Food for gatherings, from small tables to big events',
            soon: (
              'Catering isn’t available yet',
              'Your packages and bookings will show here once caterers can work on DumaBuy.'
            )),
      ]
    ),
  ],
};
