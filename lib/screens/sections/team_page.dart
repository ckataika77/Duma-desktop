import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

class _Person {
  const _Person(this.name, this.email, this.role, this.status);
  final String name;
  final String email;
  final String role;
  final String status;

  String get initials =>
      name.split(' ').where((p) => p.isNotEmpty).map((p) => p[0]).join();
}

const _roles = [
  'Owner',
  'General manager',
  'Branch manager',
  'Order manager',
  'Kitchen staff',
  'Finance officer',
  'Menu manager',
];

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
            style: sans(12,
                weight: FontWeight.w500, color: SwivtColors.text2)),
      );
}

class TeamPage extends StatefulWidget {
  const TeamPage({super.key});

  @override
  State<TeamPage> createState() => _TeamPageState();
}

class _TeamPageState extends State<TeamPage> {
  final _people = <_Person>[
    const _Person('Thandi Moyo', 'thandi@example.com', 'Owner', 'Active'),
    const _Person(
        'James Phiri', 'james@example.com', 'Branch manager', 'Active'),
    const _Person(
        'Linda Zulu', 'linda@example.com', 'Finance officer', 'Invited'),
  ];

  Future<void> _edit(int? index) async {
    final existing = index == null ? null : _people[index];
    final result = await showSwivtDialog<_Person>(
      context,
      title: index == null ? 'Invite a team member' : 'Manage team access',
      builder: (_) => _PersonForm(person: existing),
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _people.add(result);
      } else {
        _people[index] = result;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpsToolbar(
          title: 'The right access for every role',
          actions: [
            PrimaryAction(
                label: 'Invite member',
                onTap: () => _edit(null)),
          ],
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFFEEF2EE),
            borderRadius: BorderRadius.circular(SwivtRadius.card),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.shieldCheck,
                  size: 25, color: Color(0xFF6E8A76)),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Permissions follow the role',
                        style: sans(15, weight: FontWeight.w500, color: const Color(0xFF354C3B))),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 750),
                      child: Text(
                        'Owners manage the workspace. Finance roles see billing. Operational roles focus on orders and menus. Permissions here are illustrative, not security enforcement.',
                        style: sans(12,
                            color: const Color(0xFF7A8C7E), height: 1.8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Panel(
          child: Column(
            children: [
              for (var i = 0; i < _people.length; i++)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  decoration: BoxDecoration(
                    border: i == _people.length - 1
                        ? null
                        : const Border(
                            bottom: BorderSide(color: SwivtColors.line)),
                  ),
                  child: Row(
                    children: [
                      PersonAvatar(_people[i].initials),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_people[i].name, style: sans(13, weight: FontWeight.w500)),
                            const SizedBox(height: 5),
                            Text(_people[i].email,
                                style: sans(12,
                                    color: SwivtColors.text3)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 100),
                        child: Text(_people[i].role,
                            style: sans(12,
                                color: SwivtColors.text2)),
                      ),
                      const SizedBox(width: 16),
                      StatusLabel(_people[i].status,
                          good: _people[i].status == 'Active'),
                      const SizedBox(width: 16),
                      OutlineAction(label: 'Manage', onTap: () => _edit(i)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PersonForm extends StatefulWidget {
  const _PersonForm({this.person});
  final _Person? person;

  @override
  State<_PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends State<_PersonForm> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.person?.name ?? '');
  late final _email = TextEditingController(text: widget.person?.email ?? '');
  late String _role = widget.person?.role ?? _roles.last;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inviting = widget.person == null;
    return ProductForm(
      formKey: _key,
      children: [
        const FormIntro(
            'Invitations and permissions are simulated, so no email is sent'),
        SwivtInput(label: 'Full name', controller: _name),
        SwivtInput(
          label: 'Email',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          validator: (v) =>
              RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v ?? '')
                  ? null
                  : 'Enter a valid email address',
        ),
        SwivtSelect(
          label: 'Workspace role',
          value: _role,
          options: _roles,
          onChanged: (v) => setState(() => _role = v),
        ),
        FormSubmit(
          label: inviting ? 'Prepare demo invitation' : 'Save role',
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.of(context).pop(_Person(
              _name.text.trim(),
              _email.text.trim(),
              _role,
              inviting ? 'Invited' : widget.person!.status,
            ));
          },
        ),
      ],
    );
  }
}
