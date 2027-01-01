import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';

/// The user's name, contacts and password.
class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final user = session.user;
    if (user.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlineAction(
            label: 'Load your account', onTap: session.refresh),
      );
    }
    return RowsPanel(rows: [
      LiveRow(
          title: 'Account number',
          subtitle: 'DumaBuy asks for this to make you an owner or manager',
          trailing: [
            SelectableText('${user['id']}',
                style: sans(17, weight: FontWeight.w500, tabular: true)),
          ]),
      LiveRow(title: 'Name', subtitle: session.name, trailing: [
        OutlineAction(
            label: 'Change',
            onTap: () => showSwivtDialog<bool>(context,
                title: 'Change your name', builder: (_) => const _NameForm())),
      ]),
      _contact(context, session, 'email', 'Email'),
      _contact(context, session, 'phone', 'Phone number'),
      if (user['has_password'] == true)
        LiveRow(
          title: 'Password',
          subtitle: 'Changing it signs out your other devices',
          trailing: [
            OutlineAction(
                label: 'Change',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  if (await showSwivtDialog<bool>(context,
                          title: 'Change your password',
                          builder: (_) => const _PasswordForm()) ==
                      true) {
                    showToast(messenger, 'Password changed');
                  }
                }),
          ],
        ),
    ]);
  }

  Widget _contact(
      BuildContext context, Session session, String channel, String label) {
    final value = session.user[channel] as String?;
    final verified = session.user['${channel}_verified_at'] != null;
    final change = value == null ? 'Add' : 'Change';
    return LiveRow(
      title: label,
      subtitle: value ?? 'None',
      trailing: [
        if (value != null)
          StatusLabel(verified ? 'Verified' : 'Not verified', good: verified),
        if (value != null && !verified)
          OutlineAction(
            label: 'Verify',
            onTap: () async {
              if (await act(context,
                      () => session.call('POST', 'me/$channel/verification')) &&
                  context.mounted) {
                await showSwivtDialog<bool>(context,
                    title: 'Enter your code',
                    builder: (_) => _CodeForm('me/$channel/verify', value));
              }
            },
          ),
        OutlineAction(
          label: change,
          onTap: () => showSwivtDialog<bool>(context,
              title: '$change your ${label.toLowerCase()}',
              builder: (_) => _ContactForm(channel, label)),
        ),
      ],
    );
  }
}

class _NameForm extends StatefulWidget {
  const _NameForm();

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> with ApiForm {
  late final _name =
      TextEditingController(text: SessionScope.read(context).name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtInput(
              label: 'Your name', controller: _name, validator: maxLength(255)),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Save',
            busy: busy,
            onPressed: () => send(() async {
              final session = SessionScope.read(context);
              final reply = await session
                  .call('PATCH', 'me', {'name': _name.text.trim()});
              await session.updateUser(reply['data'] as Json);
            }),
          ),
        ],
      );
}

/// Asks for the new email or phone, then for the code sent to it.
class _ContactForm extends StatefulWidget {
  const _ContactForm(this.channel, this.label);
  final String channel;
  final String label;

  @override
  State<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<_ContactForm> with ApiForm {
  final _value = TextEditingController();
  final _password = TextEditingController();

  /// How the code was asked for, `change` or `claim`; null until it was.
  String? _sent;

  /// What the last try used, which is what a claim is for.
  Json _body = const {};

  @override
  void dispose() {
    _value.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = 'me/${widget.channel}';
    if (_sent case final how?) {
      return _CodeForm(
          '$path/$how/verify', _body[widget.channel] as String? ?? '');
    }
    void ask(String how) => send(
          () => SessionScope.read(context).call('POST', '$path/$how', _body),
          then: () => setState(() => _sent = how),
        );
    return ProductForm(
      formKey: formKey,
      children: [
        SwivtInput(
          label: 'New ${widget.label.toLowerCase()}',
          controller: _value,
          autofocus: true,
          validator: widget.channel == 'email' ? validEmail : maxLength(32),
        ),
        SwivtInput(
            label: 'Your password', controller: _password, obscure: true),
        if (error != null) InlineError(error!),
        FormSubmit(
          label: 'Send code',
          busy: busy,
          onPressed: () {
            _body = {
              widget.channel: _value.text.trim(),
              if (widget.channel == 'phone') 'phone_country': 'MW',
              'current_password': _password.text,
            };
            ask('change');
          },
        ),
        if (taken)
          InlineNotice(
            'If ${_body[widget.channel]} is yours and the other account never '
            'verified it, you can move it here. The other account loses it.',
            action: 'It’s mine, send a code',
            onAction: () => ask('claim'),
          ),
      ],
    );
  }
}

class _CodeForm extends StatefulWidget {
  const _CodeForm(this.path, this.sentTo);
  final String path;
  final String sentTo;

