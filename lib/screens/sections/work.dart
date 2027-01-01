import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/session.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import 'team_page.dart';

/// A company or school at a glance.
class WorkOverview extends StatelessWidget {
  const WorkOverview(
      {super.key, required this.institution, required this.onNavigate});
  final MyInstitution institution;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'institutions/${institution.id}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (institution.manages) ...[
          ApiView(
            skeleton: const [
              SkeletonFigures(2),
            ],
            load: () => Future.wait([
              session.list('$path/members'),
              session.list('$path/invitations'),
            ]),
            builder: (context, data, _) {
              final [members, invitations] = data;
              final waiting =
                  invitations.where((i) => i['status'] == 'pending').length;
              return Figures([
                Figure('Members', '${members.length}', 'in ${institution.name}',
                    () => onNavigate('Members'), icon: LucideIcons.usersRound),
                Figure('Invitations', '$waiting', 'waiting for an answer',
                    () => onNavigate('Members'), icon: LucideIcons.mail),
              ]);
            },
          ),
          const SizedBox(height: 28),
        ],
        const ComingSoon(
          icon: LucideIcons.utensils,
          title: 'Meals aren’t available yet',
          text:
              'Your meal plans and shared orders will show here once organisations can order on DumaBuy.',
        ),
      ],
    );
  }
}

/// Who belongs to the institution, and leaving it.
class MembersPage extends StatelessWidget {
  const MembersPage({super.key, required this.institution});
  final MyInstitution institution;

  Future<void> _leave(BuildContext context) async {
    if (!await confirm(context,
        title: 'Leave ${institution.name}?',
        text:
            'You lose access until someone invites you again. The last manager can’t leave.',
        action: 'Leave')) {
      return;
    }
    if (!context.mounted) return;
    final session = SessionScope.read(context);
    if (await act(
        context, () => session.call('POST', 'institutions/${institution.id}/leave'),
        done: 'You left ${institution.name}')) {
      await session.refresh();
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (institution.manages)
            TeamPage(
              title: 'Your members',
              path: 'institutions/${institution.id}',
              roles: institution.manageableRoles,
              hasBranches: false,
            )
          else
            const FormIntro('Only managers can see who else is here.'),
          const SizedBox(height: 28),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlineAction(
                label: 'Leave ${institution.name}',
                onTap: () => _leave(context)),
          ),
        ],
      );
}

/// The institution's name and kind, which its managers can change.
class InstitutionForm extends StatefulWidget {
  const InstitutionForm({super.key, required this.institution});
  final MyInstitution institution;

  @override
  State<InstitutionForm> createState() => _InstitutionFormState();
}

class _InstitutionFormState extends State<InstitutionForm> with ApiForm {
  late final _name = TextEditingController(text: widget.institution.name);
  late final _type = TextEditingController(text: widget.institution.type);

  @override
  void dispose() {
    _name.dispose();
    _type.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final institution = widget.institution;
    if (!institution.manages || institution.status != 'active') {
      return ProductForm(formKey: formKey, panel: true, children: [
        FormHeading(institution.name),
        FormIntro([
          if (institution.type.isNotEmpty) words(institution.type),
          if (institution.status != 'active') words(institution.status),
          if (!institution.manages) 'Only a manager can change these details.',
        ].join(' · ')),
      ]);
    }
    return ProductForm(
      formKey: formKey,
      panel: true,
      children: [
        const FormHeading('Organisation details'),
        SwivtInput(label: 'Name', controller: _name, validator: maxLength(150)),
        SwivtInput(
            label: 'Type (optional)',
            controller: _type,
            optional: true,
            hint: 'Company, school, hospital',
            validator: maxLength(50)),
        if (error != null) InlineError(error!),
        FormSubmit(
          label: 'Save',
          busy: busy,
          onPressed: () => send(
            () => session.call('PATCH', 'institutions/${institution.id}',
                {'name': _name.text.trim(), 'type': textOrNull(_type)}),
            then: () {
              showToast(ScaffoldMessenger.of(context), 'Details saved');
              session.refresh();
            },
          ),
        ),
      ],
    );
  }
}
