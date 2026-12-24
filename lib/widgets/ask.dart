import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/session.dart';
import 'common.dart';
import 'forms.dart';
import 'live.dart';

/// What was typed or chosen in [askFor], by [Ask.key].
typedef Answers = Map<String, Object?>;

enum _Kind { text, money, choice, toggle, code, password, moment }

/// One question in [askFor]. The answer is a `String?` for text, tambala for
/// [Ask.money], the option's key for [Ask.choice], a `bool` for [Ask.toggle]
/// and a UTC instant for [Ask.moment].
class Ask {
  const Ask(this.key, this.label,
      {this.max = 500,
      this.optional = false,
      this.hint,
      this.initial,
      this.when,
      this.valid})
      : _kind = _Kind.text,
        options = const {};
  const Ask.money(this.key, this.label, {this.initial, this.valid, this.when})
      : _kind = _Kind.money,
        max = 0,
        optional = false,
        hint = null,
        options = const {};
  const Ask.choice(this.key, this.label, this.options, {this.when})
      : _kind = _Kind.choice,
        max = 0,
        optional = false,
        hint = null,
        initial = null,
        valid = null;
  const Ask.toggle(this.key, this.label, {this.when})
      : _kind = _Kind.toggle,
        max = 0,
        optional = true,
        hint = null,
        initial = null,
        valid = null,
        options = const {};

  /// Six digits from an authenticator app.
  const Ask.code(this.key, this.label)
      : _kind = _Kind.code,
        max = 6,
        optional = false,
        hint = null,
        initial = null,
        when = null,
        valid = null,
        options = const {};
  const Ask.password(this.key, this.label)
      : _kind = _Kind.password,
        max = 255,
        optional = false,
        hint = null,
        initial = null,
        when = null,
        valid = null,
        options = const {};
  const Ask.moment(this.key, this.label, {this.when})
      : _kind = _Kind.moment,
        max = 0,
        optional = false,
        hint = 'yyyy-mm-dd hh:mm:ss',
        initial = null,
        valid = null,
        options = const {};

  final _Kind _kind;
  final String key;
  final String label;
  final int max;
  final bool optional;
  final String? hint;

  /// Text, or tambala for money.
  final Object? initial;
  final Map<String, String> options;

  /// Whether to ask at all, given the other answers so far.
  final bool Function(Answers)? when;

  /// A further check on what was typed.
  final String? Function(String)? valid;
}

/// Asks [fields] in a dialog and sends the answers with [request]. Stays open
/// with the reason if that fails, and gives whether it worked.
Future<bool> askFor(BuildContext context,
    {required String title,
    required String action,
    required List<Ask> fields,
    required Future<void> Function(Answers) request,
    String? text,
    String? done}) async {
  final messenger = ScaffoldMessenger.of(context);
  final worked = await showSwivtDialog<bool>(context,
      title: title, builder: (_) => _AskForm(text, action, fields, request));
  if (worked == true && done != null) showToast(messenger, done);
  return worked == true;
}

class _AskForm extends StatefulWidget {
  const _AskForm(this.text, this.action, this.fields, this.request);
  final String? text;
  final String action;
  final List<Ask> fields;
  final Future<void> Function(Answers) request;

  @override
  State<_AskForm> createState() => _AskFormState();
}

class _AskFormState extends State<_AskForm> with ApiForm {
  late final _typed = {
    for (final f in widget.fields)
      if (!const {_Kind.choice, _Kind.toggle}.contains(f._kind))
        f.key: TextEditingController(
            text: switch (f.initial) {
          final int minor => kwachaText(minor),
          final initial => initial as String? ?? '',
        }),
  };
  late final Answers _chosen = {
    for (final f in widget.fields)
      if (f._kind == _Kind.choice)
        f.key: f.options.keys.first
      else if (f._kind == _Kind.toggle)
        f.key: false,
  };

