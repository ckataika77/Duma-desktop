import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/api.dart';
import '../data/session.dart';
import '../theme/swivt_theme.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import '../widgets/live.dart';

enum _Step { signIn, register, verify, forgot, reset }

/// Signing in, making an account, and resetting a forgotten password.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _key = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _newPassword = TextEditingController();
  final _name = TextEditingController();

  /// A new account that is still to be verified and opened.
  Json? _made;
  _Step _step = _Step.signIn;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    _code.dispose();
    _newPassword.dispose();
    _name.dispose();
    super.dispose();
  }

  void _go(_Step step, {String? notice}) => setState(() {
        _step = step;
        _error = null;
        _notice = notice;
        _showPassword = false;
      });

  Future<void> _submit() async {
    if (_busy || !_key.currentState!.validate()) return;
    final session = SessionScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      switch (_step) {
        case _Step.signIn:
          await session.signIn(_identifier.text, _password.text);
        case _Step.register:
          final made = _made = await session.register(
              _name.text, _identifier.text, _newPassword.text);
          try {
            await _verification(session, 'verification');
            if (mounted) _go(_Step.verify);
          } catch (e) {
            // They can verify later, from Settings.
            debugPrint('No verification code sent: $e');
            await session.start(made);
          }
        case _Step.verify:
          final reply = await _verification(
              session, 'verify', {'code': _code.text.trim()});
          await session.start({..._made!, 'user': reply['data']});
        case _Step.forgot:
          await session.forgotPassword(_identifier.text);
          if (mounted) _go(_Step.reset);
        case _Step.reset:
          await session.resetPassword(
              _identifier.text, _code.text.trim(), _newPassword.text);
          if (!mounted) return;
          _password.clear();
          _code.clear();
          _newPassword.clear();
          _go(_Step.signIn,
              notice: 'Password changed. Sign in with your new one.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Verifies the contact [_made] was made with.
  Future<Json> _verification(Session session, String step, [Json? body]) {
    final made = _made!;
    final channel = (made['user'] as Json)['email'] == null ? 'phone' : 'email';
    return session.api.send('POST', 'me/$channel/$step',
        body: body, token: (made['token'] as Json)['access_token'] as String);
  }

  Widget _passwordField(String label, TextEditingController controller,
          {String? Function(String?)? validator}) =>
      SwivtInput(
        key: ValueKey(label),
        label: label,
        controller: controller,
        obscure: !_showPassword,
        validator: validator,
        onSubmitted: (_) => _submit(),
        suffix: IconButton(
          tooltip: _showPassword ? 'Hide password' : 'Show password',
          onPressed: () => setState(() => _showPassword = !_showPassword),
          icon: Icon(_showPassword ? LucideIcons.eyeOff : LucideIcons.eye,
              size: 16, color: SwivtColors.text3),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final (title, intro, submit) = switch (_step) {
      _Step.signIn => (
          'Sign in to DumaBuy',
          'Use the email or phone number of your DumaBuy account.',
          'Sign in'
        ),
      _Step.register => (
          'Create your account',
          'Use an email or phone number you can open now. We’ll send it a code.',
          'Create account'
        ),
      _Step.verify => (
          'Enter your code',
          'We sent a 6-digit code to ${_identifier.text.trim()}.',
          'Confirm'
        ),
      _Step.forgot => (
          'Reset your password',
          'We’ll send a 6-digit code to your verified email or phone.',
          'Send code'
        ),
      _Step.reset => (
          'Enter your code',
          'If ${_identifier.text.trim()} has a verified account, a code is on its way.',
          'Change password'
        ),
    };
    final session = SessionScope.of(context);
    final localHost = session.api.localHost;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: SizedBox(
            width: 420,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: BrandMark(height: 52)),
                const SizedBox(height: 28),
                Panel(
                  padding: const EdgeInsets.all(28),
                  child: ProductForm(
                    formKey: _key,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FormHeading(title),
                          const SizedBox(height: 8),
                          Text(intro,
                              style: sans(13,
                                  color: SwivtColors.text3, height: 1.5)),
                        ],
                      ),
                      if (_notice != null) InlineSuccess(_notice!),
                      if (session.notice != null &&
                          _notice == null &&
                          _error == null)
                        InlineNotice(session.notice!),
                      if (_error != null) InlineError(_error!),
                      if (_step == _Step.register)
                        SwivtInput(
                            key: const ValueKey('name'),
                            label: 'Your name',
                            controller: _name,
                            autofocus: true,
                            validator: maxLength(255)),
                      if (_step != _Step.reset && _step != _Step.verify)
                        SwivtInput(
                          key: const ValueKey('identifier'),
                          label: 'Email or phone number',
                          controller: _identifier,
                          autofocus: _step != _Step.register,
                          onSubmitted: (_) => _submit(),
                        ),
                      if (_step == _Step.signIn)
                        _passwordField('Password', _password),
                      if (_step == _Step.reset || _step == _Step.verify)
                        SwivtInput(
                          key: const ValueKey('code'),
                          label: '6-digit code',
                          controller: _code,
                          numeric: true,
                          autofocus: true,
                          onSubmitted: (_) => _submit(),
                          validator: (v) => v!.trim().length == 6
                              ? null
                              : 'The code has 6 digits',
                        ),
                      if (_step == _Step.reset || _step == _Step.register)
                        _passwordField(
                            _step == _Step.reset ? 'New password' : 'Password',
                            _newPassword,
                            validator: newPassword),
                      FormSubmit(
                        label: submit,
                        icon: LucideIcons.arrowRight,
                        busy: _busy,
                        onPressed: _submit,
                      ),
                      if (!_busy)
                        Center(
                          child: TextAction(
                            label: switch (_step) {
                              _Step.signIn => 'Forgot your password?',
                              _Step.verify => 'Do this later',
                              _ => 'Back to sign in',
                            },
                            icon: null,
                            size: 13,
                            onTap: () => switch (_step) {
                              _Step.signIn => _go(_Step.forgot),
                              _Step.verify => session.start(_made!),
                              _ => _go(_Step.signIn),
                            },
                          ),
                        ),
                      if (!_busy && _step == _Step.signIn)
                        Center(
                          child: TextAction(
                            label: 'New here? Create an account',
                            icon: null,
                            size: 13,
                            onTap: () => _go(_Step.register),
                          ),
                        ),
                    ],
                  ),
                ),
                if (localHost != null) ...[
                  const SizedBox(height: 16),
                  Text('Test server: $localHost',
                      textAlign: TextAlign.center,
                      style: sans(12, color: SwivtColors.text3)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
