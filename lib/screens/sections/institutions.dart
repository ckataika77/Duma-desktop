import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';

/// Makes someone an owner of a restaurant or a manager of an institution, by
/// their account number. Closes with true.
class TopRoleForm extends StatefulWidget {
  const TopRoleForm({super.key, required this.path, required this.role});

  /// Where the API takes them, such as `admin/restaurants/8/owners`.
  final String path;

  /// What they become: `owner` or `manager`.
  final String role;

  @override
  State<TopRoleForm> createState() => _TopRoleFormState();
}

class _TopRoleFormState extends State<TopRoleForm> with ApiForm {
  final _person = TextEditingController();

  @override
  void dispose() {
    _person.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          const FormIntro(accountNumberHelp),
          SwivtInput(
              label: 'Account number',
              controller: _person,
              numeric: true,
              autofocus: true),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Make them ${widget.role == 'owner' ? 'an' : 'a'} '
                '${widget.role}',
            busy: busy,
            onPressed: () => send(() => SessionScope.read(context).call(
                'POST', widget.path, {'user_id': int.parse(_person.text)})),
          ),
        ],
      );
}

/// Where an administrator gets someone's account number from.
const accountNumberHelp =
    'Ask them for their account number. It’s in this app under Settings, '
    'Account. They need a verified email or phone number.';

/// Adding institutions and changing one.
///
/// The API can't list institutions for an administrator, or show one, so an
/// existing one is opened by its number and what is known of it comes from
/// the last change.
class OperationsInstitutions extends StatefulWidget {
  const OperationsInstitutions({super.key});

  @override
  State<OperationsInstitutions> createState() => _OperationsInstitutionsState();
}

class _OperationsInstitutionsState extends State<OperationsInstitutions> {
  final _key = GlobalKey<FormState>();
  final _number = TextEditingController();
  int? _id;

  /// What the API said about it last; null until something is changed.
  Json? _now;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final made = await showSwivtDialog<Json>(context,
        title: 'Add an institution', builder: (_) => const _NewInstitution());
    if (made == null || !mounted) return;
    showToast(ScaffoldMessenger.of(context), '${made['name']} added');
    setState(() {
      _now = made;
      _id = made['id'] as int;
      _number.text = '$_id';
    });
  }

  void _find() {
    if (!_key.currentState!.validate()) return;
    final id = int.parse(_number.text);
    if (id == _id) return;
    setState(() {
      _id = id;
      _now = null;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OpsToolbar(title: 'Institutions', actions: [
            PrimaryAction(label: 'Add institution', onTap: _add),
          ]),
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: ProductForm(
              formKey: _key,
              panel: true,
              children: [
                const FormHeading('Change an institution'),
                const FormIntro(
                    'DumaBuy can’t list institutions yet, so open one by its number. You see it when you add one.'),
                SwivtInput(
                    label: 'Institution number',
                    controller: _number,
                    numeric: true,
                    onSubmitted: (_) => _find()),
                FormSubmit(label: 'Open', onPressed: _find),
              ],
            ),
          ),
          if (_id case final id?) ...[
            const SizedBox(height: 28),
            _Institution(
              key: ValueKey(id),
              id: id,
              now: _now,
              onChanged: (j) => setState(() => _now = j),
            ),
          ],
        ],
      );
}

class _Institution extends StatelessWidget {
  const _Institution(
      {super.key, required this.id, required this.now, required this.onChanged});
  final int id;
  final Json? now;
  final ValueChanged<Json> onChanged;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'admin/institutions/$id';
    final name = now?['name'] as String? ?? 'Institution $id';
    final status = now?['status'] as String?;
    final exclusive = now?['exclusive_membership'] as bool?;

    Widget change(String to, String label, String text) => OutlineAction(
          label: label,
          onTap: () => askWhy(context,
              title: '$label $name?',
              text: text,
              action: label,
              done: '$name is now $to',
              max: 100,
              optional: true,
              request: (why) async {
            final reply = await session
                .call('PATCH', '$path/status', {'status': to, 'reason': why});
            onChanged(reply['data'] as Json);
          }),
        );

