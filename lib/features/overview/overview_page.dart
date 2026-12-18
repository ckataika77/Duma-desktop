import 'package:flutter/material.dart';
import 'package:duma_desktop/shared/widgets/status_badge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/data/models/restaurant.dart';
import 'package:duma_desktop/features/hub/hub_section.dart';
import 'package:duma_desktop/providers/restaurant_providers.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'package:duma_desktop/shared/widgets/async_view.dart';
import 'package:duma_desktop/shared/widgets/common.dart';
import 'package:duma_desktop/shared/widgets/states.dart';

/// Restaurant Hub overview: counts from the restaurant's real branches, menu
/// and team, the branch list, and a note that orders are not live yet.
class OverviewPage extends ConsumerWidget {
  const OverviewPage({super.key, required this.onNavigate});
  final ValueChanged<HubSection> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurant = ref.watch(currentRestaurantProvider);
    if (restaurant == null) return const NoRestaurantPanel();
    final id = restaurant.id;
    final branches = ref.watch(accessibleBranchesProvider);
    final current = ref.watch(currentBranchProvider);
    final menu = ref.watch(menuProvider(id));
    // Only roles offered Team load it, so others never trigger a 403.
    final seesTeam = ref
        .watch(currentAccessProvider)
        .can(RestaurantAbility.manageStaff);
    final AsyncValue<Team?> team =
        seesTeam ? ref.watch(teamProvider(id)) : const AsyncData(null);

    final metrics = [
      _metric(
        key: 'branches',
        label: 'Branches',
        value: branches,
        show: (List<Branch> b) => (
          '${b.length}',
          '${b.where((x) => x.isActive).length} active',
        ),
      ),
      _metric(
        key: 'menu-items',
        label: 'Menu items',
        value: menu,
        show: (RestaurantMenu m) => (
          '${m.items.length}',
          '${m.items.where((i) => i.isPublished).length} published',
        ),
      ),
      _metric(
        key: 'categories',
        label: 'Menu categories',
        value: menu,
        show: (RestaurantMenu m) => (
          '${m.categories.length}',
          '${m.categories.where((c) => c.isVisible).length} visible',
        ),
      ),
      _metric(
        key: 'team',
        label: 'Team members',
        value: team,
        show: (Team? t) => t == null
            ? ('—', 'Not visible to your role')
            : (
                '${t.members.length}',
                '${t.invitations.where((i) => i.status == 'pending').length} invitations pending',
              ),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < metrics.length; i++) ...[
              if (i > 0) const SizedBox(width: 16),
              Expanded(child: metrics[i]),
            ],
          ],
        ),
        const SizedBox(height: 16),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 13,
                child: _BranchList(
                    value: branches,
                    currentId: current?.id,
                    onRetry: () => ref.invalidate(branchesProvider(id)),
                    onViewAll: () => onNavigate(HubSection.branches)),
              ),
              const SizedBox(width: 16),
              const Expanded(flex: 7, child: _OrdersNote()),
            ],
          ),
        ),
      ],
    );
  }

  static Widget _metric<T>({
    required String key,
    required String label,
    required AsyncValue<T> value,
    required (String, String) Function(T) show,
  }) {
    final (figure, note) = switch (value) {
      AsyncData(:final value) => show(value),
      AsyncError() => ('—', 'Could not load'),
      _ => ('…', 'Loading'),
    };
    return _MetricCard(
        key: ValueKey('metric-$key'), label: label, value: figure, note: note);
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.note,
  });

  final String label;
  final String value;
  final String note;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: sans(13, color: SwivtColors.text3)),
            const SizedBox(height: 8),
            Text(value,
                style: sans(28,
                    weight: FontWeight.w500, height: 1, tabular: true)),
            const SizedBox(height: 8),
            Text(note, style: sans(12, color: SwivtColors.text3)),
          ],
        ),
      );
}

class _BranchList extends StatelessWidget {
  const _BranchList({
    required this.value,
    required this.currentId,
    required this.onRetry,
    required this.onViewAll,
  });

  final AsyncValue<List<Branch>> value;
  final VoidCallback onRetry;
  final VoidCallback onViewAll;

  /// The branch selected in the sidebar.
  final int? currentId;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your branches', style: sans(16, weight: FontWeight.w500)),
            const SizedBox(height: 16),
            switch (value) {
              AsyncData(value: final branches) when branches.isEmpty =>
                Text('No branches yet.',
                    style: sans(13, color: SwivtColors.text3)),
              AsyncData(value: final branches) => Column(
                  children: [
                    for (final b in branches.take(5))
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: const BoxDecoration(
                            border: Border(
                                top: BorderSide(color: SwivtColors.line))),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(b.name,
                                      style:
                                          sans(13, weight: FontWeight.w500)),
                                  if (b.location.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(b.location,
                                        overflow: TextOverflow.ellipsis,
                                        style: sans(12,
                                            color: SwivtColors.text3)),
                                  ],
                                ],
                              ),
                            ),
                            if (b.id == currentId) ...[
                              const StatusBadge('Selected',
                                  key: ValueKey('overview-current-branch')),
                              const SizedBox(width: 8),
                            ],
                            StatusBadge(b.isActive ? 'Active' : 'Inactive',
                                tone: b.isActive
                                    ? BadgeTone.positive
                                    : BadgeTone.neutral),
                          ],
                        ),
                      ),
                  ],
                ),
              AsyncError() => Row(children: [
                  Text('Could not load branches. ',
                      style: sans(13, color: SwivtColors.text3)),
                  TextAction(label: 'Try again', icon: null, onTap: onRetry),
                ]),
              _ => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: InkSpinner(),
                ),
            },
            const SizedBox(height: 16),
            TextAction(label: 'View branches', onTap: onViewAll),
          ],
        ),
      );
}

class _OrdersNote extends StatelessWidget {
  const _OrdersNote();

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(LucideIcons.shoppingBag,
                size: 20, color: SwivtColors.text3),
            const SizedBox(height: 14),
            Text('Orders are coming soon',
                style: sans(16, weight: FontWeight.w500)),
            const SizedBox(height: 8),
            Text(
                'Customer ordering is not live on Duma yet. Revenue, order '
                'counts and kitchen activity will appear here once it is.',
                style: sans(13, color: SwivtColors.text3, height: 1.6)),
          ],
        ),
      );
}