  @override
  void dispose() {
    for (final c in _typed.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool _asked(Ask f) => f.when?.call(_chosen) ?? true;

  Object? _answer(Ask f) {
    if (_chosen.containsKey(f.key)) return _chosen[f.key];
    final typed = _typed[f.key]!;
    return switch (f._kind) {
      // A password may begin or end with a space.
      _Kind.password => typed.text,
      _Kind.money => parseKwacha(typed.text),
      _Kind.moment => isoInstant(_moment(typed.text)!),
      _ => textOrNull(typed),
    };
  }

  static DateTime? _moment(String text) {
    final typed = text.trim();
    // DateTime.parse would turn 31 February into 3 March.
    final at = DateTime.tryParse(typed);
    final shape = RegExp(r'^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}(:\d{2})?$');
    return at != null &&
            shape.hasMatch(typed) &&
            isoDay(at) == typed.substring(0, 10)
        ? at
        : null;
  }

  Widget _field(Ask f, bool first) {
    final typed = _typed[f.key];
    return switch (f._kind) {
      _Kind.choice => SwivtSelect(
          label: f.label,
          value: f.options[_chosen[f.key]]!,
          options: f.options.values.toList(),
          onChanged: (label) => setState(() => _chosen[f.key] =
              f.options.entries.firstWhere((o) => o.value == label).key)),
      _Kind.toggle => Align(
          alignment: Alignment.centerLeft,
          child: SwivtSwitch(f.label, _chosen[f.key]! as bool,
              (v) => setState(() => _chosen[f.key] = v))),
      _Kind.money => SwivtInput(
          label: '${f.label} (MWK)',
          controller: typed,
          autofocus: first,
          keyboardType: TextInputType.number,
          validator: (v) => parseKwacha(v!) == null
              ? 'Enter an amount such as 9800'
              : f.valid?.call(v)),
      _Kind.code => SwivtInput(
          label: f.label,
          controller: typed,
          autofocus: first,
          numeric: true,
          validator: (v) => v!.length == 6 ? null : 'Enter the 6 digits'),
      _Kind.password => SwivtInput(
          label: f.label, controller: typed, autofocus: first, obscure: true),
      _Kind.moment => SwivtInput(
          label: f.label,
          hint: f.hint,
          controller: typed,
          autofocus: first,
          validator: (v) => _moment(v!) == null
              ? 'Enter a date and time such as 2026-12-24 14:05:30'
              : null),
      _Kind.text => SwivtInput(
          label: f.optional ? '${f.label} (optional)' : f.label,
          hint: f.hint,
          controller: typed,
          autofocus: first,
          optional: f.optional,
          maxLines: f.max > 150 ? 5 : 1,
          validator: (v) =>
              maxLength(f.max)(v) ??
              (v!.trim().isEmpty ? null : f.valid?.call(v))),
    };
  }

  @override
  Widget build(BuildContext context) {
    final asked = [
      for (final f in widget.fields)
        if (_asked(f)) f,
    ];
    return ProductForm(formKey: formKey, children: [
      if (widget.text case final text?) FormIntro(text),
      for (final (i, f) in asked.indexed)
        KeyedSubtree(key: ValueKey(f.key), child: _field(f, i == 0)),
      if (error != null) failure(),
      FormSubmit(
          label: widget.action,
          busy: busy,
          onPressed: () => send(() =>
              widget.request({for (final f in asked) f.key: _answer(f)}))),
    ]);
  }
}

/// Runs a decision the API wants a password and an authenticator code for. When
/// it asks, they are asked for here and [request] is tried again: the API
/// refused the first one before doing anything.
Future<T> strongly<T>(BuildContext context, Future<T> Function() request) async {
  try {
    return await request();
  } on ApiException catch (e) {
    if (e.code != 'strong_authentication_required' || !context.mounted) {
      rethrow;
    }
    final session = SessionScope.read(context);
    final confirmed = await askFor(context,
        title: 'Confirm it’s you',
        text:
            'Decisions about money need your password and a code from your authenticator app. This lasts 10 minutes. If you haven’t set the app up yet, do that under Administrators.',
        action: 'Confirm',
        fields: const [
          Ask.password('current_password', 'Your password'),
          Ask.code('code', 'Code from your app'),
        ],
        request: (a) =>
            session.call('POST', 'admin/administrators/step-up', a));
    if (!confirmed) rethrow;
    return request();
  }
}
