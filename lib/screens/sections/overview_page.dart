import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/live.dart';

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
      load: () => Future.wait([
        session.list('$path/menu/items?per_page=100'),
        session.list('$path/menu/categories'),
        if (seesTeam) ...[
          session.list('$path/members'),
          session.list('$path/invitations'),
        ],
      ]),
      builder: (context, data, _) {
        int count(List<Json> all, String field, Object value) =>
            all.where((x) => x[field] == value).length;
        final [items, categories, ...team] = data;
        final waiting =
            team.isEmpty ? 0 : count(team.last, 'status', 'pending');
        final branches = session.branches;
        final cards = [
          _Figure(
              'Menu items',
              '${items.length}',
              '${count(items, 'status', 'published')} on the menu',
              () => onNavigate('Menu')),
          _Figure(
              'Categories',
              '${categories.length}',
              '${count(categories, 'is_visible', true)} shown to customers',
              () => onNavigate('Menu')),
          _Figure(
              'Branches',
              branches == null ? '–' : '${branches.length}',
              branches == null
                  ? session.branchesError == null
                      ? 'Loading…'
                      : 'Couldn’t load'
                  : '${count(branches, 'is_active', true)} shown to customers',
              () => onNavigate('Branches')),
          if (team case [final members, _])
            _Figure(
                'Team',
                '${members.length}',
                '$waiting ${waiting == 1 ? 'invitation' : 'invitations'} waiting',
                () => onNavigate('Team')),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, card) in cards.indexed) ...[
                    if (i > 0) const SizedBox(width: 16),
                    Expanded(child: card),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 28),
            const PartHeading('Your branches'),
            RowsPanel(
              empty: branches == null
                  ? session.branchesError ?? 'Loading…'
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

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, this.note, this.onTap);
  final String label;
  final String value;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Tap(
          onTap: onTap,
          color: SwivtColors.card,
          hoverColor: SwivtColors.sidebar,
          radius: SwivtRadius.card,
          border: Border.all(color: SwivtColors.line),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: sans(13, color: SwivtColors.text3)),
              const SizedBox(height: 10),
              Text(value,
                  style: sans(28,
                      weight: FontWeight.w500, height: 1, tabular: true)),
              const SizedBox(height: 10),
              Text(note, style: sans(12, color: SwivtColors.text3)),
            ],
          ),
        ),
      );
}
