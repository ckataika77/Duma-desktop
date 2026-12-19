import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/api.dart';
import '../data/session.dart';
import '../theme/swivt_theme.dart';
import '../widgets/common.dart';
import '../widgets/live.dart';
import 'sections/branches_page.dart';
import 'sections/menu_page.dart';
import 'sections/overview_page.dart';
import 'sections/restaurants_page.dart';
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
      (LucideIcons.store, 'Restaurants'),
      (LucideIcons.mapPin, 'Branches'),
    ]
  ),
];

/// What a member needs to be offered a section. Anyone gets the rest. The API
/// still checks every request.
const _needs = {
  'Orders': Can.orders,
  'Analytics': Can.finance,
  'Payouts': Can.finance,
  'Reports': Can.finance,
  'Promotions': Can.manageMenu,
  'Team': Can.manageStaff,
};

/// The line under each title.
const _about = {
  'Orders': 'New and past orders at your branches',
  'Menu': 'Items, prices, extras and what each branch has',
  'Reviews': 'What customers say about you',
  'Analytics': 'How your restaurant is doing',
  'Payouts': 'Money paid out to your restaurant',
  'Promotions': 'Offers and discounts',
  'Reports': 'Figures to keep for your records',
  'Team': 'Who can work in your restaurant, and what they can do',
  'Restaurants': 'The restaurants you belong to, and adding another',
  'Branches': 'Your locations, opening hours and delivery',
  'Settings': 'Your restaurant’s profile and your account',
};

/// Sections the API has nothing for yet.
const _soon = {
  'Orders': (
    'Orders aren’t available yet',
    'Customers can’t order on DumaBuy yet. When they can, new and past orders for your branches will be here.'
  ),
  'Reviews': (
    'Reviews aren’t available yet',
    'Customers can’t leave reviews yet. They will start once ordering does.'
  ),
  'Analytics': (
    'Analytics aren’t available yet',
    'Sales and best sellers will show here once you have orders to count.'
  ),
  'Payouts': (
    'Payouts aren’t available yet',
    'Your balance and payments to you will show here once customers can pay on DumaBuy.'
  ),
  'Promotions': (
    'Promotions aren’t available yet',
    'You’ll be able to set up offers and discounts here.'
  ),
  'Reports': (
    'Reports aren’t available yet',
    'You’ll be able to download your sales and payouts here.'
  ),
};

IconData _iconOf(String section) => [
      for (final (_, links) in _groups) ...links,
    ].firstWhere((l) => l.$2 == section).$1;

bool _offered(String section, MyRestaurant? restaurant) {
  final need = _needs[section];
  return need == null || restaurant == null || restaurant.can(need);
}

/// The signed-in user's Restaurant Hub workspace: a fixed sidebar and a
/// scrolling main area.
class RestaurantHub extends StatefulWidget {
  const RestaurantHub({super.key});

  @override
  State<RestaurantHub> createState() => _RestaurantHubState();
}

class _RestaurantHubState extends State<RestaurantHub> {
  String _chosen = 'Overview';

  /// Switching restaurant can mean a role without the section that was open.
  String get _active =>
      _offered(_chosen, SessionScope.of(context).restaurant)
          ? _chosen
          : 'Overview';

  final _scroll = ScrollController();

