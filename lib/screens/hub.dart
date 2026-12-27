import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/api.dart';
import '../data/session.dart';
import '../theme/swivt_theme.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import '../widgets/live.dart';
import '../widgets/skeleton.dart';
import 'sections/administrators.dart';
import 'sections/branches_page.dart';
import 'sections/deliveries.dart';
import 'sections/institutions.dart';
import 'sections/menu_page.dart';
import 'sections/money.dart';
import 'sections/operations.dart';
import 'sections/orders.dart';
import 'sections/overview_page.dart';
import 'sections/payments_admin.dart';
import 'sections/restaurants_page.dart';
import 'sections/review.dart';
import 'sections/rider_money.dart';
import 'sections/riders.dart';
import 'sections/settings_page.dart';
import 'sections/team_page.dart';
import 'sections/work.dart';
import 'workspaces.dart';

/// The groups this user is offered in the open workspace.
List<(String, List<Section>)> _offered(Session session) {
  final restaurant = session.restaurant;
  return [
    for (final (label, links) in sections[session.workspace]!)
      (
        label,
        [
          for (final l in links)
            if (l.need == null || restaurant == null || restaurant.can(l.need!))
              l,
        ],
      ),
  ];
}

/// The open workspace: a fixed sidebar and a scrolling main area.
class Hub extends StatefulWidget {
  const Hub({super.key});

  @override
  State<Hub> createState() => _HubState();
}

class _HubState extends State<Hub> {
  String _chosen = 'Overview';

  /// Switching workspace or restaurant can leave the section that was open
  /// behind.
  Section get _active =>
      [
        for (final (_, links) in _offered(SessionScope.of(context))) ...links,
        settingsSection,
      ].firstWhere(
        (l) => l.name == _chosen,
        orElse: () =>
            sections[SessionScope.of(context).workspace]!.first.$2.first,
      );

  final _scroll = ScrollController();

