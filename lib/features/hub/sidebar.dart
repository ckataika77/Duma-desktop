import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/data/models/restaurant.dart';
import 'package:duma_desktop/providers/restaurant_providers.dart';
import 'package:duma_desktop/providers/session_provider.dart';
import 'package:duma_desktop/shared/widgets/common.dart';
import 'package:duma_desktop/shared/widgets/states.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'hub_section.dart';

/// The hub's fixed left column: brand, restaurant and branch pickers, the
/// sections this member is offered, Settings and the signed-in profile.
class HubSidebar extends StatelessWidget {
  const HubSidebar({
    super.key,
    required this.sections,
    required this.active,
    required this.onSelect,
  });

  /// Offered sections, in order (see [HubSection.offeredTo]).
  final List<HubSection> sections;
  final HubSection active;
  final ValueChanged<HubSection> onSelect;

  @override
  Widget build(BuildContext context) {
    final groups = [
      for (final g in HubGroup.values)
        if (g != HubGroup.footer)
          (g, sections.where((s) => s.group == g).toList()),
    ].where((g) => g.$2.isNotEmpty);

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
                SizedBox(
                  height: 32,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Align(
                        alignment: Alignment.centerLeft, child: BrandMark()),
                  ),
                ),
                SizedBox(height: 12),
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
                  for (final (group, items) in groups) ...[
                    Container(
                      height: 32,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      margin: const EdgeInsets.only(top: 4),
                      child: Text(group.label,
                          style: sans(12, color: SwivtColors.text3)),
                    ),
                    for (final s in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: _NavButton(
                          key: ValueKey(s),
                          section: s,
                          active: active == s,
                          onTap: () => onSelect(s),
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
                for (final s in sections.where((s) => s.group == HubGroup.footer))
                  _NavButton(
                    key: ValueKey(s),
                    section: s,
                    active: active == s,
                    onTap: () => onSelect(s),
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

/// A bordered sidebar control: icon, caption above a value, optional
/// chevron. Shared look for the restaurant and branch pickers.
class _PickerFace extends StatelessWidget {
  const _PickerFace({
    required this.icon,
    required this.caption,
    required this.value,
    required this.valueKey,
    this.switchable = false,
    this.muted = false,
  });

  final IconData icon;
  final String caption;
  final String value;
  final Key valueKey;
  final bool switchable;
  final bool muted;

  @override
  Widget build(BuildContext context) => Container(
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(caption,
                      overflow: TextOverflow.ellipsis,
                      style: sans(11, color: SwivtColors.text3, height: 1.3)),
                  Text(value,
                      key: valueKey,
                      overflow: TextOverflow.ellipsis,
                      style: sans(13,
                          weight: muted ? FontWeight.w400 : FontWeight.w500,
                          color: muted ? SwivtColors.text3 : SwivtColors.ink,
                          height: 1.3)),
                ],
              ),
            ),
            if (switchable)
              const Icon(LucideIcons.chevronsUpDown,
                  size: 14, color: SwivtColors.text3),
          ],
        ),
      );
}

/// The current restaurant and the member's role in it; a menu to switch
/// when the user belongs to more than one.
class _RestaurantPicker extends ConsumerWidget {
  const _RestaurantPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurants = ref.watch(restaurantsProvider);
    final current = ref.watch(currentRestaurantProvider);
    final list = restaurants.value ?? const <Restaurant>[];
    final role = current?.membership?.role;

    final (caption, value, muted) = switch (restaurants) {
      AsyncData() when current != null => (
          role == null ? 'Restaurant' : 'Restaurant · ${roleLabel(role)}',
          current.name,
          false,
        ),
      AsyncData() => ('Restaurant', 'No restaurant yet', true),
      AsyncError() => ('Restaurant', 'Could not load', true),
      _ => ('Restaurant', 'Loading…', true),
    };

    final face = _PickerFace(
      icon: LucideIcons.store,
      caption: caption,
      value: value,
      valueKey: const ValueKey('workspace-name'),
      switchable: list.length > 1,
      muted: muted,
    );
    if (list.length <= 1) return Semantics(label: 'Restaurant', child: face);

    return PopupMenuButton<int>(
      key: const ValueKey('restaurant-picker'),
      tooltip: 'Switch restaurant',
      position: PopupMenuPosition.under,
      onSelected: (id) =>
          ref.read(workspaceSelectionProvider.notifier).selectRestaurant(id),
      itemBuilder: (_) => [
        for (final r in list)
          PopupMenuItem(
            key: ValueKey('restaurant-option-${r.id}'),
            value: r.id,
            child: _OptionRow(
              title: r.name,
              subtitle: roleLabel(r.membership?.role ?? ''),
              selected: r.id == current?.id,
            ),
          ),
      ],
      child: face,
    );
  }
}

