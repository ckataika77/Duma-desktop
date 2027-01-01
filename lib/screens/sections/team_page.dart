import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';

const _roleHelp = {
  'owner': 'Everything, including the restaurant’s profile, money and refunds',
  'manager': 'Branches, team, menu, orders and cash',
  'cashier': 'Accepting orders, cash, pausing orders and what is sold out',
  'kitchen': 'Preparing orders and what is sold out',
  'dispatcher': 'Sending deliveries out and recording their cash',
};
const _workRoleHelp = {
  'manager': 'Members, invitations and the organisation’s details',
  'member': 'Ordering with the organisation',
};

/// Who is in a restaurant or an institution, and invitations that are still
/// open.
class TeamPage extends StatelessWidget {
  const TeamPage({
    super.key,
    required this.title,
    required this.path,
    required this.roles,
    this.hasBranches = true,
  });
  final String title;

  /// The restaurant or institution in the API.
  final String path;

  /// The roles this user may give to or take from others.
  final List<String> roles;

  /// Whether people can be kept to some branches.
  final bool hasBranches;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      skeleton: const [
        OpsToolbar(title: 'Your team', actions: [Bone(width: 90)]),
        SizedBox(height: 25),
        SkeletonRows(),
        SizedBox(height: 28),
        PartHeading('Open invitations'),
        SkeletonRows(count: 1),
      ],
      load: () => Future.wait([
        session.list('$path/members'),
        session.list('$path/invitations'),
        if (hasBranches) session.list('$path/branches'),
      ]),
      builder: (context, data, reload) {
        final [members, invitations, ...rest] = data;
        final branches = {
          for (final b in rest.expand((all) => all))
            b['id'] as int: b['name'] as String,
        };
        Widget form([Json? member]) => _AccessForm(
          path,
          roles,
          hasBranches ? branches : null,
          member: member,
        );
        String covers(Json x) {
          if (!hasBranches) return '';
          final ids = (x['branch_ids'] as List? ?? const []).cast<int>();
          return ids.isEmpty
              ? ' · All branches'
              : ' · ${ids.map((id) => branches[id] ?? 'Another branch').join(', ')}';
        }

        Future<void> open(String title, Widget form) async {
          await showSwivtDialog<bool>(
            context,
            title: title,
            builder: (_) => form,
          );
          reload();
        }

        final pending = invitations
            .where((i) => i['status'] == 'pending')
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OpsToolbar(
              title: title,
              actions: [
                PrimaryAction(
                  label: 'Invite',
                  onTap: () => open('Invite someone', form()),
                ),
              ],
            ),
            const SizedBox(height: 25),
            RowsPanel(
              rows: [
                for (final m in members)
                  LiveRow(
                    title:
                        '${m['user']['name'] ?? 'No name'}'
                        '${m['user']['id'] == session.user['id'] ? ' (you)' : ''}',
                    subtitle: '${words(m['role'] as String)}${covers(m)}',
                    trailing: [
                      StatusLabel(
                        words(m['status'] as String),
                        good: m['status'] == 'active',
                      ),
                    ],
                    onTap:
                        roles.contains(m['role']) &&
                            m['user']['id'] != session.user['id']
                        ? () => open('${m['user']['name']}', form(m))
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 28),
            const PartHeading('Open invitations'),
            RowsPanel(
              empty: 'No open invitations.',
              rows: [
                for (final i in pending)
                  LiveRow(
                    title: i['target'] as String,
                    subtitle:
                        '${words(i['role'] as String)}${covers(i)} · '
                        'expires ${whenText(i['expires_at'])}',
                    trailing: [
                      IconAction(
                        LucideIcons.trash2,
                        'Cancel this invitation',
                        () async {
                          if (!await confirm(context,
                              title: 'Cancel this invitation?',
                              text: '${i['target']} can’t join with the code they were sent.',
                              action: 'Cancel invitation',
                              keep: 'Keep invitation')) {
                            return;
                          }
                          if (!context.mounted) return;
                          if (await act(
                            context,
                            () => session.call(
                              'DELETE',
                              '$path/invitations/${i['id']}',
                            ),
                            done: 'Invitation cancelled',
                          )) {
                            reload();
                          }
                        },
                      ),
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
  const _AccessForm(this.path, this.roles, this.branches, {this.member});
  final String path;
  final List<String> roles;

  /// Null where there are no branches to choose from.
  final Map<int, String>? branches;
  final Json? member;

  @override
  State<_AccessForm> createState() => _AccessFormState();
}

class _AccessFormState extends State<_AccessForm> with ApiForm {
  final _target = TextEditingController();
  late String _role =
      widget.member?['role'] as String? ??
      (widget.roles.contains('cashier') ? 'cashier' : widget.roles.first);
  late List<int> _branches = (widget.member?['branch_ids'] as List? ?? const [])
      .cast<int>();

  String get _path => widget.path;

  Json get _access => {
    'role': _role,
    // An owner always has every branch.
    if (widget.branches != null)
      'branch_ids': _role == 'owner' ? <int>[] : _branches,
  };

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() => send(() {
    final session = SessionScope.read(context);
    final member = widget.member;
    if (member != null) {
      return session.call('PATCH', '$_path/members/${member['id']}', _access);
    }
    final target = _target.text.trim();
    return session.call('POST', '$_path/invitations', {
      'channel': target.contains('@') ? 'email' : 'phone',
      'target': target,
      ..._access,
    });
  });

  Future<void> _member(String method, String action) => send(
    () => SessionScope.read(
      context,
    ).call(method, '$_path/members/${widget.member!['id']}$action'),
  );

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    final suspended = member?['status'] == 'suspended';
    final roles = {for (final r in widget.roles) words(r): r};
    return ProductForm(
      formKey: formKey,
      children: [
        if (member == null) ...[
          const FormIntro(
            'They get a code to enter in DumaBuy after signing in with this email or phone number.',
          ),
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
        FormIntro(
          (widget.branches == null ? _workRoleHelp : _roleHelp)[_role] ?? '',
        ),
        if (widget.branches case final branches? when _role != 'owner')
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Branches',
                style: sans(
                  16,
                  weight: FontWeight.w500,
                  color: SwivtColors.text2,
                ),
              ),
              const SizedBox(height: 4),
              CheckList(
                options: branches,
                selected: _branches,
                onChanged: (v) => setState(() => _branches = v),
              ),
              const SizedBox(height: 4),
              FormIntro(
                _branches.isEmpty
                    ? 'None ticked: every branch, including new ones.'
                    : 'Only the ticked branches.',
              ),
            ],
          ),
        if (member != null) FormIntro('Membership number ${member['id']}'),
        if (error != null) InlineError(error!),
        FormSubmit(
          label: member == null ? 'Send invitation' : 'Save',
          busy: busy,
          onPressed: _save,
        ),
        if (member != null)
          Row(
            children: [
              OutlineAction(
                label: suspended ? 'Let back in' : 'Suspend',
                onTap: () async {
                  if (!suspended &&
                      !await confirm(
                        context,
                        title: 'Suspend ${member['user']['name']}?',
                        text: 'They lose access until you let them back in.',
                        action: 'Suspend',
                        keep: 'Don’t suspend',
                      )) {
                    return;
                  }
                  if (!mounted) return;
                  await _member('POST', suspended ? '/reinstate' : '/suspend');
                },
              ),
              const SizedBox(width: 8),
              OutlineAction(
                label: 'Remove from team',
                onTap: () async {
                  if (await confirm(
                        context,
                        title: 'Remove ${member['user']['name']}?',
                        text:
                            'They lose access straight away. You can invite them again later.',
                        action: 'Remove',
                      ) &&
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
