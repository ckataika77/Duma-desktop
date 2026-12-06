import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/swivt_theme.dart';
import '../widgets/common.dart';
import 'sections/analytics_page.dart';
import 'sections/branches_page.dart';
import 'sections/module_table.dart';
import 'sections/overview_page.dart';
import 'sections/payouts_page.dart';
import 'sections/promotions_page.dart';
import 'sections/reports_page.dart';
import 'sections/reviews_page.dart';
import 'sections/settings_page.dart';
import 'sections/team_page.dart';

/// Sidebar groups of the Restaurant Hub, as in the Duma-web redesign.
const _groups = <(String, List<(IconData, String)>)>[
  (
    'Kitchen',
    [
      (LucideIcons.layoutDashboard, 'Overview'),
      (LucideIcons.shoppingBag, 'Orders'),
      (LucideIcons.utensilsCrossed, 'Menu'),
      (LucideIcons.star, 'Reviews'),
    ]
  ),
  (
    'Business',
    [
      (LucideIcons.chartColumn, 'Analytics'),
      (LucideIcons.walletCards, 'Payouts'),
      (LucideIcons.zap, 'Promotions'),
      (LucideIcons.packageCheck, 'Reports'),
    ]
  ),
  (
    'Team',
    [
      (LucideIcons.usersRound, 'Team'),
      (LucideIcons.store, 'Branches'),
    ]
  ),
];

/// The Restaurant Hub workspace for Basil & Bloom: a fixed sidebar and a
/// scrolling main area.
class RestaurantHub extends StatefulWidget {
  const RestaurantHub({super.key});

  @override
  State<RestaurantHub> createState() => _RestaurantHubState();
}

class _RestaurantHubState extends State<RestaurantHub> {
  String _active = 'Overview';
  final _scroll = ScrollController();

  void _go(String section) {
    if (section == _active) return;
    setState(() => _active = section);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _section() {
    switch (_active) {
      case 'Overview':
        return OverviewPage(onNavigate: _go);
      case 'Orders':
      case 'Menu':
        return ModuleTable(key: ValueKey(_active), active: _active);
      case 'Analytics':
        return const AnalyticsPage();
      case 'Payouts':
        return const PayoutsPage();
      case 'Team':
        return const TeamPage();
      case 'Branches':
        return const BranchesPage();
      case 'Promotions':
        return const PromotionsPage();
      case 'Reviews':
        return const ReviewsPage();
      case 'Reports':
        return const ReportsPage();
      case 'Settings':
        return const SettingsPage();
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final overview = _active == 'Overview';
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Sidebar(active: _active, onSelect: _go),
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
                          title: overview ? 'Today at Basil & Bloom' : _active,
                          subtitle: overview
                              ? '48 orders so far, 12% ahead of last Tuesday'
                              : 'Manage ${_active.toLowerCase()} across your restaurant workspace',
                          onAction: () => _go('Orders'),
                        ),
                        const SizedBox(height: 32),
                        KeyedSubtree(key: ValueKey(_active), child: _section()),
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

class _PageHeader extends StatelessWidget {
  const _PageHeader(
      {required this.title, required this.subtitle, required this.onAction});
  final String title;
  final String subtitle;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tuesday 18 June',
                  style: sans(14, color: SwivtColors.text3)),
              const SizedBox(height: 6),
              Text(title,
                  style: sans(28, weight: FontWeight.w500, height: 1.25)),
              const SizedBox(height: 6),
              Text(subtitle, style: sans(14, color: SwivtColors.text3)),
            ],
          ),
        ),
        const SizedBox(width: 16),
        PrimaryAction(label: 'Manage orders', onTap: onAction),
      ],
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.active, required this.onSelect});
  final String active;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 256,
      decoration: const BoxDecoration(
        color: SwivtColors.sidebar,
        border: Border(right: BorderSide(color: Color(0x141C1A17))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(
                  height: 32,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Align(
                        alignment: Alignment.centerLeft, child: BrandMark()),
                  ),
                ),
                const SizedBox(height: 12),
                const _WorkspaceCard(),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text('Area 10 branch',
                      style: sans(12, color: SwivtColors.text3)),
                ),
              ],
            ),
          ),
          Expanded(
            child: ScrollConfiguration(
              behavior:
                  ScrollConfiguration.of(context).copyWith(scrollbars: false),
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final (label, links) in _groups) ...[
                    Container(
                      height: 32,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      margin: const EdgeInsets.only(top: 4),
                      child: Text(label,
                          style: sans(12, color: SwivtColors.text3)),
                    ),
                    for (final (icon, item) in links)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: _NavButton(
                          key: ValueKey('nav-$item'),
                          icon: icon,
                          label: item,
                          active: active == item,
                          onTap: () => onSelect(item),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0x141C1A17))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _NavButton(
                  key: const ValueKey('nav-Settings'),
                  icon: LucideIcons.settings,
                  label: 'Settings',
                  active: active == 'Settings',
                  onTap: () => onSelect('Settings'),
                ),
                const SizedBox(height: 4),
                const _Profile(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The current workspace. The web app lets you switch workspaces here; the
/// desktop app is Restaurant Hub only, so it is a static label.
class _WorkspaceCard extends StatelessWidget {
  const _WorkspaceCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: SwivtColors.sidebar,
        borderRadius: BorderRadius.circular(SwivtRadius.control),
        border: Border.all(color: SwivtColors.lineStrong),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.store, size: 16, color: SwivtColors.text3),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Restaurant Hub',
                    style: sans(13, weight: FontWeight.w500, height: 1.2)),
                Text('Basil & Bloom',
                    style: sans(12, color: SwivtColors.text3, height: 1.2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: Tap(
        onTap: onTap,
        radius: SwivtRadius.control,
        color: active ? SwivtColors.raised : Colors.transparent,
        hoverColor: SwivtColors.raised,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: SizedBox(
          height: 32,
          child: Row(
            children: [
              Icon(icon, size: 16, color: SwivtColors.text3),
              const SizedBox(width: 10),
              Text(label,
                  style: sans(13,
                      weight: active ? FontWeight.w500 : FontWeight.w400)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Profile extends StatelessWidget {
  const _Profile();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                color: SwivtColors.raised, shape: BoxShape.circle),
            child: Text('TM', style: sans(12, weight: FontWeight.w500)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Thandi Moyo',
                    style: sans(13, weight: FontWeight.w500, height: 1.2)),
                Text('Workspace admin',
                    style: sans(12, color: SwivtColors.text3, height: 1.2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
