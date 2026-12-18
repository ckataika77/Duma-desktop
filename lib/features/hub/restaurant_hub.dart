import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:duma_desktop/data/models/restaurant.dart';
import 'package:duma_desktop/features/analytics/analytics_page.dart';
import 'package:duma_desktop/features/branches/branches_page.dart';
import 'package:duma_desktop/features/menu/menu_page.dart';
import 'package:duma_desktop/features/orders/orders_page.dart';
import 'package:duma_desktop/features/overview/overview_page.dart';
import 'package:duma_desktop/features/payouts/payouts_page.dart';
import 'package:duma_desktop/features/promotions/promotions_page.dart';
import 'package:duma_desktop/features/reports/reports_page.dart';
import 'package:duma_desktop/features/reviews/reviews_page.dart';
import 'package:duma_desktop/features/settings/settings_page.dart';
import 'package:duma_desktop/features/team/team_page.dart';
import 'package:duma_desktop/providers/core_providers.dart';
import 'package:duma_desktop/providers/restaurant_providers.dart';
import 'package:duma_desktop/shared/widgets/async_view.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'hub_section.dart';
import 'sidebar.dart';

/// The Restaurant Hub workspace: a fixed sidebar and a scrolling main area.
/// Shown only to a signed-in user (see `AuthGate`).
class RestaurantHub extends ConsumerStatefulWidget {
  const RestaurantHub({super.key});

  @override
  ConsumerState<RestaurantHub> createState() => _RestaurantHubState();
}

class _RestaurantHubState extends ConsumerState<RestaurantHub> {
  HubSection _requested = HubSection.overview;
  final _scroll = ScrollController();

  void _go(HubSection section) {
    if (section == _requested) return;
    setState(() => _requested = section);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Sections that show a "not available yet" panel and load nothing.
  static const _standalone = {
    HubSection.orders,
    HubSection.analytics,
    HubSection.payouts,
    HubSection.promotions,
    HubSection.reviews,
    HubSection.reports,
  };

  Widget _page(HubSection section) => switch (section) {
        HubSection.overview => OverviewPage(onNavigate: _go),
        HubSection.orders => const OrdersPage(),
        HubSection.menu => const MenuPage(),
        HubSection.reviews => const ReviewsPage(),
        HubSection.analytics => const AnalyticsPage(),
        HubSection.payouts => const PayoutsPage(),
        HubSection.promotions => const PromotionsPage(),
        HubSection.reports => const ReportsPage(),
        HubSection.team => const TeamPage(),
        HubSection.branches => const BranchesPage(),
        HubSection.settings => const SettingsPage(),
      };

  /// The page, or the restaurant list's loading, failure or empty state.
  Widget _body(HubSection section, AsyncValue<List<Restaurant>> restaurants) {
    if (_standalone.contains(section) || section == HubSection.settings) {
      return _page(section);
    }
    return AsyncView<List<Restaurant>>(
      value: restaurants,
      loading: 'Loading your restaurant',
      onRetry: () => ref.invalidate(restaurantsProvider),
      data: (list) =>
          list.isEmpty ? const NoRestaurantPanel() : _page(section),
    );
  }

  String _subtitle(HubSection section, Restaurant? restaurant, Branch? branch) {
    if (section != HubSection.overview) return section.subtitle;
    if (restaurant == null) return 'Your restaurant workspace';
    final role = restaurant.membership?.role;
    return [
      restaurant.name,
      if (role != null) roleLabel(role),
      if (branch != null) branch.name,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final restaurants = ref.watch(restaurantsProvider);
    final restaurant = ref.watch(currentRestaurantProvider);
    final branch = ref.watch(currentBranchProvider);
    final offered = HubSection.offeredTo(ref.watch(currentAccessProvider));
    // A section this member is not offered (e.g. after switching to a
    // restaurant with a narrower role) falls back to Overview.
    final active =
        offered.contains(_requested) ? _requested : HubSection.overview;

    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HubSidebar(sections: offered, active: active, onSelect: _go),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1440),
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _PageHeader(
                          title: active == HubSection.overview
                              ? 'Today at a glance'
                              : active.label,
                          subtitle: _subtitle(active, restaurant, branch),
                        ),
                        const SizedBox(height: 32),
                        // Keyed by restaurant and branch, so switching
                        // either rebuilds the page and no state from the
                        // previous one carries over.
                        KeyedSubtree(
                          key: ValueKey((active, restaurant?.id, branch?.id)),
                          child: _body(active, restaurants),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _weekdays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December'
];

/// e.g. "Friday 18 December".
String longDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

class _PageHeader extends ConsumerWidget {
  const _PageHeader({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)().toLocal();
    return Semantics(
      header: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(longDate(now), style: sans(14, color: SwivtColors.text3)),
          const SizedBox(height: 6),
          Text(title,
              key: const ValueKey('page-title'),
              style: sans(28, weight: FontWeight.w500, height: 1.25)),
          const SizedBox(height: 6),
          Text(subtitle,
              key: const ValueKey('page-subtitle'),
              style: sans(14, color: SwivtColors.text3)),
        ],
      ),
    );
  }
}