    Widget membership(bool to, String label, String done) => OutlineAction(
          label: label,
          onTap: () async {
            if (!await confirm(context,
                title: to ? 'Make membership exclusive?' : 'Make membership open?',
                text: to
                    ? 'Members can’t belong to another exclusive institution.'
                    : 'Members can belong to other institutions too.',
                action: 'Change it',
                keep: 'Keep as it is')) {
              return;
            }
            if (!context.mounted) return;
            await act(context, () async {
              final reply = await session.call(
                  'PATCH', '$path/exclusivity', {'exclusive_membership': to});
              onChanged(reply['data'] as Json);
            }, done: done);
          },
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpsToolbar(title: name, actions: [
          if (status != null)
            StatusLabel(words(status), good: status == 'active'),
        ]),
        const SizedBox(height: 16),
        RowsPanel(rows: [
          LiveRow(
            title: 'Status',
            subtitle: status == null ? 'Not known yet' : words(status),
            trailing: [
              if (status != 'active')
                change('active', 'Activate', 'Its people can use it again.'),
              if (status != 'suspended')
                change('suspended', 'Suspend',
                    'Its people can’t use it until you activate it again.'),
              if (status != 'closed')
                change('closed', 'Close',
                    'Use this when an institution has left DumaBuy.'),
            ],
          ),
          LiveRow(
            title: 'Membership',
            subtitle: switch (exclusive) {
              null => 'Not known yet',
              true => 'Members can’t belong to another exclusive institution',
              false => 'Members can belong to other institutions too',
            },
            trailing: [
              if (exclusive != true)
                membership(true, 'Make exclusive', 'Membership is exclusive'),
              if (exclusive != false)
                membership(false, 'Make open', 'Membership is open'),
            ],
          ),
          LiveRow(
            title: 'People',
            subtitle: 'An institution always keeps at least one manager',
            trailing: [
              OutlineAction(
                label: 'Add manager',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  if (await showSwivtDialog<bool>(context,
                          title: 'Add a manager to $name',
                          builder: (_) => TopRoleForm(
                              path: '$path/managers', role: 'manager')) ==
                      true) {
                    showToast(messenger, 'Manager added');
                  }
                },
              ),
              OutlineAction(
                label: 'Remove member',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  if (await showSwivtDialog<bool>(context,
                          title: 'Remove a member from $name',
                          builder: (_) => _RemoveMember(path)) ==
                      true) {
                    showToast(messenger, 'Member removed');
                  }
                },
              ),
            ],
          ),
        ]),
      ],
    );
  }
}

class _RemoveMember extends StatefulWidget {
  const _RemoveMember(this.path);
  final String path;

  @override
  State<_RemoveMember> createState() => _RemoveMemberState();
}

class _RemoveMemberState extends State<_RemoveMember> with ApiForm {
  final _member = TextEditingController();

  @override
  void dispose() {
    _member.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          const FormIntro(
              'Ask one of its managers for the membership number. They see it when they open the member. They can also remove people themselves.'),
          SwivtInput(
              label: 'Membership number',
              controller: _member,
              numeric: true,
              autofocus: true),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Remove member',
            busy: busy,
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final number = int.parse(_member.text);
              if (!await confirm(context,
                  title: 'Remove member $number?',
                  text:
                      'They lose access straight away. Check the number, as their name isn’t shown here.',
                  action: 'Remove',
                  keep: 'Keep them')) {
                return;
              }
              if (!context.mounted) return;
              await send(() => SessionScope.read(context)
                  .call('DELETE', '${widget.path}/members/$number'));
            },
          ),
        ],
      );
}

/// Closes with what the API made.
class _NewInstitution extends StatefulWidget {
  const _NewInstitution();

  @override
  State<_NewInstitution> createState() => _NewInstitutionState();
}

class _NewInstitutionState extends State<_NewInstitution> with ApiForm {
  final _name = TextEditingController();
  final _type = TextEditingController();
  final _manager = TextEditingController();
  bool _exclusive = false;
  Json? _made;

  @override
  void dispose() {
    _name.dispose();
    _type.dispose();
    _manager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtInput(
              label: 'Name',
              controller: _name,
              autofocus: true,
              validator: maxLength(150)),
          SwivtInput(
              label: 'Type (optional)',
              controller: _type,
              optional: true,
              hint: 'Company, school, hospital',
              validator: maxLength(50)),
          SwivtInput(
              label: 'Manager’s account number',
              controller: _manager,
              numeric: true),
          const FormIntro(accountNumberHelp),
          Align(
            alignment: Alignment.centerLeft,
            child: SwivtSwitch('Members can’t join another exclusive one',
                _exclusive, (v) => setState(() => _exclusive = v)),
          ),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Add institution',
            busy: busy,
            onPressed: () => send(
              () async {
                final reply = await SessionScope.read(context)
                    .call('POST', 'admin/institutions', {
                  'name': _name.text.trim(),
                  'type': textOrNull(_type),
                  'exclusive_membership': _exclusive,
                  'manager_user_id': int.parse(_manager.text),
                });
                _made = reply['data'] as Json;
              },
              then: () => Navigator.of(context).pop(_made),
            ),
          ),
        ],
      );
}
