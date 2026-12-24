import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/ask.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/lists.dart';
import '../../widgets/live.dart';

/// Who may decide about money, and this administrator's authenticator app.
class Administrators extends StatefulWidget {
  const Administrators({super.key});

  @override
  State<Administrators> createState() => _AdministratorsState();
}

class _AdministratorsState extends State<Administrators> {
  /// Read again after someone is added.
  int _version = 0;

  Future<void> _setUp() async {
    final session = SessionScope.read(context);
    Json? made;
    await askFor(context,
        title: 'Set up your authenticator app',
        text:
            'You need an app such as Google Authenticator on your phone. Doing this again before you finish replaces the last key.',
        action: 'Continue',
        fields: const [Ask.password('current_password', 'Your password')],
        request: (a) async => made = (await session.call('POST',
            'admin/administrators/authenticator', a))['data'] as Json);
    if (made == null || !mounted) return;
    await showSwivtDialog<void>(context,
        title: 'Add DumaBuy to your app',
        builder: (_) => _Authenticator(made!['secret'] as String));
  }

  Future<void> _add() async {
    final session = SessionScope.read(context);
    final added = await askFor(context,
        title: 'Verify an administrator',
        text:
            'Check their document in person first. The number is only used to notice the same document again. It is never shown.',
        action: 'Verify them',
        done: 'Administrator verified',
        fields: const [
          Ask('email', 'Email of their account', max: 150, valid: validEmail),
          Ask.choice('document_type', 'Document', {
            'national_id': 'National ID',
            'passport': 'Passport',
            'driving_licence': 'Driving licence',
          }),
          Ask('document_number', 'Document number', max: 64),
          Ask('note', 'How you checked it'),
        ],
        request: (a) => strongly(context,
            () => session.call('POST', 'admin/administrators', a)));
    if (added && mounted) setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return QueryList(
      key: ValueKey(_version),
      tabs: const {'All': 'admin/administrators'},
      intro:
          'Only administrators whose identity was checked in person can decide about money. Each decision also needs a password and a code from an authenticator app.',
      empty: 'No verified administrators yet.',
      actions: [
        OutlineAction(
            label: 'Set up my authenticator',
            icon: LucideIcons.smartphone,
            onTap: _setUp),
        PrimaryAction(label: 'Verify an administrator', onTap: _add),
      ],
      row: (a, _, reload) => NoteRow(
        a['name'] as String? ?? a['email'] as String,
        [
          a['email'] as String?,
          if (a['verified_at'] != null)
            'Verified ${whenText(a['verified_at'])}',
          if (a['revoked_at'] != null)
            'Removed ${whenText(a['revoked_at'])}: ${a['revocation_reason']}',
        ],
        trailing: [
          if (a['revoked_at'] != null)
            const StatusLabel('Removed', good: false)
          else ...[
            const StatusLabel('Verified', good: true),
            OutlineAction(
                label: 'Remove',
                onTap: () async {
                  await askWhy(context,
                      title: 'Remove ${a['name']}?',
                      text:
                          'They can no longer decide about money. Someone would have to verify them again.',
                      action: 'Remove',
                      done: 'Administrator removed',
                      max: 500,
                      request: (why) => strongly(
                          context,
                          () => session.call(
                              'POST',
                              'admin/administrators/${a['id']}/revoke',
                              {'reason': why})));
                  await reload();
                }),
          ],
        ],
      ),
    );
  }
}

/// Shows the key once, and checks that the app gives the right code.
class _Authenticator extends StatefulWidget {
  const _Authenticator(this.secret);
  final String secret;

  @override
  State<_Authenticator> createState() => _AuthenticatorState();
}

class _AuthenticatorState extends State<_Authenticator> with ApiForm {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          const FormIntro(
              'In the app, choose to enter a setup key. Name it DumaBuy, paste this key, and keep it time-based. The key isn’t shown again.'),
          Panel(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(children: [
              Expanded(
                  child: SelectableText(widget.secret,
                      style: mono(14, height: 1.5))),
              IconAction(
                  LucideIcons.copy,
                  'Copy the key',
                  () => Clipboard.setData(
                      ClipboardData(text: widget.secret))),
            ]),
          ),
          SwivtInput(
              label: 'Code from your app',
              controller: _code,
              numeric: true,
              validator: (v) => v!.length == 6 ? null : 'Enter the 6 digits'),
          if (error != null) InlineError(error!),
          FormSubmit(
              label: 'Finish',
              busy: busy,
              onPressed: () {
                final messenger = ScaffoldMessenger.of(context);
                send(() async {
                  await SessionScope.read(context).call(
                      'POST',
                      'admin/administrators/authenticator/confirm',
                      {'code': _code.text});
                  showToast(messenger, 'Your authenticator app is ready');
                });
              }),
        ],
      );
}
