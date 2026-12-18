import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/core/network/api_exception.dart';
import 'package:duma_desktop/providers/core_providers.dart';
import 'package:duma_desktop/providers/session_provider.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'package:duma_desktop/shared/widgets/common.dart';
import 'package:duma_desktop/shared/widgets/forms.dart';
import 'package:duma_desktop/shared/widgets/states.dart';

/// Staff sign-in with an email address or mobile number and a password
/// (`POST /auth/login`).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.notice});

  /// Why the previous session ended, if it was not the user's choice.
  final String? notice;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();

  bool _busy = false;
  String? _error;
  Map<String, String> _serverErrors = const {};
  CancelToken? _cancel;

  @override
  void dispose() {
    _cancel?.cancel('Sign-in screen closed');
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _phone = RegExp(r'^\+?[0-9][0-9 ()\-]{6,}$');

  String? _validateIdentifier(String? value) {
    final server = _serverErrors['identifier'];
    if (server != null) return server;
    final v = (value ?? '').trim();
    if (v.contains('@') ? !_email.hasMatch(v) : !_phone.hasMatch(v)) {
      return 'Enter a valid email address or mobile number';
    }
    return null;
  }

  String? _validatePassword(String? value) => _serverErrors['password'];

  void _clearServerError(String field) {
    if (_serverErrors.containsKey(field) || _error != null) {
      setState(() {
        _serverErrors = {..._serverErrors}..remove(field);
        _error = null;
      });
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _serverErrors = const {};
      _error = null;
    });
    if (!_formKey.currentState!.validate()) return;

    final cancel = _cancel = CancelToken();
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider.notifier).login(
            identifier: _identifier.text,
            password: _password.text,
            cancelToken: cancel,
          );
      // On success the auth gate replaces this screen.
    } on ApiException catch (e) {
      if (!mounted || e.kind == ApiErrorKind.cancelled) return;
      setState(() {
        _busy = false;
        _password.clear();
        _serverErrors = {
          for (final field in const ['identifier', 'password'])
            if (e.fieldError(field) != null) field: e.fieldError(field)!,
        };
        _error = _serverErrors.isEmpty ? _messageFor(e) : null;
      });
      if (_serverErrors.isNotEmpty) _formKey.currentState!.validate();
    } on SignInNotSavedException {
      _fail(SignInNotSavedException.message);
    } on Object {
      // Anything unexpected must still end the loading state.
      _fail('Something went wrong while signing in. Please try again.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _password.clear();
      _serverErrors = const {};
      _error = message;
    });
  }

  static String _messageFor(ApiException e) {
    if (e.code == ApiException.invalidCredentials) {
      return 'That email or mobile number and password do not match an account.';
    }
    if (e.kind == ApiErrorKind.rateLimited) {
      final seconds = e.retryAfter?.inSeconds;
      return seconds != null && seconds > 0
          ? 'Too many sign-in attempts. Try again in $seconds seconds.'
          : 'Too many sign-in attempts. Please wait a moment and try again.';
    }
    if (e.code == 'already_authenticated') {
      return 'This computer is already signed in. Restart the app and try again.';
    }
    if (e.code == ApiException.accountSuspended ||
        e.code == ApiException.accountClosed) {
      return SessionController.noticeFor(e.code);
    }
    return e.message;
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(alignment: Alignment.centerLeft, child: BrandMark()),
                const SizedBox(height: 24),
                AutofillGroup(
                  child: ProductForm(
                    formKey: _formKey,
                    panel: true,
                    children: [
                      const FormHeading('Sign in to Restaurant Hub'),
                      const FormIntro(
                          'Use the email address or mobile number of your Duma staff account.'),
                      if (widget.notice != null && _error == null)
                        InlineNotice(widget.notice!),
                      SwivtInput(
                        key: const ValueKey('login-identifier'),
                        label: 'Email or mobile number',
                        controller: _identifier,
                        hint: 'you@restaurant.mw or 0991 234 567',
                        keyboardType: TextInputType.emailAddress,
                        autofocus: true,
                        enabled: !_busy,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [
                          AutofillHints.username,
                          AutofillHints.email,
                          AutofillHints.telephoneNumber,
                        ],
                        validator: _validateIdentifier,
                        onChanged: (_) => _clearServerError('identifier'),
                      ),
                      SwivtInput(
                        key: const ValueKey('login-password'),
                        label: 'Password',
                        controller: _password,
                        obscureText: true,
                        enabled: !_busy,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        validator: _validatePassword,
                        onChanged: (_) => _clearServerError('password'),
                        onSubmitted: (_) => _submit(),
                      ),
                      if (_error != null) InlineError(_error!),
                      FormSubmit(
                        key: const ValueKey('login-submit'),
                        label: _busy ? 'Signing in…' : 'Sign in',
                        icon: LucideIcons.arrowRight,
                        busy: _busy,
                        onPressed: _submit,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(
                      config.isProduction
                          ? LucideIcons.globe
                          : LucideIcons.laptop,
                      size: 14,
                      color: SwivtColors.text3,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${config.isProduction ? 'Production' : 'Local'} API · ${config.apiHost}',
                        style: mono(11, color: SwivtColors.text3),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
