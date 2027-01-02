import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import 'money.dart';
import 'orders.dart';

/// The overview on its way, also shown while the restaurant itself loads.
List<Widget> overviewSkeleton() => const [
      ...OrdersAtAGlance.skeleton,
      SizedBox(height: 32),
      SkeletonFigures(3),
    ];

/// The restaurant at a glance: what needs someone now, how sales go, and the
/// way to its menu, branches and team.
class OverviewPage extends StatelessWidget {
  const OverviewPage(
      {super.key,
      required this.restaurant,
      required this.onNavigate,
      required this.onOrders});
  final MyRestaurant restaurant;
  final ValueChanged<String> onNavigate;

  /// Opens a tab of Orders.
  final ValueChanged<String> onOrders;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (restaurant.can(Can.orders))
            OrdersAtAGlance(restaurant: restaurant, onOpen: onOrders),
          if (restaurant.can(Can.finance)) ...[
            SalesWeek(
                restaurant: restaurant, onOpen: () => onNavigate('Payments')),
            const SizedBox(height: 32),
          ],
          _Restaurant(restaurant, onNavigate),
        ],
      );
}

/// What is still to set up, and what the restaurant has.
class _Restaurant extends StatelessWidget {
  const _Restaurant(this.restaurant, this.onNavigate);
  final MyRestaurant restaurant;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'restaurants/${restaurant.id}';
    final seesTeam = restaurant.can(Can.manageStaff);
    return ApiView(
      skeleton: [SkeletonFigures(seesTeam ? 3 : 2)],
      load: () => Future.wait([
        session.list('$path/menu/items?per_page=100'),
        session.one(path).then((r) => [r]),
        if (seesTeam) ...[
          session.list('$path/members'),
          session.list('$path/invitations'),
        ],
      ]),
      builder: (context, data, _) {
        int count(List<Json> all, String field, Object value) =>
            all.where((x) => x[field] == value).length;
        final [items, [profile], ...team] = data;
        final onMenu = count(items, 'status', 'published');
        final waiting =
            team.isEmpty ? 0 : count(team.last, 'status', 'pending');
        final branches = session.branches;
        final open =
            branches == null ? 0 : count(branches, 'is_active', true);
        final todo = [
          if (restaurant.can(Can.editProfile)) ...[
            if (profile['logo_url'] == null)
              (LucideIcons.imagePlus, 'Add your logo', 'Settings'),
            if (profile['cover_url'] == null)
              (LucideIcons.camera, 'Add a cover photo', 'Settings'),
          ],
          if (restaurant.can(Can.manageBranches) &&
              branches != null &&
              open == 0)
            (LucideIcons.mapPin, 'Open your first branch', 'Branches'),
          if (restaurant.canEditMenu && onMenu == 0)
            (
              LucideIcons.utensilsCrossed,
              'Put your first item on the menu',
              'Menu'
            ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (todo.isNotEmpty) ...[
              const PartHeading('Still to do'),
              JoinedRows([
                for (final (icon, label, section) in todo)
                  LiveRow(
                      leading: IconBadge(icon),
                      title: label,
                      onTap: () => onNavigate(section)),
              ]),
              const SizedBox(height: 32),
            ],
            const PartHeading('Your restaurant'),
            Figures([
              Figure('On the menu', '$onMenu',
                  'of ${items.length} ${items.length == 1 ? 'item' : 'items'}',
                  () => onNavigate('Menu'),
                  icon: LucideIcons.utensilsCrossed),
              Figure(
                  'Branches on',
                  branches == null ? '–' : '$open',
                  branches != null
                      ? 'of ${branches.length}'
                      : session.branchesError == null
                          ? 'Loading'
                          : 'Couldn’t load',
                  () => onNavigate('Branches'),
                  icon: LucideIcons.mapPin),
              if (team case [final members, _])
                Figure(
                    'Team',
                    '${members.length}',
                    waiting == 0 ? 'people' : 'people, $waiting invited',
                    () => onNavigate('Team'),
                    icon: LucideIcons.usersRound),
            ]),
          ],
        );
      },
    );
  }
}

/// What customers paid online on each of the last seven days. The API doesn't
/// say on which day cash came in, so that is only a total.
class SalesWeek extends StatelessWidget {
  const SalesWeek({super.key, required this.restaurant, required this.onOpen});
  final MyRestaurant restaurant;
  final VoidCallback onOpen;

  static const _names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _tallest = 150.0;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final now = clockNow();
    final days = [
      for (var back = 6; back >= 0; back--)
        DateTime(now.year, now.month, now.day - back),
    ];
    final query = 'from=${isoDay(days.first)}&to=${isoDay(days.last)}';
    return ApiView(
      key: ValueKey(query),
      skeleton: const [Bone(height: 340)],
      load: () => session
          .one('restaurants/${restaurant.id}/payment-summary?$query'),
      builder: (context, report, _) {
        int sum(Iterable<Json> rows) =>
            rows.fold(0, (n, r) => n + (r['amount_minor'] as int? ?? 0));
        final paid = (report['payments'] as List).cast<Json>();
        final cash = sum((report['cash_collected'] as List).cast<Json>());
        final amounts = [
          for (final d in days) sum(paid.where((p) => p['key'] == isoDay(d))),
        ];
        final total = amounts.fold(0, (a, b) => a + b);
        final most = amounts.reduce((a, b) => a > b ? a : b);
        return Panel(
          radius: SwivtRadius.pane,
          borderColor: SwivtColors.card,
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Paid online, last 7 days',
                            style: sans(18, weight: FontWeight.w500)),
                        const SizedBox(height: 6),
                        Text(moneyText(total),
                            style: sans(34,
                                weight: FontWeight.w600,
                                height: 1.2,
                                tabular: true)),
                        if (cash > 0) ...[
                          const SizedBox(height: 6),
                          Text('and ${moneyText(cash)} recorded in cash',
                              style: sans(16, color: SwivtColors.text3)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  OutlineAction(label: 'See payments', onTap: onOpen),
                ],
              ),
              if (total > 0) ...[
                const SizedBox(height: 28),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final (i, amount) in amounts.indexed)
                      Expanded(
                        child: Semantics(
                          label:
                              '${dayText(days[i])}: ${moneyText(amount)}',
                          excludeSemantics: true,
                          child: Column(
                            children: [
                              // Whole kwacha here; the page behind has the rest.
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(groupThousands(amount ~/ 100),
                                    style: sans(16,
                                        weight: FontWeight.w500,
                                        tabular: true)),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                width: 48,
                                height: _tallest * amount / most,
                                decoration: const BoxDecoration(
                                  color: SwivtColors.chart,
                                  borderRadius: BorderRadius.vertical(
                                      top: Radius.circular(4)),
                                ),
                              ),
                              Container(height: 1, color: SwivtColors.lineStrong),
                              const SizedBox(height: 8),
                              Text(
                                  i == 6 ? 'Today' : _names[days[i].weekday - 1],
                                  style: sans(16,
                                      weight: i == 6
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: SwivtColors.text2)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