  /// Orders waiting for an answer at the branch being worked at, watched from
  /// every section because nobody can be asked to keep Orders open.
  int _newOrders = 0;
  String? _watched;
  Timer? _watch;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = SessionScope.of(context);
    final restaurant = session.restaurant;
    final branch = session.branch?['id'] as int?;
    final path =
        session.workspace == Workspace.restaurant &&
            restaurant != null &&
            branch != null &&
            restaurant.can(Can.manageOrders)
        ? ordersPath(restaurant, branch)
        : null;
    if (path == _watched) return;
    _watched = path;
    _newOrders = 0;
    _watch?.cancel();
    if (path == null) return;
    _countNew(first: true);
    _watch = Timer.periodic(ordersEvery, (_) => _countNew());
  }

  Future<void> _countNew({bool first = false}) async {
    final path = _watched;
    final int count;
    try {
      count = await SessionScope.read(
        context,
      ).count('$path?status[]=pending');
    } catch (_) {
      return; // The next one may work, and the page itself says what is wrong.
    }
    if (!mounted || path != _watched || count == _newOrders) return;
    if (count > _newOrders && !first) {
      SystemSound.play(SystemSoundType.alert);
      if (_chosen != 'Orders') {
        showToast(ScaffoldMessenger.of(context), 'A new order has come in');
      }
    }
    setState(() => _newOrders = count);
  }

  void _go(String section) {
    if (section == _chosen) return;
    setState(() => _chosen = section);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _openWorkspace(Workspace workspace) {
    _go('Overview');
    SessionScope.read(context).openWorkspace(workspace);
  }

  @override
  void dispose() {
    _watch?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Widget _section(Session session) {
    final active = _active;
    if (active.soon case (final title, final text)) {
      return ComingSoon(icon: active.icon, title: title, text: text);
    }
    if (active == settingsSection) return const SettingsPage();
    return switch (session.workspace) {
      Workspace.restaurant => _restaurantSection(session, active.name),
      Workspace.operations => switch (active.name) {
        'Restaurants' => const OperationsRestaurants(),
        'Applications' => const ReviewApplications(),
        'Institutions' => const OperationsInstitutions(),
        'Delivery limits' => const DeliveryLimits(),
        'Lists' => const ReferenceLists(),
        'Riders' => const OperationsRiders(),
        'Deliveries' => const OperationsDeliveries(),
        'Delivery alerts' => const DeliveryAlerts(),
        'Rider activity' => const RiderActivity(),
        'Rider cases' => const RiderCases(),
        'Rider pay' => const RiderPay(),
        'Alerts' => const PaymentAlerts(),
        'Payments' => const OperationsPayments(),
        'Refunds' => const OperationsRefunds(),
        'Unmatched money' => const UnmatchedMoney(),
        'Reports' => const PaymentReports(),
        'Administrators' => const Administrators(),
        _ => OperationsOverview(onNavigate: _go),
      },
      Workspace.work => _workSection(session, active.name),
      Workspace.catering => const SizedBox(),
    };
  }

  Widget _restaurantSection(Session session, String section) {
    if (section == 'Restaurants') return const RestaurantsPage();
    final restaurant = session.restaurant;
    if (restaurant == null) return _noRestaurant(session, section);
    return KeyedSubtree(
      key: ValueKey(restaurant.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (restaurant.status != 'active') ...[
            InlineNotice(
              'DumaBuy has marked this restaurant as ${restaurant.status}, so you can look but not change anything.',
            ),
            const SizedBox(height: 24),
          ],
          switch (section) {
            'Orders' => OrdersPage(restaurant: restaurant),
            'Payments' => RestaurantPayments(restaurant: restaurant),
            'Refunds' => RestaurantRefunds(restaurant: restaurant),
            'Menu' => MenuPage(restaurant: restaurant),
            'Team' => TeamPage(
              title: 'Your team',
              path: 'restaurants/${restaurant.id}',
              roles: restaurant.manageableRoles,
            ),
            'Branches' => BranchesPage(restaurant: restaurant),
            _ => OverviewPage(restaurant: restaurant, onNavigate: _go),
          },
        ],
      ),
    );
  }

  /// Any other page, while what it belongs to loads.
  static const _pageSkeleton = [
    OpsToolbar(title: 'Your team', actions: [Bone(width: 110)]),
    SizedBox(height: 25),
    SkeletonRows(),
  ];

  Widget _workSection(Session session, String section) {
    final institution = session.institution;
    if (institution == null) {
      final error = session.restaurantsError;
      if (error == null) {
        return Skeleton(
          section == 'Overview' ? const [SkeletonFigures(2)] : _pageSkeleton,
        );
      }
      return Text(error, style: sans(14, color: SwivtColors.text3));
    }
    return KeyedSubtree(
      key: ValueKey(institution.id),
      child: section == 'Members'
          ? MembersPage(institution: institution)
          : WorkOverview(institution: institution, onNavigate: _go),
    );
  }

  (String, String) _heading(Session session) {
    final active = _active;
    if (active.name != 'Overview') return (active.name, active.about);
    return switch (session.workspace) {
      Workspace.restaurant => (
        'Today at ${session.restaurant?.name ?? 'your restaurant'}',
        [
          if (session.restaurant case final r?) words(r.role),
          if (session.branch case final b?) b['name'] as String,
        ].join(' · '),
      ),
      Workspace.operations => (
        'DumaBuy operations',
        'Restaurants, applications and how delivery works',
      ),
      Workspace.work => (
        session.institution?.name ?? 'Your organisation',
        words(session.institution?.role ?? ''),
      ),
      Workspace.catering => ('Catering', active.about),
    };
  }

  Widget _noRestaurant(Session session, String section) {
    final error = session.restaurantsError;
    if (session.restaurants == null && error == null) {
      return Skeleton(
        section == 'Overview' ? overviewSkeleton(4) : _pageSkeleton,
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            session.restaurants != null
                ? 'Add or join a restaurant first.'
                : error!,
            style: sans(14, color: SwivtColors.text3),
          ),
          const SizedBox(height: 16),
          if (session.restaurants != null)
            PrimaryAction(
              label: 'Go to Restaurants',
              icon: null,
              onTap: () => _go('Restaurants'),
            )
          else if (error != null)
            OutlineAction(label: 'Try again', onTap: session.refresh),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final active = _active.name;
    final (title, subtitle) = _heading(session);
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Sidebar(
            newOrders: _newOrders,
            active: active,
            onSelect: _go,
            onWorkspace: _openWorkspace,
          ),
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
                        _PageHeader(title: title, subtitle: subtitle),
                        const SizedBox(height: 32),
                        KeyedSubtree(
                          key: ValueKey((session.workspace, active)),
                          child: _section(session),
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
      Text(dayText(DateTime.now()), style: sans(14, color: SwivtColors.text3)),
      const SizedBox(height: 6),
      Text(title, style: sans(28, weight: FontWeight.w500, height: 1.25)),
      const SizedBox(height: 6),
      Text(subtitle, style: sans(14, color: SwivtColors.text3)),
    ],
  );
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.newOrders,
    required this.active,
    required this.onSelect,
    required this.onWorkspace,
  });
  final int newOrders;
  final String active;
  final ValueChanged<String> onSelect;
  final ValueChanged<Workspace> onWorkspace;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final workspace = session.workspace;
    final groups = _offered(session);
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
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: BrandMark(),
                  ),
                ),
                const SizedBox(height: 16),
                if (session.workspaces.length > 1 ||
                    workspace != Workspace.restaurant)
                  _Picker(
                    icon: LucideIcons.layers,
                    label: 'Workspace',
                    value: workspace.label,
                    tooltip: 'Switch workspace',
                    options: {
                      for (final w in session.workspaces)
                        w.index: (w.label, ''),
                    },
                    selected: workspace.index,
                    onSelected: (i) => onWorkspace(Workspace.values[i]),
                  ),
                if (workspace == Workspace.restaurant) ...[
                  if (session.workspaces.length > 1) const SizedBox(height: 8),
                  const _RestaurantPicker(),
                  const SizedBox(height: 8),
                  const _BranchPicker(),
                ],
                if (workspace == Workspace.work) ...[
                  const SizedBox(height: 8),
                  const _InstitutionPicker(),
                ],
              ],
            ),
          ),
          Expanded(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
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
                        child: Text(
                          label,
                          style: sans(12, color: SwivtColors.text3),
                        ),
                      ),
                      for (final Section(:icon, name: item) in links)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: _NavButton(
                            key: ValueKey('nav-$item'),
                            icon: icon,
                            label: item,
                            badge: item == 'Orders' ? newOrders : 0,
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

  /// Null while it loads.
  final String? value;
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
            const Icon(
              LucideIcons.chevronsUpDown,
              size: 14,
              color: SwivtColors.text3,
            ),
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
                    const Icon(
                      LucideIcons.check,
                      size: 14,
                      color: SwivtColors.ink,
                    ),
                ],
              ),
            ),
          ),
      ],
      child: card,
    );
  }

  static Widget _lines(String small, String? name, {bool labelFirst = false}) {
    final nameText = Text(
      name ?? 'A name here',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: sans(13, weight: FontWeight.w500, height: 1.3),
    );
    final texts = [
      if (small.isNotEmpty)
        Text(
          small,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: sans(12, color: SwivtColors.text3, height: 1.3),
        ),
      name == null ? Skeleton([nameText]) : nameText,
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
          ? (session.restaurantsError == null ? null : 'Couldn’t load')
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

class _InstitutionPicker extends StatelessWidget {
  const _InstitutionPicker();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final now = session.institution;
    return _Picker(
      icon: LucideIcons.building2,
      label: now == null ? 'Organisation' : 'Organisation · ${words(now.role)}',
      value: now?.name,
      tooltip: 'Switch organisation',
      options: {
        for (final i in session.institutions ?? const <MyInstitution>[])
          i.id: (i.name, words(i.role)),
      },
      selected: now?.id,
      onSelected: session.chooseInstitution,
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
      label: now != null && now['is_active'] != true
          ? 'Branch · Off'
          : 'Branch',
      value: all == null
          ? (failed ? 'Couldn’t load. Try again' : null)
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
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final bool active;

  /// How many things wait there. Not shown for none.
  final int badge;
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
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(13,
                        weight: active ? FontWeight.w500 : FontWeight.w400)),
              ),
              if (badge > 0)
                Container(
                  key: ValueKey('badge-$label'),
                  constraints: const BoxConstraints(minWidth: 20),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  alignment: Alignment.center,
                  height: 20,
                  decoration: BoxDecoration(
                    color: SwivtColors.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('$badge',
                      style: sans(12,
                          weight: FontWeight.w500,
                          color: SwivtColors.accentInk,
                          height: 1.2,
                          tabular: true)),
                ),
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
              color: SwivtColors.raised,
              shape: BoxShape.circle,
            ),
            child: Text(
              _initials(session.name),
              style: sans(12, weight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sans(13, weight: FontWeight.w500, height: 1.2),
                ),
                Text(
                  session.contact,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sans(12, color: SwivtColors.text3, height: 1.2),
                ),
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
                child: Icon(
                  LucideIcons.logOut,
                  size: 16,
                  color: SwivtColors.text3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