/// The branch that branch-specific work applies to. Lists only branches
/// this membership may work at (see `accessibleBranchesProvider`).
class _BranchPicker extends ConsumerWidget {
  const _BranchPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurant = ref.watch(currentRestaurantProvider);
    if (restaurant == null) return const SizedBox.shrink();
    final branches = ref.watch(accessibleBranchesProvider);
    final current = ref.watch(currentBranchProvider);
    final list = branches.value ?? const <Branch>[];

    final (value, muted) = switch (branches) {
      AsyncData() when current != null => (current.name, false),
      AsyncData() => ('No accessible branch', true),
      AsyncError() => ('Could not load branches', true),
      _ => ('Loading…', true),
    };

    final face = _PickerFace(
      icon: LucideIcons.mapPin,
      caption: current != null && !current.isActive
          ? 'Branch · inactive'
          : 'Branch',
      value: value,
      valueKey: const ValueKey('branch-name'),
      switchable: list.length > 1,
      muted: muted,
    );

    if (branches is AsyncError) {
      return Tooltip(
        message: 'Try again',
        child: Tap(
          key: const ValueKey('branch-retry'),
          onTap: () => ref.invalidate(branchesProvider(restaurant.id)),
          radius: SwivtRadius.control,
          child: face,
        ),
      );
    }
    if (list.length <= 1) return Semantics(label: 'Branch', child: face);

    return PopupMenuButton<int>(
      key: const ValueKey('branch-picker'),
      tooltip: 'Switch branch',
      position: PopupMenuPosition.under,
      onSelected: (id) => ref
          .read(workspaceSelectionProvider.notifier)
          .selectBranch(restaurant.id, id),
      itemBuilder: (_) => [
        for (final b in list)
          PopupMenuItem(
            key: ValueKey('branch-option-${b.id}'),
            value: b.id,
            child: _OptionRow(
              title: b.name,
              subtitle: b.isActive ? (b.city ?? '') : 'Inactive',
              selected: b.id == current?.id,
            ),
          ),
      ],
      child: face,
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.title,
    required this.subtitle,
    required this.selected,
  });

  final String title;
  final String subtitle;
  final bool selected;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 208,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title,
                      overflow: TextOverflow.ellipsis,
                      style: sans(13,
                          weight:
                              selected ? FontWeight.w500 : FontWeight.w400)),
                  if (subtitle.isNotEmpty)
                    Text(subtitle,
                        overflow: TextOverflow.ellipsis,
                        style: sans(11, color: SwivtColors.text3)),
                ],
              ),
            ),
            if (selected)
              const Icon(LucideIcons.check, size: 14, color: SwivtColors.ink),
          ],
        ),
      );
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    super.key,
    required this.section,
    required this.active,
    required this.onTap,
  });

  final HubSection section;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: section.label,
      excludeSemantics: true,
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
              Icon(section.icon,
                  size: 16,
                  color: active ? SwivtColors.ink : SwivtColors.text3),
              const SizedBox(width: 10),
              Text(section.label,
                  style: sans(13,
                      weight: active ? FontWeight.w500 : FontWeight.w400)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The signed-in user (from the sign-in response or `GET /me`) with a sign
/// out button.
class _Profile extends ConsumerStatefulWidget {
  const _Profile();

  @override
  ConsumerState<_Profile> createState() => _ProfileState();
}

class _ProfileState extends ConsumerState<_Profile> {
  bool _signingOut = false;

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      // Never throws; the auth gate replaces the hub once signed out.
      await ref.read(sessionProvider.notifier).logout();
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final contact = user?.primaryContact;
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
            child: Text(user?.initials ?? '',
                style: sans(12, weight: FontWeight.w500)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user?.name ?? '',
                    key: const ValueKey('profile-name'),
                    overflow: TextOverflow.ellipsis,
                    style: sans(13, weight: FontWeight.w500, height: 1.2)),
                if (contact != null)
                  Text(contact,
                      overflow: TextOverflow.ellipsis,
                      style: sans(12, color: SwivtColors.text3, height: 1.2)),
              ],
            ),
          ),
          Tooltip(
            message: 'Sign out',
            child: Semantics(
              button: true,
              label: 'Sign out',
              child: Tap(
                key: const ValueKey('sign-out'),
                onTap: _signingOut ? null : _signOut,
                radius: SwivtRadius.control,
                hoverColor: SwivtColors.raised,
                padding: const EdgeInsets.all(8),
                child: _signingOut
                    ? const InkSpinner(size: 16)
                    : const Icon(LucideIcons.logOut,
                        size: 16, color: SwivtColors.text3),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