  void _go(String section) {
    if (section == _chosen) return;
    setState(() => _chosen = section);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _section(Session session) {
    if (_soon[_active] case (final title, final text)) {
      return ComingSoon(icon: _iconOf(_active), title: title, text: text);
    }
    final restaurant = session.restaurant;
    if (const {'Overview', 'Menu', 'Team', 'Branches'}.contains(_active)) {
      if (restaurant == null) return _noRestaurant(session);
      return KeyedSubtree(
        key: ValueKey(restaurant.id),
        child: switch (_active) {
          'Overview' => OverviewPage(restaurant: restaurant, onNavigate: _go),
          'Menu' => MenuPage(restaurant: restaurant),
          'Team' => TeamPage(restaurant: restaurant),
          _ => BranchesPage(restaurant: restaurant),
        },
      );
    }
    return _active == 'Restaurants'
        ? const RestaurantsPage()
        : const SettingsPage();
  }

  String _subtitle(Session session) {
    if (_active != 'Overview') return _about[_active]!;
    return [
      if (session.restaurant case final r?) words(r.role),
      if (session.branch case final b?) b['name'] as String,
    ].join(' · ');
  }

  Widget _noRestaurant(Session session) {
    final error = session.restaurantsError;
    return Align(
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              session.restaurants != null
                  ? 'Add or join a restaurant first.'
                  : error ?? 'Loading…',
              style: sans(14, color: SwivtColors.text3)),
          const SizedBox(height: 16),
          if (session.restaurants != null)
            PrimaryAction(
                label: 'Go to Restaurants',
                icon: null,
                onTap: () => _go('Restaurants'))
          else if (error != null)
            OutlineAction(label: 'Try again', onTap: session.refresh),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overview = _active == 'Overview';
    final session = SessionScope.of(context);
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
                          title: overview
                              ? 'Today at ${session.restaurant?.name ?? 'your restaurant'}'
                              : _active,
                          subtitle: _subtitle(session),
                        ),
                        const SizedBox(height: 32),
                        KeyedSubtree(key: ValueKey(_active), child: _section(session)),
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

/// Up to two initials, for the avatar.
String _initials(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .take(2)
    .map((w) => w.characters.first.toUpperCase())
    .join();

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(dayText(DateTime.now()),
              style: sans(14, color: SwivtColors.text3)),
          const SizedBox(height: 6),
          Text(title, style: sans(28, weight: FontWeight.w500, height: 1.25)),
          const SizedBox(height: 6),
          Text(subtitle, style: sans(14, color: SwivtColors.text3)),
        ],
      );
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.active, required this.onSelect});
  final String active;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final restaurant = SessionScope.of(context).restaurant;
    final groups = [
      for (final (label, links) in _groups)
        (label, links.where((l) => _offered(l.$2, restaurant)).toList()),
    ];
    return Container(
      width: 256,
      decoration: const BoxDecoration(
        color: SwivtColors.sidebar,
        border: Border(right: BorderSide(color: Color(0x141C1A17))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 16, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Align(
                      alignment: Alignment.centerLeft, child: BrandMark()),
                ),
                SizedBox(height: 16),
                _RestaurantPicker(),
                SizedBox(height: 8),
                _BranchPicker(),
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
                  for (final (label, links) in groups)
                    if (links.isNotEmpty) ...[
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

/// A box in the sidebar saying what is being worked on, and switching to
/// another when there are several.
class _Picker extends StatelessWidget {
  const _Picker({
    required this.icon,
    required this.label,
    required this.value,
    required this.tooltip,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final String value;
  final String tooltip;

  /// By id, the name and a line under it.
  final Map<int, (String, String)> options;
  final int? selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final several = options.length > 1;
    final card = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: SwivtColors.sidebar,
        borderRadius: BorderRadius.circular(SwivtRadius.control),
        border: Border.all(color: SwivtColors.lineStrong),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: SwivtColors.text3),
          const SizedBox(width: 10),
          Expanded(child: _lines(label, value, labelFirst: true)),
          if (several)
            const Icon(LucideIcons.chevronsUpDown,
                size: 14, color: SwivtColors.text3),
        ],
      ),
    );
    if (!several) return card;
    return PopupMenuButton<int>(
      tooltip: tooltip,
      color: Colors.white,
      position: PopupMenuPosition.under,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final MapEntry(key: id, value: (name, about)) in options.entries)
          PopupMenuItem(
            value: id,
            child: SizedBox(
              width: 200,
              child: Row(
                children: [
                  Expanded(child: _lines(about, name)),
                  if (id == selected)
                    const Icon(LucideIcons.check,
                        size: 14, color: SwivtColors.ink),
                ],
              ),
            ),
          ),
      ],
      child: card,
    );
  }

  static Widget _lines(String small, String name, {bool labelFirst = false}) {
    final texts = [
      if (small.isNotEmpty)
        Text(small,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sans(12, color: SwivtColors.text3, height: 1.3)),
      Text(name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: sans(13, weight: FontWeight.w500, height: 1.3)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: labelFirst ? texts : texts.reversed.toList(),
    );
  }
}

class _RestaurantPicker extends StatelessWidget {
  const _RestaurantPicker();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final mine = session.restaurants;
    final now = session.restaurant;
    return _Picker(
      icon: LucideIcons.store,
      label: now == null ? 'Restaurant' : 'Restaurant · ${words(now.role)}',
      value: mine == null
          ? (session.restaurantsError == null ? 'Loading…' : 'Couldn’t load')
          : now?.name ?? 'No restaurant yet',
      tooltip: 'Switch restaurant',
      options: {
        for (final r in mine ?? const <MyRestaurant>[])
          r.id: (r.name, words(r.role)),
      },
      selected: now?.id,
      onSelected: session.choose,
    );
  }
}

/// Only the branches this member may work at.
class _BranchPicker extends StatelessWidget {
  const _BranchPicker();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    if (session.restaurant == null) return const SizedBox();
    final all = session.branches;
    final now = session.branch;
    final failed = all == null && session.branchesError != null;
    final picker = _Picker(
      icon: LucideIcons.mapPin,
      label: now != null && now['is_active'] != true ? 'Branch · Off' : 'Branch',
      value: all == null
          ? (failed ? 'Couldn’t load. Try again' : 'Loading…')
          : now?['name'] as String? ?? 'No branch yet',
      tooltip: 'Switch branch',
      options: {
        for (final b in all ?? const <Json>[])
          b['id'] as int: (
            b['name'] as String,
            b['is_active'] == true ? b['city'] as String? ?? '' : 'Off',
          ),
      },
      selected: now?['id'] as int?,
      onSelected: session.chooseBranch,
    );
    return failed ? Tap(onTap: session.loadBranches, child: picker) : picker;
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
    final session = SessionScope.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 0, 0),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                color: SwivtColors.raised, shape: BoxShape.circle),
            child: Text(_initials(session.name),
                style: sans(12, weight: FontWeight.w500)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(session.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(13, weight: FontWeight.w500, height: 1.2)),
                Text(session.contact,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(12, color: SwivtColors.text3, height: 1.2)),
              ],
            ),
          ),
          Tooltip(
            message: 'Sign out',
            child: Tap(
              key: const ValueKey('sign-out'),
              onTap: session.signOut,
              radius: SwivtRadius.control,
              hoverColor: SwivtColors.raised,
              child: const SizedBox.square(
                dimension: 32,
                child: Icon(LucideIcons.logOut,
                    size: 16, color: SwivtColors.text3),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
