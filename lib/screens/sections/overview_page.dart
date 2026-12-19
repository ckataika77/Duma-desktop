import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';

/// The overview on its way, also shown while the restaurant itself loads.
List<Widget> overviewSkeleton(int figures) => [
      SkeletonFigures(figures),
      const SizedBox(height: 28),
      const PartHeading('Your branches'),
      const SkeletonRows(
          count: 3, leading: Icon(LucideIcons.mapPin, size: 18)),
    ];

/// The restaurant at a glance, counted from its real menu, branches and team.
class OverviewPage extends StatelessWidget {
  const OverviewPage(
      {super.key, required this.restaurant, required this.onNavigate});
  final MyRestaurant restaurant;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'restaurants/${restaurant.id}';
    final seesTeam = restaurant.can(Can.manageStaff);
    return ApiView(
      skeleton: overviewSkeleton(seesTeam ? 4 : 3),
      load: () => Future.wait([
        session.list('$path/menu/items?per_page=100'),
        session.list('$path/menu/categories'),
        session.one(path).then((r) => [r]),
        if (seesTeam) ...[
          session.list('$path/members'),
          session.list('$path/invitations'),
        ],
      ]),
      builder: (context, data, _) {
        int count(List<Json> all, String field, Object value) =>
            all.where((x) => x[field] == value).length;
        final [items, categories, [profile], ...team] = data;
        final waiting =
            team.isEmpty ? 0 : count(team.last, 'status', 'pending');
        final branches = session.branches;
        final waitingForBranches =
            branches == null && session.branchesError == null;
        final cards = [
          Figure(
              'Menu items',
              '${items.length}',
              '${count(items, 'status', 'published')} on the menu',
              () => onNavigate('Menu')),
          Figure(
              'Categories',
              '${categories.length}',
              '${count(categories, 'is_visible', true)} shown to customers',
              () => onNavigate('Menu')),
          if (waitingForBranches)
            const Skeleton([SkeletonFigures(1)])
          else
            Figure(
                'Branches',
                branches == null ? '–' : '${branches.length}',
                branches == null
                    ? 'Couldn’t load'
                    : '${count(branches, 'is_active', true)} shown to customers',
                () => onNavigate('Branches')),
          if (team case [final members, _])
            Figure(
                'Team',
                '${members.length}',
                '$waiting ${waiting == 1 ? 'invitation' : 'invitations'} waiting',
                () => onNavigate('Team')),
        ];
        final todo = [
          if (restaurant.can(Can.editProfile)) ...[
            if (profile['logo_url'] == null) ('Add your logo', 'Settings'),
            if (profile['cover_url'] == null)
              ('Add a cover photo', 'Settings'),
          ],
          if (restaurant.can(Can.manageBranches) &&
              branches != null &&
              count(branches, 'is_active', true) == 0)
            ('Open your first branch', 'Branches'),
          if (restaurant.canEditMenu && count(items, 'status', 'published') == 0)
            ('Put your first item on the menu', 'Menu'),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Figures(cards),
            if (todo.isNotEmpty) ...[
              const SizedBox(height: 28),
              const PartHeading('Still to do'),
              RowsPanel(rows: [
                for (final (label, section) in todo)
                  LiveRow(title: label, onTap: () => onNavigate(section)),
              ]),
            ],
            const SizedBox(height: 28),
            const PartHeading('Your branches'),
            if (waitingForBranches)
              const Skeleton([SkeletonRows(count: 3)])
            else
              RowsPanel(
                empty: branches == null
                    ? session.branchesError!
                    : 'No branches yet.',
                rows: [
                  for (final b in (branches ?? const <Json>[]).take(5))
                    LiveRow(
                      leading: const Icon(LucideIcons.mapPin,
                          size: 18, color: SwivtColors.text3),
                      title: b['name'] as String,
                      subtitle: [b['address'], b['city']].nonNulls.join(', '),
                      trailing: [
                        if (branches!.length > 1 &&
                            b['id'] == session.branch?['id'])
                          Text('Working here',
                              style: sans(12, color: SwivtColors.text3)),
                        StatusLabel(b['is_active'] == true ? 'Active' : 'Off',
                            good: b['is_active'] == true),
                      ],
                      onTap: () => onNavigate('Branches'),
                    ),
                ],
              ),
            const SizedBox(height: 28),
            const ComingSoon(
              icon: LucideIcons.shoppingBag,
              title: 'Orders aren’t available yet',
              text:
                  'Today’s orders, sales and what’s in the kitchen will show here once customers can order on DumaBuy.',
            ),
          ],
        );
      },
    );
  }
}
