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

/// The sidebar groups of each workspace, as in the Duma-web redesign.
const sections = <Workspace, List<(String, List<Section>)>>{
  Workspace.restaurant: [
    (
      'Kitchen',
      [
        Section(LucideIcons.layoutDashboard, 'Overview', ''),
        Section(LucideIcons.shoppingBag, 'Orders',
            'New and past orders at your branches',
            need: Can.orders,
            soon: (
              'Orders aren’t available yet',
              'Customers can’t order on DumaBuy yet. When they can, new and past orders for your branches will be here.'
            )),
        Section(LucideIcons.utensilsCrossed, 'Menu',
            'Items, prices, extras and what each branch has'),
        Section(LucideIcons.star, 'Reviews', 'What customers say about you',
            soon: (
              'Reviews aren’t available yet',
              'Customers can’t leave reviews yet. They will start once ordering does.'
            )),
      ]
    ),
    (
      'Business',
      [
        Section(LucideIcons.chartColumn, 'Analytics',
            'How your restaurant is doing',
            need: Can.finance,
            soon: (
              'Analytics aren’t available yet',
              'Sales and best sellers will show here once you have orders to count.'
            )),
        Section(LucideIcons.walletCards, 'Payouts',
            'Money paid out to your restaurant',
            need: Can.finance,
            soon: (
              'Payouts aren’t available yet',
              'Your balance and payments to you will show here once customers can pay on DumaBuy.'
            )),
        Section(LucideIcons.zap, 'Promotions', 'Offers and discounts',
            need: Can.manageMenu,
            soon: (
              'Promotions aren’t available yet',
              'You’ll be able to set up offers and discounts here.'
            )),
        Section(LucideIcons.packageCheck, 'Reports',
            'Figures to keep for your records',
            need: Can.finance,
            soon: (
              'Reports aren’t available yet',
              'You’ll be able to download your sales and payouts here.'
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
              'Orders across DumaBuy will show here once customers can order.'
            )),
        Section(LucideIcons.usersRound, 'Customers', 'Who orders on DumaBuy',
            soon: (
              'Customers aren’t available yet',
              'Customer accounts will show here once DumaBuy can list them.'
            )),
        Section(LucideIcons.bike, 'Riders', 'Who delivers for DumaBuy',
            soon: (
              'Riders aren’t available yet',
              'Riders will show here once DumaBuy can manage them.'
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
      'Money',
      [
        Section(LucideIcons.walletCards, 'Finance',
            'Sales, commission and payouts',
            soon: (
              'Finance isn’t available yet',
              'Sales, commission and payouts will show here once payments are on.'
            )),
        Section(LucideIcons.undo2, 'Refunds', 'Money to give back',
            soon: (
              'Refunds aren’t available yet',
              'Refund requests will show here once payments are on.'
            )),
        Section(LucideIcons.messageSquareWarning, 'Complaints',
            'What customers need put right',
            soon: (
              'Complaints aren’t available yet',
              'Customer complaints will show here once they can be sent.'
            )),
        Section(LucideIcons.packageCheck, 'Reports', 'Figures across DumaBuy',
            soon: (
              'Reports aren’t available yet',
              'Platform reports will show here once orders come in.'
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
        Section(LucideIcons.shieldCheck, 'Permissions',
            'What each administrator can do',
            soon: (
              'Permissions aren’t available yet',
              'Administrators’ permissions will be managed here.'
            )),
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
              'Your team’s meal plans will show here once ordering opens.'
            )),
        Section(LucideIcons.shoppingBag, 'Orders',
            'What your organisation ordered',
            soon: (
              'Orders aren’t available yet',
              'Your organisation’s orders will show here once ordering opens.'
            )),
        Section(LucideIcons.utensils, 'Group orders', 'One order for everyone',
            soon: (
              'Group orders aren’t available yet',
              'You’ll start shared orders here once ordering opens.'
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
              'Invoices and budgets will show here once payments are on.'
            )),
        Section(LucideIcons.mapPin, 'Locations', 'Where your food goes',
            soon: (
              'Locations aren’t available yet',
              'Your delivery locations will be managed here.'
            )),
        Section(LucideIcons.packageCheck, 'Reports', 'What meals cost you',
            soon: (
              'Reports aren’t available yet',
              'Meal spending will show here once orders come in.'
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
