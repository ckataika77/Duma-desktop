import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';

const _roleHelp = {
  'owner': 'Everything, including the restaurant’s profile and money',
  'manager': 'Branches, team, menu and orders',
  'cashier': 'Orders, pausing orders and what is sold out',
  'kitchen': 'Preparing orders and what is sold out',
  'dispatcher': 'Sending orders out',
};

/// Who works at the restaurant, and invitations that are still open.
class TeamPage extends StatelessWidget {
  const TeamPage({super.key, required this.restaurant});
  final MyRestaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    if (!restaurant.can(Can.manageStaff)) {
      return const FormIntro('Only owners and managers can see the team.');
    }
    final path = 'restaurants/${restaurant.id}';
    return ApiView(
      load: () => Future.wait([
        session.list('$path/members'),
        session.list('$path/invitations'),
        session.list('$path/branches'),
      ]),
      builder: (context, data, reload) {
        final [members, invitations, branchList] = data;
        final branches = {
          for (final b in branchList) b['id'] as int: b['name'] as String,
        };
        String covers(Json x) {
          final ids = (x['branch_ids'] as List? ?? const []).cast<int>();
          return ids.isEmpty
              ? 'All branches'
              : ids.map((id) => branches[id] ?? 'Another branch').join(', ');
        }

        Future<void> open(String title, Widget form) async {
          await showSwivtDialog<bool>(context,
              title: title, builder: (_) => form);
          reload();
        }

        final pending =
            invitations.where((i) => i['status'] == 'pending').toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OpsToolbar(title: 'Your team', actions: [
              PrimaryAction(
                  label: 'Invite',
                  onTap: () => open('Invite someone',
                      _AccessForm(restaurant, branches))),
            ]),
            const SizedBox(height: 25),
            RowsPanel(rows: [
              for (final m in members)
                LiveRow(
                  title: '${m['user']['name'] ?? 'No name'}'
                      '${m['user']['id'] == session.user['id'] ? ' (you)' : ''}',
                  subtitle: '${words(m['role'] as String)} · ${covers(m)}',
                  trailing: [
                    StatusLabel(words(m['status'] as String),
                        good: m['status'] == 'active'),
                  ],
                  onTap: restaurant.manageableRoles.contains(m['role']) &&
                          m['user']['id'] != session.user['id']
                      ? () => open('${m['user']['name']}',
                          _AccessForm(restaurant, branches, member: m))
                      : null,
                ),
            ]),
            const SizedBox(height: 28),
            const PartHeading('Open invitations'),
            RowsPanel(
              empty: 'No open invitations.',
              rows: [
                for (final i in pending)
                  LiveRow(
                    title: i['target'] as String,
                    subtitle: '${words(i['role'] as String)} · ${covers(i)} · '
                        'expires ${whenText(i['expires_at'])}',
                    trailing: [
                      IconAction(LucideIcons.trash2, 'Cancel this invitation',
                          () async {
                        if (await act(
                            context,
                            () => session.call(
                                'DELETE', '$path/invitations/${i['id']}'),
                            done: 'Invitation cancelled')) {
                          reload();
                        }
                      }),
                    ],
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Invites someone, or changes what [member] may do.
class _AccessForm extends StatefulWidget {
  const _AccessForm(this.restaurant, this.branches, {this.member});
  final MyRestaurant restaurant;
  final Map<int, String> branches;
  final Json? member;

  @override
  State<_AccessForm> createState() => _AccessFormState();
}

class _AccessFormState extends State<_AccessForm> with ApiForm {
  final _target = TextEditingController();
  late String _role = widget.member?['role'] as String? ??
      (widget.restaurant.manageableRoles.contains('cashier')
          ? 'cashier'
          : widget.restaurant.manageableRoles.first);
  late List<int> _branches =
      (widget.member?['branch_ids'] as List? ?? const []).cast<int>();

  String get _path => 'restaurants/${widget.restaurant.id}';

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() => send(() {
        final session = SessionScope.read(context);
        final member = widget.member;
        if (member != null) {
          return session.call('PATCH', '$_path/members/${member['id']}',
              {'role': _role, 'branch_ids': _branches});
        }
        final target = _target.text.trim();
        return session.call('POST', '$_path/invitations', {
          'channel': target.contains('@') ? 'email' : 'phone',
          'target': target,
          'role': _role,
          'branch_ids': _branches,
        });
      });

  Future<void> _member(String method, String action) => send(() =>
      SessionScope.read(context)
          .call(method, '$_path/members/${widget.member!['id']}$action'));

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    final suspended = member?['status'] == 'suspended';
    final roles = {
      for (final r in widget.restaurant.manageableRoles) words(r): r,
    };
    return ProductForm(
      formKey: formKey,
      children: [
        if (member == null) ...[
          const FormIntro(
              'They get a code to enter in DumaBuy after signing in with this email or phone number.'),
          SwivtInput(
            label: 'Email or phone number',
            controller: _target,
            autofocus: true,
            validator: (v) => v!.contains('@')
                ? validEmail(v)
                : RegExp(r'^\+?[0-9 ]{9,16}$').hasMatch(v.trim())
                    ? null
                    : 'Enter an email or a phone number',
          ),
        ],
        SwivtSelect(
          label: 'Role',
          value: words(_role),
          options: roles.keys.toList(),
          onChanged: (v) => setState(() => _role = roles[v]!),
        ),
        FormIntro(_roleHelp[_role] ?? ''),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Branches',
                style: sans(13,
                    weight: FontWeight.w500, color: SwivtColors.text2)),
            const SizedBox(height: 4),
            CheckList(
              options: widget.branches,
              selected: _branches,
              onChanged: (v) => setState(() => _branches = v),
            ),
            const SizedBox(height: 4),
            FormIntro(_branches.isEmpty
                ? 'None ticked: every branch, including new ones.'
                : 'Only the ticked branches.'),
          ],
        ),
        if (error != null) InlineError(error!),
        FormSubmit(
            label: member == null ? 'Send invitation' : 'Save',
            busy: busy,
            onPressed: _save),
        if (member != null)
          Row(
            children: [
              OutlineAction(
                label: suspended ? 'Let back in' : 'Suspend',
                onTap: () =>
                    _member('POST', suspended ? '/reinstate' : '/suspend'),
              ),
              const SizedBox(width: 8),
              OutlineAction(
                label: 'Remove from team',
                onTap: () async {
                  if (await confirm(context,
                          title: 'Remove ${member['user']['name']}?',
                          text:
                              'They lose access straight away. You can invite them again later.',
                          action: 'Remove') &&
                      mounted) {
                    await _member('DELETE', '');
                  }
                },
              ),
            ],
          ),
      ],
    );
  }
}