  @override
  State<_CodeForm> createState() => _CodeFormState();
}

class _CodeFormState extends State<_CodeForm> with ApiForm {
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
          FormIntro('We sent a 6-digit code to ${widget.sentTo}.'),
          SwivtInput(
            label: '6-digit code',
            controller: _code,
            numeric: true,
            autofocus: true,
            validator: (v) => v!.length == 6 ? null : 'The code has 6 digits',
          ),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Confirm',
            busy: busy,
            onPressed: () => send(() async {
              final session = SessionScope.read(context);
              final reply =
                  await session.call('POST', widget.path, {'code': _code.text});
              await session.updateUser(reply['data'] as Json);
            }),
          ),
        ],
      );
}

class _PasswordForm extends StatefulWidget {
  const _PasswordForm();

  @override
  State<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends State<_PasswordForm> with ApiForm {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtInput(
              label: 'Current password',
              controller: _current,
              obscure: true,
              autofocus: true),
          SwivtInput(
              label: 'New password',
              controller: _next,
              obscure: true,
              validator: newPassword),
          SwivtInput(
              label: 'New password again',
              controller: _again,
              obscure: true,
              validator: (v) =>
                  v == _next.text ? null : 'The passwords don’t match'),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Change password',
            busy: busy,
            onPressed: () =>
                send(() => SessionScope.read(context).call('PUT', 'me/password', {
                      'current_password': _current.text,
                      'password': _next.text,
                      'password_confirmation': _again.text,
                    })),
          ),
        ],
      );
}

/// Where the account is signed in.
class DevicesTab extends StatelessWidget {
  const DevicesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      skeleton: const [
        PartHeading('Signed-in devices'),
        SkeletonRows(count: 2),
      ],
      load: () => session.list('me/tokens'),
      builder: (context, devices, reload) {
        Future<void> run(String method, String path, String done) async {
          if (await act(context, () => session.call(method, path),
              done: done)) {
            reload();
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PartHeading('Signed-in devices', actions: [
              if (devices.length > 1)
                OutlineAction(
                    label: 'Sign out all others',
                    onTap: () async {
                      if (!await confirm(context,
                          title: 'Sign out all other devices?',
                          text: 'Everyone using this account on another device has to sign in again. This one stays signed in.',
                          action: 'Sign them out',
                          keep: 'Keep them signed in')) {
                        return;
                      }
                      if (!context.mounted) return;
                      await run('POST', 'me/tokens/revoke-others',
                          'Other devices signed out');
                    }),
            ]),
            RowsPanel(rows: [
              for (final d in devices)
                LiveRow(
                  title: '${d['name']}',
                  subtitle: d['last_used_at'] == null
                      ? 'Signed in ${whenText(d['created_at'])}'
                      : 'Last used ${whenText(d['last_used_at'])}',
                  trailing: [
                    if (d['is_current'] == true)
                      const StatusLabel('This device', good: true)
                    else
                      OutlineAction(
                          label: 'Sign out',
                          onTap: () async {
                            if (!await confirm(context,
                                title: 'Sign out ${d['name']}?',
                                text: 'Whoever uses that device has to sign in again.',
                                action: 'Sign it out',
                                keep: 'Keep it signed in')) {
                              return;
                            }
                            if (!context.mounted) return;
                            await run('DELETE', 'me/tokens/${d['id']}',
                                'Device signed out');
                          }),
                  ],
                ),
            ]),
          ],
        );
      },
    );
  }
}
