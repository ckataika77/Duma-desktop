import 'package:flutter/material.dart';
import 'package:duma_desktop/shared/widgets/status_badge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/data/models/restaurant.dart';
import 'package:duma_desktop/providers/restaurant_providers.dart';
import 'package:duma_desktop/providers/session_provider.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'package:duma_desktop/shared/widgets/async_view.dart';
import 'package:duma_desktop/shared/widgets/common.dart';

/// Circular initials avatar (`.person-avatar`).
class PersonAvatar extends StatelessWidget {
  const PersonAvatar(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
            color: SwivtColors.raised, shape: BoxShape.circle),
        child: Text(text,
            style: sans(12, weight: FontWeight.w500, color: SwivtColors.text2)),
      );
}

/// The restaurant's members and pending invitations, from
/// `GET /restaurants/{id}/members` and `.../invitations`.
class TeamPage extends ConsumerWidget {
  const TeamPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurant = ref.watch(currentRestaurantProvider);
    if (restaurant == null) return const NoRestaurantPanel();
    final branches = ref.watch(branchesProvider(restaurant.id)).value ?? const [];
    final me = ref.watch(currentUserProvider)?.id;

    return AsyncView<Team?>(
      value: ref.watch(teamProvider(restaurant.id)),
      loading: 'Loading your team',
      onRetry: () => ref.invalidate(teamProvider(restaurant.id)),
      data: (team) {
        if (team == null) {
          return const EmptyPanel(
            icon: LucideIcons.lock,
            title: 'Your role cannot see the team',
            message: 'Only owners and managers can see who has access.',
          );
        }
        final pending =
            team.invitations.where((i) => i.status == 'pending').toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Members · ${team.members.length}',
                style: sans(15, weight: FontWeight.w500)),
            const SizedBox(height: 12),
            if (team.members.isEmpty)
              const EmptyPanel(
                  icon: LucideIcons.usersRound,
                  title: 'No members',
                  message: 'Nobody has access to this restaurant yet.')
            else
              _rows([
                for (final m in team.members)
                  _Row(
                    leading: PersonAvatar(m.initials),
                    title: m.userId == me ? '${m.name} (you)' : m.name,
                    subtitle: _branchText(m.branchIds, branches),
                    role: roleLabel(m.role),
                    status: statusLabel(m.status),
                    tone: switch (m.status) {
                      'active' => BadgeTone.positive,
                      'suspended' => BadgeTone.negative,
                      _ => BadgeTone.waiting,
                    },
                  ),
              ]),
            if (pending.isNotEmpty) ...[
              const SizedBox(height: 28),
              Text('Pending invitations · ${pending.length}',
                  style: sans(15, weight: FontWeight.w500)),
              const SizedBox(height: 12),
              _rows([
                for (final i in pending)
                  _Row(
                    leading: const PersonAvatar('@'),
                    title: i.target,
                    subtitle: i.expiresAt == null
                        ? 'Invitation sent'
                        : 'Expires ${_date(i.expiresAt!)}',
                    role: roleLabel(i.role),
                    status: 'Invited',
                    tone: BadgeTone.waiting,
                  ),
              ]),
            ],
          ],
        );
      },
    );
  }

  static String _branchText(List<int> ids, List<Branch> branches) {
    if (ids.isEmpty) return 'All branches';
    final names = [
      for (final id in ids)
        branches.where((b) => b.id == id).map((b) => b.name).firstOrNull ??
            'Branch $id'
    ];
    return names.join(', ');
  }

  static String _date(DateTime d) {
    final l = d.toLocal();
    return '${l.day}/${l.month}/${l.year}';
  }

  static Widget _rows(List<Widget> rows) => Panel(
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++)
              Container(
                decoration: BoxDecoration(
                  border: i == rows.length - 1
                      ? null
                      : const Border(
                          bottom: BorderSide(color: SwivtColors.line)),
                ),
                child: rows[i],
              ),
          ],
        ),
      );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.role,
    required this.status,
    required this.tone,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final String role;
  final String status;
  final BadgeTone tone;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      overflow: TextOverflow.ellipsis,
                      style: sans(13, weight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  Text(subtitle,
                      overflow: TextOverflow.ellipsis,
                      style: sans(12, color: SwivtColors.text3)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            SizedBox(
              width: 110,
              child: Text(role, style: sans(12, color: SwivtColors.text2)),
            ),
            const SizedBox(width: 16),
            StatusBadge(status, tone: tone),
          ],
        ),
      );
}
